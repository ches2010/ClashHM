import { common, Want } from '@kit.AbilityKit';
import { connection, http, vpnExtension } from '@kit.NetworkKit';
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
const HEALTH_INTERVAL_MS: number = 10000;
const HEALTH_FAIL_LIMIT: number = 2;
const AUTO_RETRY_DELAYS: number[] = [2000, 4000, 8000];
const NET_PROBE_URL: string = 'http://connectivitycheck.platform.hicloud.com/generate_204';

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
  private static netConn: connection.NetConnection | null = null;
  private static netTimer: number = -1;
  private static healthTimer: number = -1;
  private static recoverTimer: number = -1;
  private static healthFails: number = 0;
  private static autoAttempt: number = 0;
  private static recovering: boolean = false;

  static init(context: common.UIAbilityContext): void {
    ConnectionService.context = context;
    ConnectionService.startNetworkWatch();
  }

  /** 监听系统网络变化（Wi-Fi ↔ 蜂窝等） */
  private static startNetworkWatch(): void {
    if (ConnectionService.netConn !== null) {
      return;
    }
    try {
      const conn: connection.NetConnection = connection.createNetConnection();
      ConnectionService.netConn = conn;
      conn.on('netAvailable', (data: connection.NetHandle): void => {
        ConnectionService.onNetworkEvent('available');
      });
      conn.on('netLost', (data: connection.NetHandle): void => {
        ConnectionService.onNetworkEvent('lost');
      });
      conn.on('netUnavailable', (): void => {
        ConnectionService.onNetworkEvent('unavailable');
      });
      conn.register((err: BusinessError): void => {
        if (err) {
          DiagLog.warn('NET', 'network watch register failed: ' + (err.message ?? ''));
          return;
        }
        DiagLog.info('NET', 'network watch registered');
      });
    } catch (_e) {
      DiagLog.warn('NET', 'network watch unavailable');
    }
  }

  private static onNetworkEvent(kind: string): void {
    DiagLog.info('NET', 'network event: ' + kind);
    if (ConnectionService.state !== ConnectionState.CONNECTED) {
      return;
    }
    if (ConnectionService.netTimer >= 0) {
      clearTimeout(ConnectionService.netTimer);
    }
    ConnectionService.netTimer = setTimeout((): void => {
      ConnectionService.netTimer = -1;
      ConnectionService.onNetworkChanged().then((): void => {
      }).catch((): void => {
      });
    }, 1200);
  }

  private static async onNetworkChanged(): Promise<void> {
    if (ConnectionService.state !== ConnectionState.CONNECTED || ConnectionService.recovering) {
      return;
    }
    DiagLog.info('NET', 'checking connectivity after network change');
    const netOk: boolean = await ConnectionService.probeInternet();
    if (netOk) {
      DiagLog.info('NET', 'connectivity ok after network change');
      return;
    }
    DiagLog.warn('NET', 'connectivity lost after network change, reconnecting');
    ConnectionService.recovering = true;
    await ConnectionService.runRecover();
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
            ConnectionService.recovering = false;
            ConnectionService.autoAttempt = 0;
            ConnectionService.healthFails = 0;
            ConnectionService.startHealth();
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

  private static startHealth(): void {
    ConnectionService.stopHealth();
    ConnectionService.healthTimer = setInterval((): void => {
      ConnectionService.healthTick().then((): void => {
      }).catch((): void => {
      });
    }, HEALTH_INTERVAL_MS);
    DiagLog.info('HEALTH', 'health monitor started interval=' + HEALTH_INTERVAL_MS + 'ms');
  }

  private static stopHealth(): void {
    if (ConnectionService.healthTimer >= 0) {
      clearInterval(ConnectionService.healthTimer);
      ConnectionService.healthTimer = -1;
    }
    if (ConnectionService.recoverTimer >= 0) {
      clearTimeout(ConnectionService.recoverTimer);
      ConnectionService.recoverTimer = -1;
    }
  }

  /** 每 10s 核验：vpn-status 必须是本会话的 running，且控制器 /version 可达 */
  private static async healthTick(): Promise<void> {
    if (ConnectionService.recovering) {
      return;
    }
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null || ConnectionService.state !== ConnectionState.CONNECTED) {
      return;
    }
    const filesDir: string = ctx.filesDir;
    const status: VpnStatus | undefined = SessionStore.readStatus(filesDir);
    let healthy: boolean = false;
    let netOk: boolean = false;
    if (status !== undefined && status.sessionId === ConnectionService.sessionId && status.state === 'running') {
      try {
        ClashApi.configureFromFiles(filesDir);
        await ClashApi.version();
        healthy = true;
      } catch (_e) {
        healthy = false;
      }
    }
    if (healthy) {
      netOk = await ConnectionService.probeInternet();
    }
    if (healthy && netOk) {
      ConnectionService.healthFails = 0;
      ConnectionService.autoAttempt = 0;
      return;
    }
    ConnectionService.healthFails = ConnectionService.healthFails + 1;
    DiagLog.warn('HEALTH', 'probe failed ' + ConnectionService.healthFails + ' status=' +
      (status !== undefined ? status.state : 'none') + ' core=' + (healthy ? 'ok' : 'bad') +
      ' net=' + (netOk ? 'ok' : 'bad'));
    if (ConnectionService.healthFails >= HEALTH_FAIL_LIMIT) {
      ConnectionService.autoRecover();
    }
  }

  /** 真实联网探测：经 VPN 访问华为 connectivitycheck 的 204 地址 */
  private static async probeInternet(): Promise<boolean> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 4000,
        readTimeout: 4000
      };
      const res: http.HttpResponse = await req.request(NET_PROBE_URL, options);
      return res.responseCode >= 200 && res.responseCode < 400;
    } catch (_e) {
      return false;
    } finally {
      req.destroy();
    }
  }

  private static autoRecover(): void {
    if (ConnectionService.recovering) {
      return;
    }
    if (ConnectionService.autoAttempt >= AUTO_RETRY_DELAYS.length) {
      DiagLog.error('HEALTH', 'auto reconnect gave up after ' + ConnectionService.autoAttempt + ' attempts');
      ConnectionService.stopHealth();
      ConnectionService.setState(ConnectionState.FAILED, '连接已失效，自动重连失败，请手动重试');
      return;
    }
    const wait: number = AUTO_RETRY_DELAYS[ConnectionService.autoAttempt];
    ConnectionService.autoAttempt = ConnectionService.autoAttempt + 1;
    ConnectionService.recovering = true;
    ConnectionService.stopHealth();
    DiagLog.warn('HEALTH', 'auto reconnect in ' + wait + 'ms (attempt ' + ConnectionService.autoAttempt + ')');
    ConnectionService.recoverTimer = setTimeout((): void => {
      ConnectionService.recoverTimer = -1;
      ConnectionService.runRecover();
    }, wait);
  }

  private static async runRecover(): Promise<void> {
    DiagLog.info('HEALTH', 'auto reconnect starting');
    try {
      await ConnectionService.disconnect(false);
      const ok: boolean = await ConnectionService.connect();
      if (ok) {
        ConnectionService.recovering = false;
        ConnectionService.healthFails = 0;
        ConnectionService.autoAttempt = 0;
        DiagLog.info('HEALTH', 'auto reconnect succeeded');
        return;
      }
      DiagLog.warn('HEALTH', 'auto reconnect connect() returned false');
    } catch (err) {
      DiagLog.warn('HEALTH', 'auto reconnect error: ' + ConnectionService.describe(err as BusinessError));
    }
    ConnectionService.recovering = false;
    ConnectionService.autoRecover();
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

  static async disconnect(resetHealth: boolean = true): Promise<void> {
    const ctx: common.UIAbilityContext | null = ConnectionService.context;
    if (ctx === null) {
      ConnectionService.setState(ConnectionState.IDLE, '');
      return;
    }
    const filesDir: string = ctx.filesDir;
    CoreLogMonitor.stop();
    if (resetHealth) {
      ConnectionService.stopHealth();
      ConnectionService.recovering = false;
      ConnectionService.autoAttempt = 0;
      ConnectionService.healthFails = 0;
    }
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
