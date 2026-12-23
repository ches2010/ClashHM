import lazy { antifraudPicker } from '@kit.DeviceSecurityKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

export interface PickedApp {
  bundleName: string;
  label: string;
}

/**
 * 系统应用选择器（DeviceSecurityKit / antifraudPicker）。
 * HarmonyOS 不向普通应用开放已安装应用列表，系统选择器是唯一能让用户从本机应用里勾选的界面。
 * 依赖受限 ACL 权限 ohos.permission.USE_FRAUD_APP_PICKER（已在 module.json5 声明；
 * 调试签名需带该 ACL，见 docs/adr 说明）。
 */
export class AppPicker {
  static supported(): boolean {
    return canIUse('SystemCapability.Security.Antifraud');
  }

  static async select(ctx: common.UIAbilityContext, maxSelect: number): Promise<PickedApp[]> {
    const out: PickedApp[] = [];
    let limit: number = maxSelect;
    if (limit < 1) {
      limit = 1;
    }
    if (limit > 50) {
      limit = 50;
    }
    const result = await antifraudPicker.selectFraudApp(ctx, { maxSelectNumber: limit });
    const infos: antifraudPicker.SingleAntifraudAppInfo[] = result.appInfo;
    for (const info of infos) {
      const label: string = info.label !== undefined ? info.label : '';
      out.push({ bundleName: info.bundleName, label: label });
    }
    return out;
  }

  static describe(err: BusinessError): string {
    if (err.code === 1017600002) {
      return '当前设备不支持系统应用选择器';
    }
    const code: string = err.code !== undefined ? ('code=' + err.code) : '';
    const msg: string = err.message !== undefined ? err.message : '';
    return (code + ' ' + msg).trim();
  }
}
