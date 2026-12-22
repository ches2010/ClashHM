# 鸿蒙（HarmonyOS NEXT）Clash 生态调研

调研日期：2026-12-21 ｜ 数据来源：GitHub Search API（`harmonyos clash` 44 条结果）＋ 各仓库 README / docs 实读

## 1. 项目矩阵（按 Star 排序，已剔除无关/机场推广仓库）

| 仓库 | ★ | 语言 | 形态与要点 |
|---|---:|---|---|
| xiaobaigroup/ClashBox | 5119 | ArkTS | 首个基于 Navigation 框架的鸿蒙代理软件；改版 mihomo 内核；多端（手机/平板/折叠/PC）；"核心恢复"应对后台查杀 |
| Molechain/Proxy-client-collection | 622 | — | 代理客户端导航清单（找同类项目的入口） |
| VOD-Studio/ArkClash | 163 | ArkTS | API 26+ 现代工程；`libclash.so`；**UI 进程不加载内核**，内核/TUN 全在 VPN 进程；交互参考 FlClash |
| xiaoli8571/TunBox | 156 | Go | 订阅原文落盘、ETag 刷新、按订阅分域 DNS、配置校验原子替换、Asset Store 存凭据 |
| RoperYoung/Clash-for-HaymonyOS | 137 | — | 非原生：改包名 APK 走卓易通（仅作兼容方案参考） |
| levinrinco/Clash-Mate-for-HarmonyOS | 51 | TypeScript | 兼容 5.0.5(17)+；IPv4/IPv6 双栈、桌面卡片、长时任务、实况窗；`go126ohos` 构建；README 有完整签名/构建脚本 |
| richerfu/Paws | 35 | Rust | NSH 原生 UI + meow-rs 数据面，同时可驱动 Mihomo / sing-box；三层架构契约文档 |
| ykandbl/ClashBox-Enhanced | 19 | ArkTS | ClashBox 分支；Mihomo v1.19.35-ohos + gVisor 子模块；`scripts/build-public-unsigned.sh` 一键出包；多组回归脚本 |
| xiaoli8571/SSRVPN_Harmony | 17 | Go | c-shared mihomo 直接跑在 VpnExtensionAbility |
| LanceC417/clashh | 17 | ArkTS | HarmonyOS 6.1+；配置保护/回滚救援入口、本地加密备份、订阅独立自动检查 |
| peryixing-lab/LexiClash | 16 | Go | HarmonyOS 7+/API 26；三级保活回落（docs/tun.md 写得最细）；链式代理可视化；分应用包名库 |
| shenyingjun5/FlClash-HarmonyOS | 13 | Dart | FlClash fork 的 ohos 适配（跨平台套壳路线） |
| ls965526741/ClashOhos | 8 | C++ | GOOS=openharmony 交叉编译 `libclash.a`，NAPI 桥接，UI 只走 127.0.0.1 REST |
| maxin0324/ClashHM | 7 | Rust | 纯 Rust 内核静态库 + CommonEvent IPC，无外部二进制 |
| peryixing-lab/OHClash | 5 | Go | 已过时，官方迁移到 LexiClash |
| XFX-939/harmonyos-clashbox-guide | 4 | Shell | Mate X7 实机签名/验签/一年期证书升级实录（含 Hvigor 钩子变通） |
| SnishaperTeam/lumine-for-harmonyos | 4 | C++ | 轻量 Clash 风格实现 |
| xxykgjx / xxtqb / yohzhangxin 的 Clash-for-HarmonyOS | 0–5 | TS/ArkTS | 小型改良版 |
| zhisibi/clash-dashboard-ho | 1 | Python | 鸿蒙版 Web 面板 |

## 2. 事实性结论

1. **技术主流只有一条**：ArkTS/ArkUI UI + Go(mihomo) 通过 `c-shared` 编成 `lib*.so`，C++ N-API 桥接，网络走 `VpnExtensionAbility` 的系统 TUN。非 Go 内核（Rust/C++/Dart）是少数派探索。
2. **进程隔离是共识**：UI 进程不加载内核库，内核 + TUN 在 VPN 扩展进程，配置通过沙箱文件/会话文件 + 本机 controller（REST/WebSocket）交换。
3. **鸿蒙 VPN 只能 TUN**：没有"关闭 TUN"选项，可选 `system / gvisor / mixed` 协议栈与 MTU（默认 1400，范围 1280–9000）。
4. **保活必须分级回落**：`KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO`→`specialScenarioProcessing`；PC/2in1 退到 `taskKeeping` + RunningLock；普通设备退到 `dataTransfer` 实况窗。
5. **构建门槛集中在两处**：① OHOS 版 Go 工具链（官方 Go 不支持 `openharmony/arm64` 的 c-shared）；② HAP 签名（真机拒装 unsigned，报 `9568320 no signature file`）。
6. **产物策略**：仓库不放预编译 `.so`（或放但标注 SHA-256），由脚本本地构建；`build-profile.json5` 一律 gitignore。
7. **许可证**：绝大多数 GPL-3.0（mihomo/CMFA 传染），分发 HAP 必须同时提供完整源码与 NOTICE；华为 SDK 不可再分发。

## 3. 建议的二次开发起点

- 想快速吃透"现代鸿蒙工程 + 双进程隔离"：看 **ArkClash**
- 想直接拿可跑的脚本（内核编译 + 回归测试）：看 **ClashBox-Enhanced**
- 想复刻签名/构建/发布链路：看 **Clash-Mate-for-HarmonyOS** 与 **ClashOhos**
- 想深入 TUN 协议栈与保活细节：看 **LexiClash/docs/tun.md**
- 想了解签名实机踩坑：看 **harmonyos-clashbox-guide**

## 4. 交付物

已固化为 Skill：**鸿蒙 Clash 开发**（开发/修改/调试/构建/签名/排障鸿蒙上的 Clash·mihomo 客户端时自动激活）。
