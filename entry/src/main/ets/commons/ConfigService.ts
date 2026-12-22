import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';
import { ProfileStore } from './ProfileStore';

/**
 * 运行时配置（M3 精简版）。
 * - 有 active 订阅：runtime.yaml = 订阅 YAML 原文（controller/secret/tun 由 native/bridge 覆盖）
 * - 没有订阅：写一份最小可用配置（mixed-port + rule + DNS + MATCH,DIRECT）
 * 后续再做：内核校验 → 原子替换 → 失败回滚（M3.5）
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

  private static writeRuntime(filesDir: string, yaml: string): string {
    const dir: string = ConfigService.runtimeDir(filesDir);
    const path: string = ConfigService.runtimePath(filesDir);
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
    } catch (_e) {
    }
    const f: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(f.fd, yaml);
    } finally {
      fs.closeSync(f);
    }
    return path;
  }

  /** 用当前 active 订阅（或最小配置）重建 runtime.yaml */
  static rebuildRuntime(filesDir: string): string {
    const active: string = ProfileStore.readActive(filesDir);
    let yaml: string = active;
    if (yaml.trim().length === 0) {
      yaml = MINIMAL_RUNTIME_YAML;
      DiagLog.info('CFG', 'using minimal runtime.yaml');
    } else {
      DiagLog.info('CFG', 'runtime.yaml from active profile, bytes=' + yaml.length);
    }
    const path: string = ConfigService.writeRuntime(filesDir, yaml);
    return path;
  }

  /** 确保 runtime.yaml 存在；否则重建 */
  static ensureRuntimeConfig(filesDir: string): string {
    const path: string = ConfigService.runtimePath(filesDir);
    let exists: boolean = false;
    try {
      exists = fs.accessSync(path);
    } catch (_e) {
      exists = false;
    }
    if (exists) {
      return path;
    }
    return ConfigService.rebuildRuntime(filesDir);
  }
}
