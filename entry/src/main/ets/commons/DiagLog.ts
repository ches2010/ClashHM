import { fileIo as fs } from '@kit.CoreFileKit';

const MAX_BYTES: number = 64 * 1024;
const MAX_LINES: number = 400;

/**
 * 诊断日志（写沙箱 filesDir/logs/clashhm-<role>.log，64KB 轮转）。
 * role: 'ui'（UI 进程）| 'vpn'（VPN 扩展进程）。
 */
export class DiagLog {
  private static filesDir: string = '';
  private static role: string = 'ui';
  private static lines: string[] = [];

  static init(filesDir: string, role: string): void {
    DiagLog.filesDir = filesDir;
    DiagLog.role = role;
    DiagLog.ensureDir();
  }

  static dirPath(): string {
    return `${DiagLog.filesDir}/logs`;
  }

  static logPath(): string {
    return `${DiagLog.dirPath()}/clashhm-${DiagLog.role}.log`;
  }

  private static ensureDir(): void {
    try {
      if (!fs.accessSync(DiagLog.dirPath())) {
        fs.mkdirSync(DiagLog.dirPath());
      }
    } catch (_e) {
    }
  }

  static info(tag: string, message: string): void {
    DiagLog.write('I', tag, message);
  }

  static warn(tag: string, message: string): void {
    DiagLog.write('W', tag, message);
  }

  static error(tag: string, message: string): void {
    DiagLog.write('E', tag, message);
  }

  private static write(level: string, tag: string, message: string): void {
    const line: string = `${new Date().toISOString()} ${level}/${tag} ${message}`;
    DiagLog.lines.push(line);
    if (DiagLog.lines.length > MAX_LINES) {
      DiagLog.lines.shift();
    }
    if (DiagLog.filesDir.length === 0) {
      return;
    }
    try {
      DiagLog.ensureDir();
      const path: string = DiagLog.logPath();
      let size: number = 0;
      try {
        size = fs.statSync(path).size;
      } catch (_e) {
        size = 0;
      }
      if (size > MAX_BYTES) {
        const old: string = `${path}.1`;
        try {
          if (fs.accessSync(old)) {
            fs.unlinkSync(old);
          }
        } catch (_e2) {
        }
        try {
          fs.renameSync(path, old);
        } catch (_e3) {
        }
      }
      const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.APPEND);
      try {
        fs.writeSync(file.fd, line + '\n');
      } finally {
        fs.closeSync(file);
      }
    } catch (_e) {
    }
  }

  static recent(count: number): string[] {
    const start: number = Math.max(0, DiagLog.lines.length - count);
    return DiagLog.lines.slice(start);
  }
}
