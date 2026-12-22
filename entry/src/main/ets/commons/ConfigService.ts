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
      const normalized: string = ConfigService.normalizeHysteriaBandwidth(yaml);
      if (normalized !== yaml) {
        yaml = normalized;
      }
      DiagLog.info('CFG', 'runtime.yaml from active profile, bytes=' + yaml.length);
    }
    const path: string = ConfigService.writeRuntime(filesDir, yaml);
    return path;
  }

  private static indentOf(line: string): string {
    let i: number = 0;
    while (i < line.length && line.charAt(i) === ' ') {
      i++;
    }
    return line.substring(0, i);
  }

  /**
   * 兼容性修正：部分订阅的 hysteria 节点用 up-mbps / down-mbps，
   * 而 mihomo 只认 up / down（字符串，如 "11 Mbps"）→ 解析会报 "has unset fields: down, up"。
   * 这里把这两种行改写成 up: "N Mbps" / down: "N Mbps"。
   */
  private static normalizeHysteriaBandwidth(yaml: string): string {
    const lines: string[] = yaml.split('\n');
    const out: string[] = [];
    let changed: number = 0;
    for (const line of lines) {
      const trimmed: string = line.trim();
      let replaced: string = line;
      if (trimmed.indexOf('up-mbps:') === 0) {
        const val: string = trimmed.substring('up-mbps:'.length).trim();
        if (val.length > 0) {
          replaced = ConfigService.indentOf(line) + 'up: "' + val + ' Mbps"';
          changed = changed + 1;
        }
      } else if (trimmed.indexOf('down-mbps:') === 0) {
        const val: string = trimmed.substring('down-mbps:'.length).trim();
        if (val.length > 0) {
          replaced = ConfigService.indentOf(line) + 'down: "' + val + ' Mbps"';
          changed = changed + 1;
        }
      }
      out.push(replaced);
    }
    if (changed > 0) {
      DiagLog.info('CFG', 'normalized hysteria bandwidth lines: ' + changed);
    }
    return out.join('\n');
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
