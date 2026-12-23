import { common, Want } from '@kit.AbilityKit';
import { vpnExtension } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { SessionStore, VpnCommand, VpnStatus } from './SessionStore';
import { VpnAuthorization } from './VpnAuthorization';
import { BackgroundKeepAlive } from './BackgroundKeepAlive';
import { DiagLog } from './DiagLog';
import { ConfigService } from './ConfigService';
import { GeoAssets } from './GeoAssets';
import { CoreLogMonitor } from './CoreLogMonitor';
import { ClashApi } from './ClashApi';
import { WidgetService } from './WidgetService';
import { AppSettings, AppSettingsData } from './AppSettings';

const DOMAIN: number = 0xF1C2;
const TAG: string = 'ClashHM-Conn';

export const BUNDLE_NAME: string = 'com.ches2010.clashhm';
export const ENTRY_ABILITY: string = 'EntryAbility';
export const VPN_ABILITY: string = 'ClashVpnAbility';

const POLL_INTERVAL_MS: number = 300;
const START_TIMEOUT_MS: number = 20000;
const STOP_TIMEOUT_MS: number = 8000;

export enum ConnectionState {
  IDLE = 'IDLE',
  CONNECTING = 'CONNECTING',
  CONNECTED = 'CONNECTED',
  FAILED = 'FAILED'
}

export interface ConnectionSnapshot {
  state: ConnectionState;
  error: string;
  sessionId: string;
}

/**
 * 连接状态机（M2）。
 * 流程：写 vpn-command.json → 申请长时任务 → 拉起 VPN 扩展 → 轮询 vpn-status.json。
 * 断开：写 action=stop → stopVpnExtensionAbility → 停长时任务。
 */
export class ConnectionService {
  private static state: ConnectionState = ConnectionState.IDLE;
  private static error: string = '';
  private static sessionId: string = '';
  private static context: common.UIAbilityContext | null = null;
  private static listeners: Array<(snapshot: ConnectionSnapshot) => void> = [];

  static init(context: common.UIAbilityContext): void {
    ConnectionService.context = context;
  }

  static getState(): ConnectionState {
    return ConnectionService.state;
  }

  static snapshot(): ConnectionSnapshot {
    return { state: ConnectionService.state, error: ConnectionService.error, sessionId: ConnectionService.sessionId };
  }

  static onChange(listener: (snapshot: ConnectionSnapshot) => void): void {
    ConnectionService.listeners.push(listener);
  }

