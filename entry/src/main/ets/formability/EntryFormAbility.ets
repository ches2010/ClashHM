import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SessionStore, VpnStatus } from '../commons/SessionStore';
import { DiagLog } from '../commons/DiagLog';

/** 2×2 桌面卡片：显示连接状态，点击拉起应用 */
export default class EntryFormAbility extends FormExtensionAbility {
  private formsFile(): string {
    return `${this.context.filesDir}/forms.json`;
  }

  private readIds(): string[] {
    try {
      return JSON.parse(fs.readTextSync(this.formsFile())) as string[];
    } catch (_e) {
      return [];
    }
  }

  private writeIds(ids: string[]): void {
    try {
      const f: fs.File = fs.openSync(this.formsFile(), fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, JSON.stringify(ids));
      } finally {
        fs.closeSync(f);
      }
    } catch (_e) {
    }
  }

  private buildData(): Record<string, string> {
    const status: VpnStatus | undefined = SessionStore.readStatus(this.context.filesDir);
    let state: string = '未连接';
    if (status !== undefined) {
      if (status.state === 'running') {
        state = '已连接';
      } else if (status.state === 'starting') {
        state = '连接中...';
      } else if (status.state === 'stopping') {
        state = '断开中...';
      } else if (status.state === 'error') {
        state = '连接失败';
      }
    }
    const data: Record<string, string> = {};
    data['statusText'] = state;
    const now: Date = new Date();
    const hh: string = ('0' + now.getHours().toString()).slice(-2);
    const mm: string = ('0' + now.getMinutes().toString()).slice(-2);
    data['hintText'] = '点击打开 · ' + hh + ':' + mm;
    return data;
  }

  private log(msg: string): void {
    try {
      DiagLog.init(this.context.filesDir, 'ui');
      DiagLog.info('WIDGET', msg);
    } catch (_e) {
    }
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    this.log('onAddForm called');
    let formId: string = '';
    if (want.parameters !== undefined) {
      const raw: Object | undefined = want.parameters[formInfo.FormParam.IDENTITY_KEY];
      if (raw !== undefined) {
        formId = raw.toString();
      }
    }
    if (formId.length > 0) {
      const ids: string[] = this.readIds();
      if (ids.indexOf(formId) < 0) {
        ids.push(formId);
        this.writeIds(ids);
      }
    }
    this.log('onAddForm id=' + formId + ' total=' + this.readIds().length);
    return formBindingData.createFormBindingData(this.buildData());
  }

  onRemoveForm(formId: string): void {
    this.log('onRemoveForm id=' + formId);
    const ids: string[] = this.readIds();
    const out: string[] = [];
    for (const i of ids) {
      if (i !== formId) {
        out.push(i);
      }
    }
    this.writeIds(out);
  }

  onUpdateForm(formId: string): void {
    this.log('onUpdateForm id=' + formId);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(this.buildData()))
      .catch((): void => {
      });
  }
}
