import { VpnExtensionAbility, vpnExtension } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SessionStore, VpnCommand, VpnState, VpnStatus } from '../commons/SessionStore';
import { CoreBridge, CoreCode } from '../commons/CoreBridge';
import { DiagLog } from '../commons/DiagLog';
import { ConfigService } from '../commons/ConfigService';
import { AppSettings, AppSettingsData } from '../commons/AppSettings';

const DOMAIN: number = 0xF1C4;
const TAG: string = 'ClashHM-Vpn';
const COMMAND_POLL_MS: number = 1000;

interface ValidateResult {
  ok: boolean;
  message?: string;
}

/**
 * VPN 扩展进程（M2）。
 * onCreate：读 vpn-command.json → 建 TUN（vpnExtension.createVpnConnection）→
 *           调 CoreBridge.startVpn(session, fd) → 写 vpn-status.json。
 * 轮询 vpn-command.json，发现 action != start 或 sessionId 变了就停。
 */
export default class ClashVpnAbility extends VpnExtensionAbility {
  private connection?: vpnExtension.VpnConnection;
  private connectionCreated: boolean = false;
  private sessionId: string = '';
  private coreVersion: string = '';
  private lastReloadAt: number = 0;
  private lastModeAt: number = 0;
  private commandTimer: number = -1;
  private cleaned: boolean = false;
  private stopping?: Promise<void>;

  onCreate(): void {
    DiagLog.init(this.context.filesDir, 'vpn');
    DiagLog.info('VPN', 'onCreate');
    try {
      this.coreVersion = CoreBridge.version();
    } catch (_e) {
      this.coreVersion = 'unknown';
    }
    DiagLog.info('VPN', 'core version: ' + this.coreVersion);
    const command: VpnCommand | undefined = SessionStore.readCommand(this.context.filesDir);
    if (command === undefined || command.sessionId.length === 0) {
      hilog.error(DOMAIN, TAG, 'missing vpn-command.json, refuse to start');
      return;
    }
    this.sessionId = command.sessionId;
    if (command.action !== 'start') {
      this.publish('stopped', '', 'stopped');
      return;
    }
    this.publish('starting', '', 'init');
    this.commandTimer = setInterval((): void => {
      this.pollCommand();
    }, COMMAND_POLL_MS);
    this.start(command);
  }

  private async start(command: VpnCommand): Promise<void> {
    try {
      this.publish('starting', '', 'tun');
      const conn: vpnExtension.VpnConnection = vpnExtension.createVpnConnection(this.context);
      this.connection = conn;

      const config: vpnExtension.VpnConfig = this.buildVpnConfig(command);
      const fd: number = await this.createTunWithRetry(conn, config);
      this.connectionCreated = true;
      DiagLog.info('VPN', 'TUN created fd=' + fd + ' mtu=' + command.mtu);

      this.publish('starting', '', 'core');
      DiagLog.info('VPN', 'core start request stack=' + command.stack + ' mtu=' + command.mtu);
      let code: number = CoreBridge.startVpn(command, fd);
      if (code === CoreCode.TUN_FAILED) {
        // 鸿蒙 VPN fd 刚创建时偶发 unix.Fstat(..) permission denied，稍等重试同一 fd 即可
        const waits: number[] = [200, 400, 800];
        for (let attempt: number = 0; attempt < waits.length && code === CoreCode.TUN_FAILED; attempt++) {
          DiagLog.warn('VPN', 'start tun failed code=4, retry in ' + waits[attempt] + 'ms');
          await new Promise<void>((resolve: () => void): void => {
            setTimeout((): void => {
              resolve();
            }, waits[attempt]);
          });
          code = CoreBridge.startVpn(command, fd);
        }
      }
      if (code === CoreCode.CONFIG_FAILED) {
        let firstDetail: string = '';
        try {
          firstDetail = CoreBridge.lastError();
        } catch (_e) {
          firstDetail = '';
        }
        DiagLog.error('VPN', 'start failed code=3 (config) ' + firstDetail);
        if (ConfigService.rollbackRuntime(this.context.filesDir)) {
          DiagLog.warn('VPN', 'retry after rollback');
          code = CoreBridge.startVpn(command, fd);
        }
      }
      if (code !== CoreCode.OK) {
        let detail: string = '';
        try {
          detail = CoreBridge.lastError();
        } catch (_e) {
          detail = '';
        }
        throw new Error(`内核启动失败，返回码 ${code}${detail.length > 0 ? '：' + detail : ''}`);
      }
      this.publish('running', '', 'running');
      DiagLog.info('VPN', 'core started, running');
      hilog.info(DOMAIN, TAG, 'vpn running, session=%{public}s', this.sessionId);
    } catch (err) {
      const message: string = ClashVpnAbility.describe(err);
      hilog.error(DOMAIN, TAG, 'start failed: %{public}s', message);
      DiagLog.error('VPN', 'start failed: ' + message);
      await this.releaseResources();
      this.publish('error', message, 'error');
      this.clearTimer();
    }
  }

