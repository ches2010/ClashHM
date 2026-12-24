import { fileIo as fs } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { DiagLog } from './DiagLog';

export interface ProfileMeta {
  id: string;
  name: string;
  source: string;
  updatedAt: number;
  bytes: number;
}

/**
 * 订阅 / 配置存储（M3 精简版）。
 * 目前只保留一份 active 配置（profiles/active.yaml + meta.json）。
 * 落盘的是订阅 YAML 原文；运行时合成（runtime.yaml）由 ConfigService 负责。
 */
export class ProfileStore {
  static dir(filesDir: string): string {
    return `${filesDir}/profiles`;
  }

  static activeYamlPath(filesDir: string): string {
    return `${ProfileStore.dir(filesDir)}/active.yaml`;
  }

  static metaPath(filesDir: string): string {
    return `${ProfileStore.dir(filesDir)}/meta.json`;
  }

  static ensureDir(filesDir: string): void {
    try {
      if (!fs.accessSync(ProfileStore.dir(filesDir))) {
        fs.mkdirSync(ProfileStore.dir(filesDir));
      }
    } catch (_e) {
    }
  }

  private static writeText(path: string, content: string): void {
    const f: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(f.fd, content);
    } finally {
      fs.closeSync(f);
    }
  }

  static saveActive(filesDir: string, yaml: string, name: string, source: string): ProfileMeta {
    ProfileStore.ensureDir(filesDir);
    ProfileStore.writeText(ProfileStore.activeYamlPath(filesDir), yaml);
    const meta: ProfileMeta = {
      id: 'active',
      name: name,
      source: source,
      updatedAt: Date.now(),
      bytes: yaml.length
    };
    ProfileStore.writeText(ProfileStore.metaPath(filesDir), JSON.stringify(meta));
    DiagLog.info('PROFILE', `saved active profile name=${name} bytes=${yaml.length}`);
    return meta;
  }

  static readActive(filesDir: string): string {
    try {
      return fs.readTextSync(ProfileStore.activeYamlPath(filesDir));
    } catch (_e) {
      return '';
    }
  }

  static readMeta(filesDir: string): ProfileMeta | undefined {
    try {
      return JSON.parse(fs.readTextSync(ProfileStore.metaPath(filesDir))) as ProfileMeta;
    } catch (_e) {
      return undefined;
    }
  }

  private static isClashYaml(body: string): boolean {
    return body.indexOf('proxies') >= 0 || body.indexOf('rules') >= 0 || body.indexOf('proxy-groups') >= 0;
  }

  /** 订阅/文件内容归一化：原样 YAML，或 base64 编码的 YAML → 返回 YAML 文本；都不是则抛错 */
  static normalizeBody(body: string): string {
    // 去 UTF-8 BOM 与首尾空白
    let text: string = body;
    if (text.length > 0 && text.charCodeAt(0) === 0xFEFF) {
      text = text.substring(1);
    }
    if (ProfileStore.isClashYaml(text)) {
      return text;
    }
    const cleaned: string = text.replace(/\s+/g, '').replace(/-/g, '+').replace(/_/g, '/');
    if (cleaned.length >= 16 && /^[A-Za-z0-9+/=]+$/.test(cleaned)) {
      try {
        const helper: util.Base64Helper = new util.Base64Helper();
        const bytes: Uint8Array = helper.decodeSync(cleaned);
        const decoded: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
        if (ProfileStore.isClashYaml(decoded)) {
          DiagLog.info('PROFILE', 'decoded base64 body bytes=' + decoded.length);
          return decoded;
        }
      } catch (_e) {
      }
    }
    throw new Error('内容不是 Clash YAML（也非 base64 编码的 Clash 配置）');
  }

  private static nameFromUrl(url: string): string {
    let s: string = url;
    const cut: number = s.indexOf('?');
    if (cut > 0) {
      s = s.substring(0, cut);
    }
    if (s.length > 60) {
      s = s.substring(0, 60);
    }
    return s;
  }

  /** 拉取订阅（只接受 Clash YAML；base64 分享链接暂不支持） */
  static async fetchYaml(url: string): Promise<string> {
    DiagLog.info('PROFILE', 'fetch subscription: ' + ProfileStore.nameFromUrl(url));
    const req: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 15000,
        readTimeout: 25000,
        header: { 'User-Agent': 'ClashHM/0.1 (ClashMeta)' }
      };
      const res: http.HttpResponse = await req.request(url, options);
      if (res.responseCode < 200 || res.responseCode >= 300) {
        throw new Error('订阅拉取失败：HTTP ' + res.responseCode);
      }
      const body: string = res.result as string;
      return ProfileStore.normalizeBody(body);
    } finally {
      req.destroy();
    }
  }

  static async importFromUrl(filesDir: string, url: string): Promise<ProfileMeta> {
    const yaml: string = await ProfileStore.fetchYaml(url);
    return ProfileStore.saveActive(filesDir, yaml, ProfileStore.nameFromUrl(url), url);
  }

  /** 本地 YAML 文本导入（也接受 base64 文本） */
  static importFromText(filesDir: string, text: string, name: string, source: string): ProfileMeta {
    const yaml: string = ProfileStore.normalizeBody(text);
    return ProfileStore.saveActive(filesDir, yaml, name, source);
  }
}
