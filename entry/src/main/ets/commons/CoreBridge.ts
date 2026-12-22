import nativeCore from 'libclashhm_napi.so';

/** 与 docs/technical-plan.md 5.1 的 vpn-command.json 对应 */
export interface SessionParams {
  version: number;
  action: 'start' | 'stop';
  stack: 'system' | 'gvisor' | 'mixed';
  mtu: number;
  ipv6: boolean;
  controllerPort: number;
  secret: string;
  configPath: string;
  inet4Address: string;
  inet6Address: string;
  dnsHijack: string;
}

/** 与 native/bridge/main.go 的返回码对应 */
export enum CoreCode {
  OK = 0,
  INVALID_ARG = 1,
  SESSION_INVALID = 2,
  CONFIG_FAILED = 3,
  TUN_FAILED = 4,
  NOT_RUNNING = 5,
  RELOAD_FAILED = 6
}

interface NativeCore {
  startVpn(sessionJson: string, fd: number): number;
  stopVpn(): number;
  reloadConfig(): number;
  validateConfig(yamlPath: string): string;
  version(): string;
  lastError(): string;
  setMode(mode: string): number;
}

const core: NativeCore = nativeCore as NativeCore;

export class CoreBridge {
  /** 启动内核并绑定 TUN fd；TUN 由 VpnExtensionAbility 负责创建 */
  static startVpn(session: SessionParams, tunFd: number): number {
    return core.startVpn(JSON.stringify(session), tunFd);
  }

  static stopVpn(): number {
    return core.stopVpn();
  }

  static reloadConfig(): number {
    return core.reloadConfig();
  }

  /** 返回 {"ok":boolean,"message":string} */
  static validateConfig(yamlPath: string): string {
    return core.validateConfig(yamlPath);
  }

  static version(): string {
    return core.version();
  }

  /** 最近一次失败原因（成功后清空） */
  static lastError(): string {
    return core.lastError();
  }

  /** 切换出站模式：rule / global / direct（tunnel.SetMode） */
  static setMode(mode: string): number {
    return core.setMode(mode);
  }
}
