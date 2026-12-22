import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SessionStore, VpnStatus } from './SessionStore';
import { DiagLog } from './DiagLog';

interface CardData {
  statusText: string;
  hintText: string;
}

/** 连接状态变化时刷新已添加的桌面卡片 */
export class WidgetService {
  static async refresh(context: common.UIAbilityContext): Promise<void> {
    try {
      const path: string = `${context.filesDir}/forms.json`;
      let ids: string[] = [];
      try {
        ids = JSON.parse(fs.readTextSync(path)) as string[];
      } catch (_e) {
        ids = [];
      }
      if (ids.length === 0) {
        return;
      }
      const status: VpnStatus | undefined = SessionStore.readStatus(context.filesDir);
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
      const data: CardData = { statusText: state, hintText: '点击打开 ClashHM' };
      for (const id of ids) {
        try {
          await formProvider.updateForm(id, formBindingData.createFormBindingData(data));
        } catch (_e) {
        }
      }
    } catch (err) {
      DiagLog.warn('WIDGET', 'refresh failed: ' + String(err));
    }
  }
}
