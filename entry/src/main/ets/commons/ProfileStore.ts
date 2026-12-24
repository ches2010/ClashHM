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

interface ProfileIndex {
  activeId: string;
  items: ProfileMeta[];
}

/**
 * 订阅 / 配置存储（多订阅）。
 * - profiles/index.json：订阅列表 + 当前激活 id
 * - profiles/p_<id>.yaml：每份订阅原文
 * - profiles/active.yaml + meta.json：当前激活副本（ConfigService / 运行时读它）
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

  static indexPath(filesDir: string): string {
    return `${ProfileStore.dir(filesDir)}/index.json`;
  }

  static profilePath(filesDir: string, id: string): string {
    return `${ProfileStore.dir(filesDir)}/p_${id}.yaml`;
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

  private static readTextSafe(path: string): string {
    try {
      return fs.readTextSync(path);
    } catch (_e) {
      return '';
    }
  }

  // ---------- index ----------
  private static readIndex(filesDir: string): ProfileIndex {
    ProfileStore.ensureDir(filesDir);
    const raw: string = ProfileStore.readTextSafe(ProfileStore.indexPath(filesDir));
    if (raw.length > 0) {
      try {
        const idx: ProfileIndex = JSON.parse(raw) as ProfileIndex;
        if (idx.items === undefined) {
          idx.items = [];
        }
        return idx;
      } catch (_e) {
      }
    }
    // 旧版单订阅迁移：meta.json + active.yaml → 一条记录
    const idx: ProfileIndex = { activeId: '', items: [] };
    const meta: ProfileMeta | undefined = ProfileStore.readMeta(filesDir);
    const active: string = ProfileStore.readActive(filesDir);
    if (meta !== undefined && active.length > 0) {
      const id: string = 'p1';
      const rec: ProfileMeta = {
        id: id, name: meta.name, source: meta.source, updatedAt: meta.updatedAt, bytes: active.length
      };
      ProfileStore.writeText(ProfileStore.profilePath(filesDir, id), active);
      idx.items.push(rec);
      idx.activeId = id;
      ProfileStore.writeIndex(filesDir, idx);
      DiagLog.info('PROFILE', 'migrated legacy profile to multi-profile index');
    }
    return idx;
  }

  private static writeIndex(filesDir: string, idx: ProfileIndex): void {
    ProfileStore.writeText(ProfileStore.indexPath(filesDir), JSON.stringify(idx));
  }

  static listProfiles(filesDir: string): ProfileMeta[] {
    return ProfileStore.readIndex(filesDir).items;
  }

  static getActiveId(filesDir: string): string {
    return ProfileStore.readIndex(filesDir).activeId;
  }

  // ---------- active 副本（ConfigService 读它） ----------
  private static writeActiveCopy(filesDir: string, yaml: string, rec: ProfileMeta): void {
    ProfileStore.writeText(ProfileStore.activeYamlPath(filesDir), yaml);
    const meta: ProfileMeta = {
      id: rec.id, name: rec.name, source: rec.source, updatedAt: rec.updatedAt, bytes: yaml.length
    };
    ProfileStore.writeText(ProfileStore.metaPath(filesDir), JSON.stringify(meta));
  }

  /** 兼容旧调用：直接写 active.yaml + meta.json */
  static saveActive(filesDir: string, yaml: string, name: string, source: string): ProfileMeta {
    ProfileStore.ensureDir(filesDir);
    const rec: ProfileMeta = {
      id: 'active', name: name, source: source, updatedAt: Date.now(), bytes: yaml.length
    };
    ProfileStore.writeActiveCopy(filesDir, yaml, rec);
    DiagLog.info('PROFILE', `saved active profile name=${name} bytes=${yaml.length}`);
    return rec;
  }

  static readActive(filesDir: string): string {
    return ProfileStore.readTextSafe(ProfileStore.activeYamlPath(filesDir));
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

  /** 拉取订阅（接受 Clash YAML 或 base64 编码的 Clash 配置） */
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

  /** 按 source 保存：同 source 已存在则更新该记录；否则新建；并设为激活 */
  private static saveProfileBySource(filesDir: string, yaml: string, name: string, source: string): ProfileMeta {
    ProfileStore.ensureDir(filesDir);
    const idx: ProfileIndex = ProfileStore.readIndex(filesDir);
    const now: number = Date.now();
    let rec: ProfileMeta | undefined = undefined;
    for (const it of idx.items) {
      if (it.source === source) {
        rec = it;
        break;
      }
    }
    if (rec === undefined) {
      rec = { id: 'p' + now, name: name, source: source, updatedAt: now, bytes: yaml.length };
      idx.items.push(rec);
    } else {
      rec.name = name;
      rec.updatedAt = now;
      rec.bytes = yaml.length;
    }
    ProfileStore.writeText(ProfileStore.profilePath(filesDir, rec.id), yaml);
    idx.activeId = rec.id;
    ProfileStore.writeIndex(filesDir, idx);
    ProfileStore.writeActiveCopy(filesDir, yaml, rec);
    DiagLog.info('PROFILE', `saved profile id=${rec.id} name=${rec.name} bytes=${yaml.length} total=${idx.items.length}`);
    return rec;
  }

  static async importFromUrl(filesDir: string, url: string): Promise<ProfileMeta> {
    const yaml: string = await ProfileStore.fetchYaml(url);
    return ProfileStore.saveProfileBySource(filesDir, yaml, ProfileStore.nameFromUrl(url), url);
  }

  /** 本地 YAML 文本导入（也接受 base64 文本）；每次作为新记录 */
  static importFromText(filesDir: string, text: string, name: string, source: string): ProfileMeta {
    const yaml: string = ProfileStore.normalizeBody(text);
    const src: string = source.length > 0 ? source : ('file:' + Date.now());
    return ProfileStore.saveProfileBySource(filesDir, yaml, name, src);
  }

  /** 切换激活订阅：把 p_<id>.yaml 拷成 active.yaml；返回该记录 */
  static switchProfile(filesDir: string, id: string): ProfileMeta | undefined {
    const idx: ProfileIndex = ProfileStore.readIndex(filesDir);
    let found: ProfileMeta | undefined = undefined;
    for (const it of idx.items) {
      if (it.id === id) {
        found = it;
        break;
      }
    }
    if (found === undefined) {
      return undefined;
    }
    const yaml: string = ProfileStore.readTextSafe(ProfileStore.profilePath(filesDir, id));
    if (yaml.length === 0) {
      return undefined;
    }
    idx.activeId = id;
    ProfileStore.writeIndex(filesDir, idx);
    ProfileStore.writeActiveCopy(filesDir, yaml, found);
    DiagLog.info('PROFILE', 'switched to profile id=' + id + ' name=' + found.name);
    return found;
  }

  /** 删除订阅；若删的是当前激活，自动切到剩下的第一条（没有则清空 active） */
  static deleteProfile(filesDir: string, id: string): void {
    const idx: ProfileIndex = ProfileStore.readIndex(filesDir);
    const keep: ProfileMeta[] = [];
    for (const it of idx.items) {
      if (it.id !== id) {
        keep.push(it);
      }
    }
    idx.items = keep;
    try {
      fs.unlinkSync(ProfileStore.profilePath(filesDir, id));
    } catch (_e) {
    }
    if (idx.activeId === id) {
      if (keep.length > 0) {
        idx.activeId = keep[0].id;
        const yaml: string = ProfileStore.readTextSafe(ProfileStore.profilePath(filesDir, keep[0].id));
        ProfileStore.writeActiveCopy(filesDir, yaml, keep[0]);
      } else {
        idx.activeId = '';
        ProfileStore.writeText(ProfileStore.activeYamlPath(filesDir), '');
      }
    }
    ProfileStore.writeIndex(filesDir, idx);
    DiagLog.info('PROFILE', 'deleted profile id=' + id + ' remain=' + keep.length);
  }
}
