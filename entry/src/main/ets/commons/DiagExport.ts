import { common } from '@kit.AbilityKit';
import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { SessionStore } from './SessionStore';
import { DiagLog } from './DiagLog';

/**
 * 诊断导出：组装报告 → 写一份到沙箱 logs/clashhm-diag-<ts>.txt → 弹系统保存面板让用户选位置。
 * 报告包含：设备信息、vpn-status.json、vpn-command.json（secret 打码）、ui/vpn 两份日志。
 */
export class DiagExport {
  private static readText(path: string): string {
    try {
      return fs.readTextSync(path);
    } catch (_e) {
      return '(none)';
    }
  }

  private static appendListing(dir: string, out: string[]): void {
    try {
      const names: string[] = fs.listFileSync(dir);
      names.sort();
      if (names.length === 0) {
        out.push('(empty)');
        return;
      }
      for (const name of names) {
        let size: number = -1;
        try {
          size = fs.statSync(`${dir}/${name}`).size;
        } catch (_e) {
          size = -1;
        }
        out.push(`${name}\t${size}`);
      }
    } catch (_e) {
      out.push('(none)');
    }
  }

  static buildReport(filesDir: string): string {
    const out: string[] = [];
    out.push('=== ClashHM diagnostic report ===');
    out.push('time: ' + new Date().toISOString());
    out.push('device: ' + deviceInfo.brand + ' ' + deviceInfo.productModel);
    out.push('os: ' + deviceInfo.osFullName + ' (API ' + deviceInfo.sdkApiVersion + ')');
    out.push('filesDir: ' + filesDir);
    out.push('');
    out.push('--- vpn-status.json ---');
    out.push(DiagExport.readText(SessionStore.statusPath(filesDir)));
    out.push('');
    out.push('--- vpn-command.json (secret redacted) ---');
    let command: string = DiagExport.readText(SessionStore.commandPath(filesDir));
    command = command.replace(/"secret"\s*:\s*"[^"]*"/g, '"secret":"***"');
    out.push(command);
    out.push('');
    out.push('--- dir: files ---');
    DiagExport.appendListing(filesDir, out);
    out.push('');
    out.push('--- dir: files/config ---');
    DiagExport.appendListing(`${filesDir}/config`, out);
    out.push('');
    out.push('--- forms.json ---');
    out.push(DiagExport.readText(`${filesDir}/forms.json`));
    out.push('');
    out.push('--- settings.json ---');
    out.push(DiagExport.readText(`${filesDir}/settings.json`));
    out.push('');
    out.push('--- config/netdiag.log ---');
    out.push(DiagExport.readText(`${filesDir}/config/netdiag.log`));
    out.push('');
    out.push('--- log: ui ---');
    out.push(DiagExport.readText(`${filesDir}/logs/clashhm-ui.log`));
    out.push('--- log: vpn ---');
    out.push(DiagExport.readText(`${filesDir}/logs/clashhm-vpn.log`));
    out.push('--- recent in-memory lines ---');
    out.push(DiagLog.recent(100).join('\n'));
    out.push('=== end ===');
    return out.join('\n');
  }

  static async save(context: common.UIAbilityContext): Promise<string> {
    const report: string = DiagExport.buildReport(context.filesDir);
    const stamp: string = `${Date.now()}`;

    // 1) 沙箱留一份（可用 hdc file recv 取）
    const dir: string = `${context.filesDir}/logs`;
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
    } catch (_e) {
    }
    try {
      const sandboxPath: string = `${dir}/clashhm-diag-${stamp}.txt`;
      const f: fs.File = fs.openSync(sandboxPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, report);
      } finally {
        fs.closeSync(f);
      }
    } catch (_e) {
    }

    // 2) 让用户选保存位置
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [`clashhm-diag-${stamp}.txt`];
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    const uris: Array<string> = await documentPicker.save(options);
    if (uris.length === 0) {
      return '';
    }
    const out: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(out.fd, report);
    } finally {
      fs.closeSync(out);
    }
    return uris[0];
  }
}
