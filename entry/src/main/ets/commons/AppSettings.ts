import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';

export type TunStack = 'system' | 'gvisor' | 'mixed';

export interface AppSettingsData {
  stack: TunStack;
  mtu: number;
}

/** 轻量设置存储（filesDir/settings.json，tmp + rename 原子写）。目前：协议栈 / MTU */
export class AppSettings {
  private static readonly FILE: string = 'settings.json';

  static path(filesDir: string): string {
    return `${filesDir}/${AppSettings.FILE}`;
  }

  static defaults(): AppSettingsData {
    const d: AppSettingsData = { stack: 'system', mtu: 1400 };
    return d;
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
      DiagLog.info('SET', 'saved stack=' + data.stack + ' mtu=' + data.mtu);
    } catch (_e) {
      DiagLog.warn('SET', 'save settings failed');
    }
  }
}
