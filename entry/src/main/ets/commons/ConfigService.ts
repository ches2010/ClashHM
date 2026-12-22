import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';

/**
 * 运行时配置（M3 占位版）。
 * 目前只保证 runtime.yaml 存在（最小可用：mixed-port + rule + DNS + MATCH,DIRECT）。
 * 后续 M3 会替换为：订阅 → 合成 → 内核校验 → 原子替换 → 失败回滚。
 * 注意：controller 地址/secret 与 tun 由 native/bridge 在加载时强制覆写，这里不需要写。
 */
const MINIMAL_RUNTIME_YAML: string = `mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
dns:
  enable: true
  listen: 0.0.0.0:1053
  nameserver:
    - 223.5.5.5
    - 119.29.29.29
rules:
  - MATCH,DIRECT
`;

export class ConfigService {
  static runtimeDir(filesDir: string): string {
    return `${filesDir}/config`;
  }

  static runtimePath(filesDir: string): string {
    return `${ConfigService.runtimeDir(filesDir)}/runtime.yaml`;
  }

  /** 确保 runtime.yaml 存在；返回其路径 */
  static ensureRuntimeConfig(filesDir: string): string {
    const dir: string = ConfigService.runtimeDir(filesDir);
    const path: string = ConfigService.runtimePath(filesDir);
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
    } catch (_e) {
    }
    let exists: boolean = false;
    try {
      exists = fs.accessSync(path);
    } catch (_e) {
      exists = false;
    }
    if (!exists) {
      const f: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, MINIMAL_RUNTIME_YAML);
      } finally {
        fs.closeSync(f);
      }
      DiagLog.info('CFG', 'wrote minimal runtime.yaml');
    }
    return path;
  }
}
