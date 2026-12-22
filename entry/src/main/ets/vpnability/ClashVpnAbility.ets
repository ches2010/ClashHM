import { VpnExtensionAbility } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'ClashHM-Vpn';

/**
 * VPN 扩展（M0 占位）。
 * M2 要做的事：读取 vpn-command.json → 创建 TUN（builder 设置地址/路由/MTU）→
 *              调 CoreBridge.startVpn(session, fd) → 申请长时任务 → 写 vpn-status.json。
 * 详见 docs/technical-plan.md 3.5.1 / 4.2 / 4.3
 */
export default class ClashVpnAbility extends VpnExtensionAbility {
  onConnect(): void {
    hilog.info(0x0000, TAG, 'onConnect: TODO(M2) create TUN and start core');
  }

  onDestroy(): void {
    hilog.info(0x0000, TAG, 'onDestroy: TODO(M2) stop core and cleanup');
  }
}
