# 鸿蒙 Clash 生态 · 仓库完整清单

采集日期：2026-12-21 ｜ 来源：GitHub Search API（`harmonyos clash` 44 条 / `openharmony clash` 6 条 / `mihomo harmonyos` 24 条 / `鸿蒙 mihomo` 4 条），去重后剔除无关仓库（政宣刷榜库、机场订阅广告、远程桌面等），保留 40 个与鸿蒙 Clash 代理客户端相关的仓库。
★ / fork / 语言 / 更新时间为采集当时数值；"最近更新" 取 `pushed_at`。

## 一、核心原生 ArkTS + mihomo 客户端（长期活跃，优先借鉴）

| 仓库 | ★ | fork | 语言 | 最近更新 | 许可 | 备注 |
|---|---:|---:|---|---|---|---|
| [xiaobaigroup/ClashBox](https://github.com/xiaobaigroup/ClashBox) | 5119 | 312 | - | 2026-08-15 | GPL-3.0 | 生态最大。首个基于 Navigation 框架；改版 mihomo 内核；手机/平板/折叠/鸿蒙PC 多端；"核心恢复"应对后台查杀；master 分支开源 |
| [VOD-Studio/ArkClash](https://github.com/VOD-Studio/ArkClash) | 163 | 15 | ArkTS | 2026-12-21 | GPL-3.0 | API 26+；`libclash.so`；**双进程隔离**（UI 进程不加载内核）；多折叠形态自适应；交互参考 FlClash；`docs/architecture.md` |
| [xiaoli8571/TunBox](https://github.com/xiaoli8571/TunBox) | 156 | 10 | Go | 2026-12-21 | - | 订阅原文落盘、ETag/UA 刷新、按订阅分域 DNS、配置校验+原子替换、Asset Store 存凭据；含 Windows 客户端与内核构建产物 |
| [levinrinco/Clash-Mate-for-HarmonyOS](https://github.com/levinrinco/Clash-Mate-for-HarmonyOS) | 51 | 5 | TypeScript | 2026-10-24 | GPL-3.0 | `com.dafeiyu.clashmate`；兼容 5.0.5(17)+；IPv4/IPv6 双栈、桌面卡片、长时任务、实况窗；`tools/build*.ps1`；`third_party/LOCK.json` 锁 mihomo `3f27ef3`；README 签名流程最全 |
| [ykandbl/ClashBox-Enhanced](https://github.com/ykandbl/ClashBox-Enhanced) | 19 | 0 | ArkTS | 2026-12-12 | - | ClashBox 自维护分支（从 1.7.4 分叉）；Mihomo `v1.19.35-ohos.r44` + gVisor 子模块；`scripts/build-public-unsigned.sh` 一键出包；`scripts/test-*.cjs` 回归脚本组 |
| [LanceC417/clashh](https://github.com/LanceC417/clashh) | 17 | 3 | ArkTS | 2026-12-19 | GPL-3.0 | HarmonyOS 6.1+；配置保护/回滚救援入口；本地加密备份；订阅独立自动检查；2×1 桌面服务卡片；`docs/build.md` |
| [peryixing-lab/LexiClash](https://github.com/peryixing-lab/LexiClash) | 16 | 4 | Go | 2026-12-18 | GPL-3.0 | （跃萤）HarmonyOS 7+/API 26；OHClash 迭代；三级保活回落（`docs/tun.md` 最细）；链式代理可视化；分应用包名库；`specialScenarioProcessing`/`taskKeeping`/`dataTransfer` |
| [ls965526741/ClashOhos](https://github.com/ls965526741/ClashOhos) | 8 | 1 | C++ | 2026-11-01 | GPL-3.0 | `com.clashohos.app`；API 6.0.2(22)；**UI 只走 127.0.0.1 REST**，core 只在 VpnExtensionAbility；`build-libclash-ohos.ps1` 展示 OHOS Go 交叉编译 `libclash.a` |
| [xiaoli8571/SSRVPN_Harmony](https://github.com/xiaoli8571/SSRVPN_Harmony) | 17 | 0 | Go | 2026-09-24 | - | c-shared mihomo 直接跑在 VpnExtensionAbility；ArkTS UI |
| [GGBondLab/harmonyClash](https://github.com/GGBondLab/harmonyClash) | 7 | 5 | JavaScript | 2026-11-05 | GPL-3.0 | "纯血鸿蒙梯子" |
| [xyxkgjx/Clash-NEXT-for-HarmonyOS-NEXT](https://github.com/xyxkgjx/Clash-NEXT-for-HarmonyOS-NEXT) | 5 | 1 | ArkTS | 2026-12-21 | GPL-3.0 | "Clash Via"；内置 mihomo；手机/折叠/平板/鸿蒙电脑 |
| [peryixing-lab/OHClash](https://github.com/peryixing-lab/OHClash) | 5 | 2 | Go | 2026-12-12 | GPL-3.0 | 已过时，官方迁移到 LexiClash；`GOOS=openharmony`、API 26、构建步骤写得细（仍可参考） |
| [tom-cat-mao/clash-OpenHarmony](https://github.com/tom-cat-mao/clash-OpenHarmony) | 5 | 0 | Go | 2026-08-16 | GPL-3.0 | 无描述，OpenHarmony 侧 |
| [xxtqb/Clash-for-HarmonyOS](https://github.com/xxtqb/Clash-for-HarmonyOS) | 4 | 0 | TypeScript | 2026-11-04 | GPL-3.0 | 基于 mihomo 的鸿蒙原生优化修改版 |
| [Starfie1d1272/Cexing](https://github.com/Starfie1d1272/Cexing) | 4 | - | Go | 2026-12-21 | GPL-3.0 | 策星 Cexing：HarmonyOS 原生；集成 Mihomo Smart + Zashboard |
| [yohzhangxin/Clash-for-HarmonyOS](https://github.com/yohzhangxin/Clash-for-HarmonyOS) | 0 | 0 | TypeScript | 2026-12-13 | GPL-3.0 | 鸿蒙版本 Clash |
| [HunterWangwei/harmony-clash](https://github.com/HunterWangwei/harmony-clash) | 0 | 0 | Go | 2026-10-16 | GPL-3.0 | ArkTS + VPN 扩展，Mihomo 内核 |
| [jiawei46789/xiaobai-clash](https://github.com/jiawei46789/xiaobai-clash) | 0 | 0 | Go | 2026-10-11 | GPL-3.0 | LIAN CONNECT fork；局域网流量汇聚、节点自动切换 |
| [jasonsun29/hmos-openvpn](https://github.com/jasonsun29/hmos-openvpn) | 0 | 0 | Go | 2026-08-14 | - | Clash Verge 风格，mihomo 内核 + ArkTS/ArkUI |
| [Licaifei/clash_lmm](https://github.com/Licaifei/clash_lmm) | 0 | 0 | TypeScript | 2026-05-10 | - | Clash tool with mihomo core in harmonyos |
| [zoup0512/harmony-ClashVerge](https://github.com/zoup0512/harmony-ClashVerge) | 0 | 0 | Batchfile | 2026-09-07 | - | HarmonyOS APP Project（Clash Verge 移植尝试） |
| [yuunik/FlClash-for-Harmony](https://github.com/yuunik/FlClash-for-Harmony) | 0 | 0 | ArkTS | 2026-12-21 | - | ArkTS/ArkUI 原生 FlClash 客户端 |
| [yuunik/Clash-for-Harmony](https://github.com/yuunik/Clash-for-Harmony) | 0 | 0 | Java | 2026-12-21 | - | 参照 Clash for Android 的鸿蒙原生实现 |
| [PureHarmonyProject/app-Clash_global](https://github.com/PureHarmonyProject/app-Clash_global) | 0 | 0 | - | 2025-03-27 | Apache-2.0 | 早期通用 VPN 应用（手机/平板/PC） |
| [2766859801/Clash-For-HarmonyOS](https://github.com/2766859801/Clash-For-HarmonyOS) | 29 | 0 | - | 2024-11-18 | GPL-3.0 | 2024 年早期项目，已停滞 |
| [ScalletaZ/Clash_For_HarmonyOS](https://github.com/ScalletaZ/Clash_For_HarmonyOS) | 3 | 0 | - | 2024-08-09 | - | 早期项目，已停滞 |

## 二、非 Go 内核路线（Rust / C++ / Dart）

| 仓库 | ★ | fork | 语言 | 最近更新 | 许可 | 备注 |
|---|---:|---:|---|---|---|---|
| [richerfu/Paws](https://github.com/richerfu/Paws) | 35 | 1 | Rust | 2026-12-08 | NOASSERTION | NSH 原生 UI + meow-rs 数据面（Rust 用户态 TUN），可同时驱动 Mihomo / sing-box；三层架构契约 `docs/nsh-three-layer-architecture.md` |
| [shenyingjun5/FlClash-HarmonyOS](https://github.com/shenyingjun5/FlClash-HarmonyOS) | 13 | 3 | Dart | 2026-08-10 | GPL-3.0 | FlClash fork + ohos 适配（基于 phenix3443 的 ohos PR） |
| [maxin0324/ClashHM](https://github.com/maxin0324/ClashHM) | 7 | 1 | Rust | 2026-06-14 | - | Rust 代理引擎静态库 + VpnExtensionAbility + CommonEvent IPC；无外部二进制 |
| [SnishaperTeam/lumine-for-harmonyos](https://github.com/SnishaperTeam/lumine-for-harmonyos) | 4 | 1 | C++ | 2026-09-17 | AGPL-3.0 | lumine 的 HarmonyOS Clash 风格实现 |
| [ansun1714/v2raym-hos](https://github.com/ansun1714/v2raym-hos) | 3 | 0 | C++ | 2026-12-03 | GPL-3.0 | v2rayM 鸿蒙版：ArkTS UI + mihomo + NAPI 桥 + 系统 VPN 扩展 |
| [divertus/ClashMetaHarmony](https://github.com/divertus/ClashMetaHarmony) | 0 | 0 | C++ | 2026-11-12 | GPL-3.0 | CMFA 的 HarmonyOS NEXT 移植：ArkTS UI + mihomo VPN/TUN 数据面 |
| [flowingrain/HMClash](https://github.com/flowingrain/HMClash) | 0 | 0 | C++ | 2026-12-16 | - | HarmonyOS Clash/Mihomo client |
| [ljq123ok/LIAN-CONNECT](https://github.com/ljq123ok/LIAN-CONNECT) | 1 | 0 | Shell | 2026-10-08 | GPL-3.0 | HarmonyOS native VPN client，mihomo + gVisor（v0.01 测试版） |

## 三、Windows/跨平台或多端仓库中的鸿蒙部分

| 仓库 | ★ | fork | 语言 | 最近更新 | 许可 | 备注 |
|---|---:|---:|---|---|---|---|
| [jacksonwu2009/verge-flow](https://github.com/jacksonwu2009/verge-flow) | 0 | 0 | HTML | 2026-12-20 | GPL-3.0 | Verge Flow：Mihomo 驱动的 Android/iOS/HarmonyOS 原生客户端，共享 Go 核 |
| [zhangzhimiao1994/omnivpn](https://github.com/zhangzhimiao1994/omnivpn) | 0 | 0 | TypeScript | 2026-12-21 | NOASSERTION | 跨平台多内核（sing-box/Mihomo/Xray/WireGuard）自建平台 |

## 四、非原生 / 兼容方案

| 仓库 | ★ | fork | 语言 | 最近更新 | 许可 | 备注 |
|---|---:|---:|---|---|---|---|
| [RoperYoung/Clash-for-HaymonyOS](https://github.com/RoperYoung/Clash-for-HaymonyOS) | 137 | 2 | - | 2026-05-25 | - | 改包名 APK 走卓易通，**不是原生**；仅作兼容方案参考 |

## 五、工具 / 文档 / 面板 / 索引

| 仓库 | ★ | fork | 语言 | 最近更新 | 许可 | 备注 |
|---|---:|---:|---|---|---|---|
| [Molechain/Proxy-client-collection](https://github.com/Molechain/Proxy-client-collection) | 622 | 22 | - | 2026-12-08 | - | 代理客户端收集清单（找同类项目的入口） |
| [XFX-939/harmonyos-clashbox-guide](https://github.com/XFX-939/harmonyos-clashbox-guide) | 4 | 0 | Shell | 2026-08-08 | MIT | Mate X7 / HarmonyOS 6 安装 ClashBox 实录：签名、验签、一年期证书升级、Hvigor 钩子变通（含安全红线清单） |
| [zhisibi/clash-dashboard-ho](https://github.com/zhisibi/clash-dashboard-ho) | 1 | 0 | Python | 2026-11-23 | - | 鸿蒙版 Clash Web 面板 |

## 六、技术共识（速记）

1. 主流只有一条路：ArkTS/ArkUI + Go(mihomo) `c-shared` 编成 `lib*.so`，C++ N-API 桥，网络走 `VpnExtensionAbility` 系统 TUN；UI 进程不加载内核库，内核/TUN 关在 VPN 进程，经 controller（REST/WebSocket）+ 沙箱文件交换。
2. 鸿蒙 VPN 只有系统 TUN，无"关 TUN"开关；协议栈 `system / gvisor / mixed`，MTU 默认 1400（1280–9000）。
3. 保活三级回落：`specialScenarioProcessing`（需 `KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO`）→ PC/2in1 用 `taskKeeping` + RunningLock → 普通设备 `dataTransfer` 实况窗。
4. 内核编译必须用 OpenHarmony 版 Go 工具链（官方 Go 编不了 `openharmony/arm64` c-shared）；`mixed/gvisor` 需要 gVisor 子模块。
5. 真机拒装 unsigned HAP（`9568320 no signature file`）；调试证书未实名约 14 天、实名后 180 天/一年；`ohos.permission.VPN` 是受限 ACL，需 AGC 申请。
6. 许可证多为 GPL-3.0：分发 HAP 需同时提供完整源码与 NOTICE；华为 SDK 不可再分发。

## 七、导航

- Skill：`鸿蒙 Clash 开发`（slug `clash`，当前助手已启用）
- 调研报告：`outputs/鸿蒙Clash生态调研.md`
- 原始清单：`outputs/鸿蒙Clash仓库清单.md`
