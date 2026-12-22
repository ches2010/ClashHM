import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DiagLog } from './DiagLog';

const GEO_FILES: string[] = ['geoip.metadb', 'geosite.dat'];

/**
 * 把 HAP rawfile/geo/ 下的 Geo 数据（geoip.metadb / geosite.dat）写到沙箱。
 * Go 桥把 mihomo 的 home dir 设为 runtime.yaml 所在目录；若那里没有 geo 数据，
 * mihomo 会在解析配置时联网下载，而连接瞬间 TUN 已接管、内核 DNS 未就绪 → 下载失败。
 * 所以随包内置，首次连接前解压到文件系统，离线可用。
 */
export class GeoAssets {
  static async ensure(context: common.UIAbilityContext, targetDir: string): Promise<void> {
    for (const name of GEO_FILES) {
      const target: string = `${targetDir}/${name}`;
      let exists: boolean = false;
      try {
        exists = fs.accessSync(target);
      } catch (_e) {
        exists = false;
      }
      if (exists) {
        continue;
      }
      try {
        const data: Uint8Array = await context.resourceManager.getRawFileContent(`geo/${name}`);
        const f: fs.File = fs.openSync(target, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(f.fd, data.buffer);
        } finally {
          fs.closeSync(f);
        }
        DiagLog.info('GEO', `seeded ${name} bytes=${data.byteLength}`);
      } catch (err) {
        DiagLog.warn('GEO', `seed ${name} failed: ${String(err)}`);
      }
    }
  }
}
