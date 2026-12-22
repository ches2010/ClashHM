/**
 * 内核桥（M0 占位）。
 * 约定：UI 进程不直接 dlopen 内核库；桥只暴露会话命令。
 * 真实实现：entry/src/main/cpp/napi_bridge.cpp  + libs/arm64-v8a/libclash.so
 * 接口见 docs/technical-plan.md 4.1 / 5.4
 */
export interface SessionParams {
  stack: 'system' | 'gvisor' | 'mixed';
  mtu: number;
  ipv6: boolean;
  controllerPort: number;
  secret: string;
  configPath: string;
}

export interface CoreBridge {
  startVpn(sessionJson: string, fd: number): number;
  stopVpn(): number;
  reloadConfig(): number;
  validateConfig(yamlPath: string): string;
  version(): string;
}

// TODO(M1): 引入编译产物并导出
// import nativeCore from 'libclash.so';
// export const coreBridge: CoreBridge = nativeCore as CoreBridge;
export const CORE_BRIDGE_READY = false;
