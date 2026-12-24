import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';

export type TunStack = 'system' | 'gvisor' | 'mixed';
export type AppAccessMode = 'off' | 'allow' | 'deny';

export interface AppSettingsData {
  stack: TunStack;
  mtu: number;
  appMode: AppAccessMode;
  appList: string[];
  appLabels: Record<string, string>;
  autoUpdateHours: number;
}

/** 轻量设置存储（filesDir/settings.json，tmp + rename 原子写）：协议栈 / MTU / 分应用 */
export class AppSettings {
  private static readonly FILE: string = 'settings.json';
  static readonly MAX_APPS: number = 256;

  static path(filesDir: string): string {
    return `${filesDir}/${AppSettings.FILE}`;
  }

  static defaults(): AppSettingsData {
    const d: AppSettingsData = { stack: 'system', mtu: 1400, appMode: 'off', appList: [], appLabels: {}, autoUpdateHours: 0 };
    return d;
  }

  static isBundleName(name: string): boolean {
    return name.length >= 7 && name.length <= 128 &&
      /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$/.test(name);
  }

  /** 逗号/空格/分号分隔 → 合法去重的包名数组 */
  static parseList(text: string): string[] {
    const out: string[] = [];
    const parts: string[] = text.split(/[,\s;，；]+/);
    for (const p of parts) {
      const name: string = p.trim();
      if (name.length === 0 || out.indexOf(name) >= 0) {
        continue;
      }
      if (!AppSettings.isBundleName(name)) {
        continue;
      }
      if (out.length >= AppSettings.MAX_APPS) {
        break;
      }
      out.push(name);
    }
    return out;
  }

  static read(filesDir: string): AppSettingsData {
    const d: AppSettingsData = AppSettings.defaults();
    try {
      const raw: string = fs.readTextSync(AppSettings.path(filesDir));
      const parsed: AppSettingsData = JSON.parse(raw) as AppSettingsData;
      if (parsed.stack === 'system' || parsed.stack === 'gvisor' || parsed.stack === 'mixed') {
        d.stack = parsed.stack;
      }
      if (parsed.mtu >= 1280 && parsed.mtu <= 1500) {
        d.mtu = parsed.mtu;
      }
      if (parsed.appMode === 'off' || parsed.appMode === 'allow' || parsed.appMode === 'deny') {
        d.appMode = parsed.appMode;
      }
      if (Array.isArray(parsed.appList)) {
        const list: string[] = [];
        for (const item of parsed.appList) {
          if (typeof item === 'string' && AppSettings.isBundleName(item) && list.indexOf(item) < 0) {
            list.push(item);
          }
        }
        d.appList = list;
      }
      if (parsed.autoUpdateHours === 0 || parsed.autoUpdateHours === 12 || parsed.autoUpdateHours === 24 ||
        parsed.autoUpdateHours === 72) {
        d.autoUpdateHours = parsed.autoUpdateHours;
      }
      if (parsed.appLabels !== undefined && parsed.appLabels !== null) {
        const labels: Record<string, string> = {};
        const keys: string[] = Object.keys(parsed.appLabels);
        for (const k of keys) {
          const v: string = parsed.appLabels[k];
          if (typeof v === 'string' && v.length > 0) {
            labels[k] = v;
          }
        }
        d.appLabels = labels;
      }
    } catch (_e) {
    }
    return d;
  }

  static write(filesDir: string, data: AppSettingsData): void {
    try {
      const target: string = AppSettings.path(filesDir);
      const temporary: string = target + '.tmp';
      const file: fs.File = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, JSON.stringify(data));
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(temporary, target);
      DiagLog.info('SET', 'saved stack=' + data.stack + ' mtu=' + data.mtu +
        ' appMode=' + data.appMode + ' apps=' + data.appList.length +
        ' autoUpdate=' + data.autoUpdateHours);
    } catch (_e) {
      DiagLog.warn('SET', 'save settings failed');
    }
  }
}