  private buildVpnConfig(command: VpnCommand): vpnExtension.VpnConfig {
    const link4: vpnExtension.LinkAddress = {
      address: { address: '172.19.0.1', family: 1 },
      prefixLength: 30
    };
    const link6: vpnExtension.LinkAddress = {
      address: { address: 'fdfe:dcba:9876::1', family: 2 },
      prefixLength: 126
    };
    const route4: vpnExtension.RouteInfo = {
      interface: 'vpn-tun',
      destination: { address: { address: '0.0.0.0', family: 1 }, prefixLength: 0 },
      gateway: { address: '172.19.0.1', family: 1 },
      hasGateway: false,
      isDefaultRoute: true
    };
    const route6: vpnExtension.RouteInfo = {
      interface: 'vpn-tun',
      destination: { address: { address: '::', family: 2 }, prefixLength: 0 },
      gateway: { address: 'fdfe:dcba:9876::1', family: 2 },
      hasGateway: false,
      isDefaultRoute: true
    };
    const config: vpnExtension.VpnConfig = {
      addresses: [link4, link6],
      routes: [route4, route6],
      dnsAddresses: ['172.19.0.2'],
      mtu: command.mtu,
      isIPv4Accepted: true,
      isIPv6Accepted: command.ipv6
    };
    // 分应用代理：白名单 → trustedApplications；黑名单 → blockedApplications
    const settings: AppSettingsData = AppSettings.read(this.context.filesDir);
    if (settings.appMode === 'allow' && settings.appList.length > 0) {
      config.trustedApplications = settings.appList;
      DiagLog.info('VPN', 'app access: whitelist count=' + settings.appList.length);
    } else if (settings.appMode === 'deny' && settings.appList.length > 0) {
      config.blockedApplications = settings.appList;
      DiagLog.info('VPN', 'app access: blacklist count=' + settings.appList.length);
    }
    return config;
  }

  /** 2203002 = 系统已有 VPN 连接 / 旧接口未释放，稍等重试 */
  private async createTunWithRetry(conn: vpnExtension.VpnConnection,
    config: vpnExtension.VpnConfig): Promise<number> {
    const delays: number[] = [350, 700];
    for (let attempt: number = 0; ; attempt++) {
      try {
        const fd: number = await conn.create(config);
        return fd;
      } catch (err) {
        const vpnError: BusinessError = err as BusinessError;
        if (vpnError.code === 2203002 && attempt < delays.length) {
          const wait: number = delays[attempt];
          await new Promise<void>((resolve: () => void): void => {
            setTimeout((): void => {
              resolve();
            }, wait);
          });
          continue;
        }
        if (vpnError.code === 2203002) {
          DiagLog.warn('VPN', 'create TUN failed 2203002 (another VPN active)');
          throw new Error('系统已有 VPN 连接，请先断开其他 VPN 后重试（2203002）');
        }
        throw err instanceof Error ? err : new Error(vpnError.message ?? String(err));
      }
    }
  }

