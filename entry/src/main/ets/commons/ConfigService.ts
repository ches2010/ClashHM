import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';
import { ProfileStore } from './ProfileStore';

/**
 * 运行时配置（M3 精简版）。
 * - 有 active 订阅：runtime.yaml = 订阅 YAML 原文（会先做兼容性修正），controller/secret/tun 由 native/bridge 覆盖
 * - 没有订阅：写一份最小可用配置（mixed-port + rule + DNS + MATCH,DIRECT）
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

  static stagingPath(filesDir: string): string {
    return `${ConfigService.runtimeDir(filesDir)}/runtime.yaml.staging`;
  }

  static bakPath(filesDir: string): string {
    return `${ConfigService.runtimeDir(filesDir)}/runtime.yaml.bak`;
  }

  private static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (_e) {
      return false;
    }
  }

  private static copyText(src: string, dst: string): void {
    const text: string = fs.readTextSync(src);
    const f: fs.File = fs.openSync(dst, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(f.fd, text);
    } finally {
      fs.closeSync(f);
    }
  }

  /** 写入流程：staging → 旧文件备份 .bak → rename 原子替换 */
  private static writeRuntime(filesDir: string, yaml: string): string {
    const dir: string = ConfigService.runtimeDir(filesDir);
    const path: string = ConfigService.runtimePath(filesDir);
    const staging: string = ConfigService.stagingPath(filesDir);
    const bak: string = ConfigService.bakPath(filesDir);
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
    } catch (_e) {
    }
    const f: fs.File = fs.openSync(staging, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(f.fd, yaml);
    } finally {
      fs.closeSync(f);
    }
    if (ConfigService.exists(path)) {
      try {
        ConfigService.copyText(path, bak);
      } catch (_e) {
      }
    }
    fs.renameSync(staging, path);
    return path;
  }

  /** 用 .bak 覆盖当前 runtime.yaml（校验/应用失败时回滚）；返回是否回滚成功 */
  static rollbackRuntime(filesDir: string): boolean {
    const path: string = ConfigService.runtimePath(filesDir);
    const bak: string = ConfigService.bakPath(filesDir);
    if (!ConfigService.exists(bak)) {
      return false;
    }
    try {
      if (ConfigService.exists(path)) {
        try {
          ConfigService.copyText(path, path + '.bad');
        } catch (_e) {
        }
      }
      ConfigService.copyText(bak, path);
      DiagLog.warn('CFG', 'runtime.yaml rolled back from .bak');
      return true;
    } catch (_e) {
      return false;
    }
  }

  /** 用当前 active 订阅（或最小配置）重建 runtime.yaml */
  static rebuildRuntime(filesDir: string): string {
    const active: string = ProfileStore.readActive(filesDir);
    let yaml: string = active;
    if (yaml.trim().length === 0) {
      yaml = MINIMAL_RUNTIME_YAML;
      DiagLog.info('CFG', 'using minimal runtime.yaml');
    } else {
      yaml = ConfigService.normalizeProfile(yaml);
      DiagLog.info('CFG', 'runtime.yaml from active profile, bytes=' + yaml.length);
    }
    return ConfigService.writeRuntime(filesDir, yaml);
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

  private static indentOf(line: string): string {
    let i: number = 0;
    while (i < line.length && line.charAt(i) === ' ') {
      i++;
    }
    return line.substring(0, i);
  }

  private static unquote(text: string): string {
    let out: string = '';
    for (let i: number = 0; i < text.length; i++) {
      const c: string = text.charAt(i);
      if (c !== '"' && c !== "'") {
        out = out + c;
      }
    }
    return out.trim();
  }

  private static isBase64(text: string): boolean {
    if (text.length === 0 || text.length % 4 !== 0) {
      return false;
    }
    for (let i: number = 0; i < text.length; i++) {
      const c: string = text.charAt(i);
      const code: number = text.charCodeAt(i);
      const isAlnum: boolean = (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || (code >= 48 && code <= 57);
      const isSym: boolean = c === '+' || c === '/' || c === '=';
      if (!isAlnum && !isSym) {
        return false;
      }
    }
    return true;
  }

  private static stripDash(trimmed: string): string {
    if (trimmed.indexOf('- ') === 0) {
      return trimmed.substring(2).trim();
    }
    return trimmed;
  }

  /**
   * 兼容性修正（逐行，只处理 proxies: 段里 type: hysteria 的节点）：
   * 1) up-mbps / down-mbps → up / down + " Mbps"（mihomo 的 HysteriaOption 只认 up/down，且必填）
   * 2) 明文 auth（非 base64）→ auth-str（mihomo 对 auth 强制 base64 解码，否则报 illegal base64）
   * 3) auth_str（下划线）→ auth-str；若已有 auth-str 则删除重复行
   */
  private static normalizeProfile(yaml: string): string {
    const lines: string[] = yaml.split('\n');
    let start: number = -1;
    for (let i: number = 0; i < lines.length; i++) {
      if (lines[i].trim() === 'proxies:') {
        start = i;
        break;
      }
    }
    if (start < 0) {
      return yaml;
    }

    let end: number = lines.length;
    for (let i: number = start + 1; i < lines.length; i++) {
      const ln: string = lines[i];
      if (ln.length === 0) {
        continue;
      }
      if (ln.charAt(0) !== ' ' && ln.charAt(0) !== '-') {
        end = i;
        break;
      }
    }

    const out: string[] = [];
    for (let i: number = 0; i <= start; i++) {
      out.push(lines[i]);
    }

    let changed: number = 0;
    let i: number = start + 1;
    while (i < end) {
      let j: number = i + 1;
      while (j < end) {
        const ln: string = lines[j];
        if (ln.length > 1 && ln.charAt(0) === '-' && ln.charAt(1) === ' ') {
          break;
        }
        j++;
      }
      // 先判断块类型与是否已有 auth-str
      let blockType: string = '';
      let hasAuthStr: boolean = false;
      for (let k: number = i; k < j; k++) {
        const stripped: string = ConfigService.stripDash(lines[k].trim());
        if (stripped.indexOf('type:') === 0) {
          blockType = ConfigService.unquote(stripped.substring(5));
        } else if (stripped.indexOf('auth-str:') === 0) {
          hasAuthStr = true;
        }
      }
      for (let k: number = i; k < j; k++) {
        let line: string = lines[k];
        if (blockType === 'hysteria') {
          const trimmed: string = line.trim();
          const stripped: string = ConfigService.stripDash(trimmed);
          const indent: string = lines[k].charAt(0) === '-' ? '' : ConfigService.indentOf(line);
          if (trimmed.charAt(0) !== '-' && stripped.indexOf('up-mbps:') === 0) {
            const val: string = ConfigService.unquote(stripped.substring('up-mbps:'.length));
            if (val.length > 0) {
              line = indent + 'up: "' + val + ' Mbps"';
              changed = changed + 1;
            }
          } else if (trimmed.charAt(0) !== '-' && stripped.indexOf('down-mbps:') === 0) {
            const val: string = ConfigService.unquote(stripped.substring('down-mbps:'.length));
            if (val.length > 0) {
              line = indent + 'down: "' + val + ' Mbps"';
              changed = changed + 1;
            }
          } else if (trimmed.charAt(0) !== '-' && stripped.indexOf('auth:') === 0) {
            const rawVal: string = stripped.substring('auth:'.length).trim();
            if (!ConfigService.isBase64(ConfigService.unquote(rawVal))) {
              if (hasAuthStr) {
                line = '';  // 已有 auth-str，丢弃无效的明文 auth
              } else {
                line = indent + 'auth-str: ' + rawVal;
              }
              changed = changed + 1;
            }
          } else if (trimmed.charAt(0) !== '-' && stripped.indexOf('auth_str:') === 0) {
            if (hasAuthStr) {
              line = '';
            } else {
              line = indent + 'auth-str: ' + stripped.substring('auth_str:'.length).trim();
            }
            changed = changed + 1;
          }
        }
        if (line.length > 0 || lines[k].trim().length === 0) {
          out.push(line);
        }
      }
      i = j;
    }

    for (let k: number = end; k < lines.length; k++) {
      out.push(lines[k]);
    }
    if (changed > 0) {
      DiagLog.info('CFG', 'normalized profile lines: ' + changed);
    }
    return out.join('\n');
  }
}
