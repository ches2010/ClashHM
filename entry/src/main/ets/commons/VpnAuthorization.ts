import { vpnExtension } from '@kit.NetworkKit';

/**
 * 系统 VPN 授权结果监听（vpnExtension.createVpnObserver）。
 * 说明：API 26 上 observer 不能被反复丢弃，所以保留一个实例并只解绑回调。
 */
export class VpnAuthorization {
  private static observer?: vpnExtension.VpnObserver;

  static subscribe(callback: (authorized: boolean) => void): void {
    try {
      if (!VpnAuthorization.observer) {
        VpnAuthorization.observer = vpnExtension.createVpnObserver();
      }
      VpnAuthorization.observer.onAuthorizationResult(callback);
    } catch (_err) {
      // 旧版本/模拟器可能没有 createVpnObserver，忽略即可
    }
  }

  static unsubscribe(): void {
    try {
      VpnAuthorization.observer?.offAuthorizationResult();
    } catch (_err) {
      // 忽略清理异常
    }
  }
}
