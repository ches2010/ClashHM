import { fileIo as fs } from '@kit.CoreFileKit';

export type VpnState = 'starting' | 'running' | 'stopping' | 'stopped' | 'error';

/** vpn-command.json（docs/technical-plan.md 5.1 + 会话标识） */
export interface VpnCommand {
  version: number;
  sessionId: string;
  action: 'start' | 'stop';
  requestedAt: number;
  stack: 'system' | 'gvisor' | 'mixed';
  mtu: number;
  ipv6: boolean;
  controllerPort: number;
  secret: string;
  configPath: string;
  inet4Address: string;
  inet6Address: string;
  dnsHijack: string;
  /** 热重载序号：UI 改完配置后写入新的时间戳，VPN 扩展轮询到后调 reloadConfig() */
  reloadAt: number;
  /** 模式切换：UI 写入目标模式（rule/global/direct）与时间戳，VPN 扩展轮询到后调 setMode() */
  modeRequest: string;
  modeAt: number;
}

/** vpn-status.json（docs/technical-plan.md 5.2） */
export interface VpnStatus {
  sessionId: string;
  state: VpnState;
  stage: string;
  error: string;
  updatedAt: number;
  coreVersion: string;
}

/**
 * vpn-command.json / vpn-status.json 的读写（原子写：tmp + rename）。
 * 仅使用 filesDir（应用沙箱），不涉及网络与外部存储。
 */
export class SessionStore {
  static readonly COMMAND_FILE: string = 'vpn-command.json';
  static readonly STATUS_FILE: string = 'vpn-status.json';

  static commandPath(filesDir: string): string {
    return `${filesDir}/${SessionStore.COMMAND_FILE}`;
  }

  static statusPath(filesDir: string): string {
    return `${filesDir}/${SessionStore.STATUS_FILE}`;
  }

  private static writeJson(targetPath: string, content: string): void {
    const temporary: string = `${targetPath}.tmp`;
    const file: fs.File = fs.openSync(
      temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC
    );
    try {
      fs.writeSync(file.fd, content);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temporary, targetPath);
  }

  static writeCommand(filesDir: string, command: VpnCommand): void {
    SessionStore.writeJson(SessionStore.commandPath(filesDir), JSON.stringify(command));
  }

  static readCommand(filesDir: string): VpnCommand | undefined {
    try {
      return JSON.parse(fs.readTextSync(SessionStore.commandPath(filesDir))) as VpnCommand;
    } catch (_err) {
      return undefined;
    }
  }

  static writeStatus(filesDir: string, status: VpnStatus): void {
    SessionStore.writeJson(SessionStore.statusPath(filesDir), JSON.stringify(status));
  }

  static readStatus(filesDir: string): VpnStatus | undefined {
    try {
      return JSON.parse(fs.readTextSync(SessionStore.statusPath(filesDir))) as VpnStatus;
    } catch (_err) {
      return undefined;
    }
  }
}