  private pollCommand(): void {
    const command: VpnCommand | undefined = SessionStore.readCommand(this.context.filesDir);
    if (command === undefined || command.sessionId !== this.sessionId || command.action !== 'start') {
      this.requestStop();
      return;
    }
    if (command.reloadAt > this.lastReloadAt) {
      this.lastReloadAt = command.reloadAt;
      let valid: boolean = true;
      let msg: string = '';
      try {
        const res: string = CoreBridge.validateConfig(command.configPath);
        const parsed: ValidateResult = JSON.parse(res) as ValidateResult;
        valid = parsed.ok;
        msg = parsed.message ?? '';
      } catch (_e) {
        valid = false;
        msg = 'validate exception';
      }
      DiagLog.info('VPN', 'validateConfig ok=' + valid + (valid ? '' : ' msg=' + msg));
      if (valid) {
        const code: number = CoreBridge.reloadConfig();
        if (code === CoreCode.OK) {
          DiagLog.info('VPN', 'config reloaded');
        } else {
          let detail: string = '';
          try {
            detail = CoreBridge.lastError();
          } catch (_e) {
            detail = '';
          }
          DiagLog.error('VPN', 'reloadConfig failed: ' + detail);
          if (ConfigService.rollbackRuntime(this.context.filesDir)) {
            const c2: number = CoreBridge.reloadConfig();
            DiagLog.warn('VPN', 'reload retried after rollback code=' + c2);
          }
        }
      } else {
        DiagLog.error('VPN', 'config invalid, keep old: ' + msg);
        ConfigService.rollbackRuntime(this.context.filesDir);
        this.publish('running', 'config invalid: ' + msg, 'reload-failed');
      }
    }
    if (command.modeAt > this.lastModeAt) {
      this.lastModeAt = command.modeAt;
      const code: number = CoreBridge.setMode(command.modeRequest);
      if (code === CoreCode.OK) {
        DiagLog.info('VPN', 'mode set to ' + command.modeRequest);
      } else {
        let detail: string = '';
        try {
          detail = CoreBridge.lastError();
        } catch (_e) {
          detail = '';
        }
        DiagLog.error('VPN', 'setMode failed code=' + code + ' ' + detail);
      }
    }
  }

  private requestStop(): void {
    if (this.stopping !== undefined) {
      return;
    }
    DiagLog.info('VPN', 'requestStop');
    this.publish('stopping', '', 'stopping');
    this.stopping = this.finishStop();
  }

  private async finishStop(): Promise<void> {
    try {
      // 扩展进程销毁前必须把 stopped 落盘，否则 UI 一直等到 STOP_TIMEOUT_MS。
      // 先同步停内核 → 写状态 → 再异步销毁连接。
      try {
        CoreBridge.stopVpn();
      } catch (_e) {
      }
      this.publish('stopped', '', 'stopped');
      await this.releaseResources();
    } catch (err) {
      this.publish('error', ClashVpnAbility.describe(err), 'stopped');
    } finally {
      this.clearTimer();
    }
  }

  private async releaseResources(): Promise<void> {
    if (this.cleaned) {
      return;
    }
    this.cleaned = true;
    try {
      const code: number = CoreBridge.stopVpn();
      if (code !== CoreCode.OK && code !== CoreCode.NOT_RUNNING) {
        hilog.warn(DOMAIN, TAG, 'core stop returned %{public}d', code);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'core stop failed: %{public}s', ClashVpnAbility.describe(err));
    }
    if (this.connectionCreated && this.connection !== undefined) {
      try {
        await this.connection.destroy();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'vpn destroy failed: %{public}s', ClashVpnAbility.describe(err));
      }
      this.connectionCreated = false;
    }
    this.connection = undefined;
  }

  private publish(state: VpnState, error: string, stage: string): void {
    const status: VpnStatus = {
      sessionId: this.sessionId,
      state: state,
      stage: stage,
      error: error,
      updatedAt: Date.now(),
      coreVersion: this.coreVersion
    };
    try {
      SessionStore.writeStatus(this.context.filesDir, status);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'write status failed: %{public}s', ClashVpnAbility.describe(err));
    }
  }

  private clearTimer(): void {
    if (this.commandTimer >= 0) {
      clearInterval(this.commandTimer);
      this.commandTimer = -1;
    }
  }

  onDestroy(): void {
    DiagLog.info('VPN', 'onDestroy');
    hilog.info(DOMAIN, TAG, 'destroyed, cleaning up');
    this.requestStop();
  }

  private static describe(err: Object): string {
    const e: BusinessError = err as BusinessError;
    if (e && e.message) {
      return e.message;
    }
    return String(err);
  }
}