  private static setState(state: ConnectionState, error: string): void {
    ConnectionService.state = state;
    ConnectionService.error = error;
    const snap: ConnectionSnapshot = ConnectionService.snapshot();
    ConnectionService.listeners.forEach((fn: (snapshot: ConnectionSnapshot) => void): void => {
      fn(snap);
    });
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx !== null) {
      WidgetService.refresh(ctx);
    }
  }

  private static vpnWant(): Want {
    return { bundleName: BUNDLE_NAME, abilityName: VPN_ABILITY };
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => {
        resolve();
      }, ms);
    });
  }

  private static describe(err: BusinessError | Error | Object): string {
    const e: BusinessError = err as BusinessError;
    if (e && e.message) {
      return e.message;
    }
    return String(err);
  }

  static async connect(): Promise<boolean> {
    if (ConnectionService.state === ConnectionState.CONNECTING || ConnectionService.state === ConnectionState.CONNECTED) {
      return false;
    }
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null) {
      ConnectionService.setState(ConnectionState.FAILED, '上下文未初始化');
      return false;
    }

    const filesDir: string = ctx.filesDir;
    const t0: number = Date.now();
    const sessionId: string = util.generateRandomUUID(true);
    const secret: string = util.generateRandomUUID(true) + util.generateRandomUUID(true);
    ConnectionService.sessionId = sessionId;
    DiagLog.info('CONN', 'connect requested');
    ConnectionService.setState(ConnectionState.CONNECTING, '');

    const settings: AppSettingsData = AppSettings.read(filesDir);
    DiagLog.info('CONN', 'session settings stack=' + settings.stack + ' mtu=' + settings.mtu);
    const command: VpnCommand = {
      version: 1,
      sessionId: sessionId,
      action: 'start',
      requestedAt: Date.now(),
      stack: settings.stack,
      mtu: settings.mtu,
      ipv6: true,
      controllerPort: 9090,
      secret: secret,
      configPath: `${filesDir}/config/runtime.yaml`,
      inet4Address: '172.19.0.1/30',
      inet6Address: 'fdfe:dcba:9876::1/126',
      dnsHijack: '172.19.0.2:53',
      reloadAt: 0,
      modeRequest: '',
      modeAt: 0
    };

    let denied: boolean = false;
    let timedOut: boolean = false;

    try {
      try {
        command.configPath = ConfigService.ensureRuntimeConfig(filesDir);
      } catch (cfgErr) {
        DiagLog.warn('CONN', 'prepare runtime.yaml failed: ' + ConnectionService.describe(cfgErr as BusinessError));
      }
      try {
        await GeoAssets.ensure(ctx, ConfigService.runtimeDir(filesDir));
      } catch (geoErr) {
        DiagLog.warn('CONN', 'seed geo failed: ' + ConnectionService.describe(geoErr as BusinessError));
      }
      SessionStore.writeCommand(filesDir, command);
      DiagLog.info('CONN', 'command written, session=' + sessionId + ' config=' + command.configPath);

      VpnAuthorization.subscribe((authorized: boolean): void => {
        denied = !authorized;
      });

      try {
        await BackgroundKeepAlive.start(ctx, BUNDLE_NAME, ENTRY_ABILITY);
        DiagLog.info('CONN', 'keepalive started');
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'keepalive start failed: %{public}s', ConnectionService.describe(err as BusinessError));
      }

      DiagLog.info('CONN', 'startVpnExtensionAbility calling at timing=' + (Date.now() - t0) + 'ms');
      try {
        await vpnExtension.startVpnExtensionAbility(ConnectionService.vpnWant());
        DiagLog.info('CONN', 'startVpnExtensionAbility returned, timing=' + (Date.now() - t0) + 'ms');
      } catch (err) {
        throw new Error('拉起 VPN 扩展失败：' + ConnectionService.describe(err as BusinessError));
      }

      const startedAt: number = Date.now();
      while (Date.now() - startedAt < START_TIMEOUT_MS) {
        if (denied) {
          throw new Error('未授权 VPN，请允许系统授权后重试');
        }
        await ConnectionService.sleep(POLL_INTERVAL_MS);
        const status: VpnStatus | undefined = SessionStore.readStatus(filesDir);
        if (status !== undefined && status.sessionId === sessionId) {
          if (status.state === 'running') {
            DiagLog.info('CONN', 'status running -> CONNECTED, total=' + (Date.now() - t0) + 'ms');
            ConnectionService.setState(ConnectionState.CONNECTED, '');
            CoreLogMonitor.start(filesDir);
            ClashApi.configureFromFiles(filesDir);
            ClashApi.dnsQuery('www.example.com').then((r: string): void => {
              let s: string = r;
              if (s.length > 240) {
                s = s.substring(0, 240);
              }
              DiagLog.info('API', 'dns query ok: ' + s);
            }).catch((err: BusinessError): void => {
              DiagLog.warn('API', 'dns query failed: ' + err.message);
            });
            return true;
          }
          if (status.state === 'error') {
            DiagLog.error('CONN', 'extension error: ' + status.error);
            throw new Error(status.error.length > 0 ? status.error : 'VPN 启动失败');
          }
        }
      }
      timedOut = true;
      throw new Error('VPN 启动超时，请检查 vpn-status.json 或系统授权弹窗');
    } catch (err) {
      const message: string = ConnectionService.describe(err as BusinessError);
      hilog.error(DOMAIN, TAG, 'connect failed: %{public}s', message);
      DiagLog.error('CONN', 'connect failed: ' + message);
      // 清理：通知扩展停止并停掉长时任务
      try {
        const stopCommand: VpnCommand = command;
        stopCommand.action = 'stop';
        SessionStore.writeCommand(filesDir, stopCommand);
      } catch (_e) {
      }
      if (timedOut) {
        try {
          await vpnExtension.stopVpnExtensionAbility(ConnectionService.vpnWant());
        } catch (_e) {
        }
      }
      try {
        await BackgroundKeepAlive.stop(ctx);
      } catch (_e) {
      }
      ConnectionService.setState(ConnectionState.FAILED, message);
      return false;
    } finally {
      VpnAuthorization.unsubscribe();
    }
  }

  /** 通知 VPN 扩展热重载配置（写入新的 reloadAt，扩展轮询到后调 reloadConfig） */
  static requestReload(): void {
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null) {
      return;
    }
    const cmd: VpnCommand | undefined = SessionStore.readCommand(ctx.filesDir);
    if (cmd === undefined || cmd.sessionId !== ConnectionService.sessionId) {
      return;
    }
    cmd.reloadAt = Date.now();
    SessionStore.writeCommand(ctx.filesDir, cmd);
    DiagLog.info('CONN', 'reload requested');
  }

  /** 请求切换出站模式：写 modeRequest/modeAt，VPN 扩展轮询到后调 CoreBridge.setMode() */
  static requestMode(mode: string): void {
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null) {
      return;
    }
    const cmd: VpnCommand | undefined = SessionStore.readCommand(ctx.filesDir);
    if (cmd === undefined || cmd.sessionId !== ConnectionService.sessionId) {
      return;
    }
    cmd.modeRequest = mode;
    cmd.modeAt = Date.now();
    SessionStore.writeCommand(ctx.filesDir, cmd);
    DiagLog.info('CONN', 'mode requested: ' + mode);
  }

  static async disconnect(): Promise<void> {
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null) {
      ConnectionService.setState(ConnectionState.IDLE, '');
      return;
    }
    const filesDir: string = ctx.filesDir;
    CoreLogMonitor.stop();
    try {
      const current: VpnCommand | undefined = SessionStore.readCommand(filesDir);
      if (current !== undefined && current.sessionId.length > 0) {
        current.action = 'stop';
        current.requestedAt = Date.now();
        SessionStore.writeCommand(filesDir, current);
      }
      try {
        await vpnExtension.stopVpnExtensionAbility(ConnectionService.vpnWant());
      } catch (_e) {
      }

      const startedAt: number = Date.now();
      while (Date.now() - startedAt < STOP_TIMEOUT_MS) {
        await ConnectionService.sleep(POLL_INTERVAL_MS);
        const status: VpnStatus | undefined = SessionStore.readStatus(filesDir);
        if (status !== undefined && (status.state === 'stopped' || status.state === 'error' || status.state === 'stopping')) {
          break;
        }
      }
      await BackgroundKeepAlive.stop(ctx);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'disconnect issue: %{public}s', ConnectionService.describe(err as BusinessError));
    }
    DiagLog.info('CONN', 'disconnected');
    ConnectionService.setState(ConnectionState.IDLE, '');
  }
}
