# 鸿蒙 Clash 代理客户端 开发技术方案（V1.0 草案）


> 文档版本 V1.0（草案）｜ 编制日期 2026-12-21 ｜ 适用 HarmonyOS 5.0.5(17)+，主目标 HarmonyOS 7 / API 26


## 一、方案概述

本方案给出在 HarmonyOS 上构建原生 Clash / mihomo 代理客户端的完整技术设计，覆盖总体架构、进程模型、内核集成、VPN 扩展、配置与订阅、控制器对接、构建签名、测试验收与排期。设计结论提炼自对 GitHub 上 40 个鸿蒙 Clash 项目的调研（截至 2026-12-21），以 HarmonyOS 7（API 26）arm64 真机为首要目标平台。


### 1.1 建设目标

- 跑得起来：一次 VPN 授权即连通；手机 / 折叠屏 / 平板 / 2in1 自适应；首帧用缓存状态渲染，不等内核。
- 连得久：三级后台保活 + 断线自动恢复 + 会话诊断日志，掉线原因可自查。
- 改不坏：所有配置变更走「校验 → 原子替换 → 失败回滚 → 救援入口」，坏配置不会覆盖好配置。
- 发得出：内核编译与 HAP 构建可复现（锁版本、锁工具链），交付未签名 HAP + 签名脚本 + GPL-3.0 合规材料。


### 1.2 范围


**表：范围界定**

| 范围 | 内容 |
|---|---|
| 纳入 | 客户端 App（ArkTS/ArkUI）、mihomo 内核集成与 N-API 桥、VpnExtensionAbility + TUN、订阅与配置管理、策略组/节点/测速、分应用与规则分流、DNS、流量统计、桌面卡片与实况窗、本地加密备份、构建签名脚本、真机测试用例 |
| 不纳入 | 节点/机场/订阅服务运营、服务端、Android/iOS 端、应用商店上架资质代办 |


### 1.3 设计原则

1. 双进程隔离：UI 进程不加载内核 .so；内核与 TUN 只存在于 VPN 扩展进程，二者经 controller 与沙箱会话文件通信。
2. 内核少魔改：mihomo 只打三类补丁（OHOS 构建适配、网络/文件 API 适配、稳定性修复），每个补丁独立文件并注明原因；版本锁进 LOCK.json。
3. 配置不可破坏：任何写入前先由内核校验，通过后原子替换；失败回滚并保留现场。
4. 失败必须可见：测速失败就显示失败，状态不确定就重新探测，不用假数据填充。
5. 合规先行：GPL-3.0 义务、非官方声明、不内置任何节点与订阅。


### 1.4 调研依据与借鉴点


**表：参考项目与本方案借鉴点**

| 参考项目 | ★ | 本方案借鉴点 |
|---|---|---|
| ClashBox | 5119 | Navigation 框架、多端布局、核心恢复（后台查杀后自动恢复） |
| ArkClash | 163 | 双进程隔离、API 26+ 工程结构、折叠形态自适应 |
| TunBox | 156 | 订阅原文落盘、ETag 刷新、DNS 分域、配置校验 + 原子替换 |
| Clash-Mate-for-HarmonyOS | 51 | 构建/签名脚本、third_party/LOCK.json 锁内核、实况窗与桌面卡片 |
| LexiClash | 16 | 三级保活回落、TUN 诊断、分应用包名库 |
| ClashOhos | 8 | OHOS Go 交叉编译脚本、UI 纯 REST 的薄客户端形态 |
| ClashBox-Enhanced | 19 | 一键构建脚本 + 回归门禁脚本（scripts/test-*.cjs） |


## 二、需求分析


### 2.1 功能需求


**表：功能需求清单**

| 编号 | 功能 | 说明 | 优先级 |
|---|---|---|---|
| F01 | 连接管理 | 启动/停止系统 VPN、状态机、启动即连、断线自动恢复 | P0 |
| F02 | 订阅导入 | URL / 本地 YAML / 分享链接 / 二维码 / clash:// DeepLink | P0 |
| F03 | 节点与策略组 | 分组展示、节点切换、搜索、收藏、离线预选 | P0 |
| F04 | 延迟测速 | 单节点 / 整组、并发 8–16、可取消、失败如实展示 | P0 |
| F05 | 代理模式 | rule / global / direct 热切换并回读确认 | P0 |
| F06 | 仪表盘 | 上下行速率、累计流量、时长、出口 IP（可脱敏） | P0 |
| F07 | 分应用代理 | 白名单 / 黑名单（包名），系统应用选择器 + 手工录入 | P1 |
| F08 | 规则管理 | 规则查看、规则集更新、域名/IP 匹配测试 | P1 |
| F09 | DNS 设置 | 模式、DoH、按订阅分域、/dns/query 诊断 | P1 |
| F10 | 连接与日志 | 活动连接、请求、关闭连接、内核日志流 | P1 |
| F11 | 订阅自动更新 | 12h/24h/72h 静默更新 + ETag 条件请求 | P1 |
| F12 | 桌面卡片/实况窗 | 2×2 快捷开关、2×4 控制台、流量实况 | P1 |
| F13 | 备份恢复 | 本地 AES-256-GCM 加密导出 + WebDAV 同步 | P2 |
| F14 | 链式代理 | 出口编排、预览、应用与失败回滚 | P2 |
| F15 | 外观与多端 | 深浅色 / 纯黑 / 主题色 / 多端自适应布局 | P2 |


### 2.2 非功能需求（建议指标，需真机基线校准）


**表：非功能需求**

| 项目 | 目标值 | 验证方式 |
|---|---|---|
| 首帧渲染 | ≤ 1.5 s（使用缓存状态先行渲染） | 冷启动 10 次取 P90 |
| 连接建立 | ≤ 2 s（自 VPN 授权完成起算） | 真机计时打点 |
| 内核常驻内存 | ≤ 120 MB PSS（待校准） | hdc shell hidumper 采样 |
| 后台稳定性 | Wi-Fi 稳定条件下 24 h 断连 ≤ 1 次 | 长稳脚本 + 诊断日志 |
| 配置切换 | 成功率 100%，回滚 ≤ 1 s | 注入坏配置的回归用例 |
| 崩溃率 | < 0.2% | 日志聚合统计 |
| 日志脱敏 | 100%（订阅地址、密码、UUID 不出现在任何日志） | 导出报告抽检 |


### 2.3 约束与假设

- 受限权限：ohos.permission.VPN 属 ACL 受限权限，需在 AppGallery Connect 为对应应用申请，否则真机连接失败且无法上架。
- 工具链：内核必须用 OpenHarmony 版 Go（GOOS=openharmony，1.24.5+）；官方 Go 不支持 ohos/arm64 的 c-shared。
- 分发：真机拒装未签名 HAP（报 9568320 no signature file）；调试证书未实名约 14 天、实名后 180 天/一年。
- 只做客户端：不提供节点、订阅与任何代理服务。
- 假设主目标 HarmonyOS 7 / API 26、arm64；兼容下限 5.0.5(17)，低版本回退旧版 UI 特性。
- 合规提示：在中国大陆公开发布或分发代理类应用，需自行评估当地法规与应用商店资质要求，建议先内测/侧载小范围验证。


## 三、总体设计


### 3.1 技术路线选型


**表：三条技术路线对比**

| 路线 | 做法 | 代表项目 | 结论 |
|---|---|---|---|
| A | mihomo 编成 .so + C++ N-API 桥，UI 进程也可直接调用内核 | ClashBox、TunBox、LexiClash | 作为底层手段保留 |
| B | 内核与 TUN 全部只在 VPN 扩展进程，UI 进程只连 127.0.0.1 controller | ArkClash、ClashOhos | **主选** |
| C | 非 Go 内核（Rust meow-rs / 自研 Rust / Flutter fork / C++） | Paws、ClashHM、FlClash-HarmonyOS | 不采用，生态与协议覆盖弱 |

结论：采用「B 为主、A 为辅」。内核与 TUN 全部放在 VPN 扩展进程；UI 进程只保留极薄的 N-API 会话命令行通道（启停与参数下发），其余状态一律经 127.0.0.1 controller（REST + WebSocket）获取。理由：UI 进程不加载 .so，内存更省、崩溃面更小；内核异常只影响 VPN 进程，可被系统单独回收后重建。


### 3.2 总体架构

![总体架构](tmp/fig_arch.png)

系统分四层：ArkUI 应用进程 → 进程间契约 → VPN 扩展进程（含 Go 内核）→ 系统 TUN 虚拟网卡。工程上必须保证 entry 模块不 import 内核动态库，所有内核入口只出现在 vpnability 与 cpp 桥中。


### 3.3 进程与线程模型


**表：进程/线程职责与约束**

| 进程 / 线程 | 关键对象 | 约束 |
|---|---|---|
| UI 进程（entry） | UIAbility、ConnectionService 状态机、ConfigService、ProfileStore、SpeedTestService、BackupService | 不加载内核库；只发会话命令 + 调 controller |
| VPN 扩展进程 | VpnExtensionAbility：创建 TUN fd、会话参数校验、长时任务、实况窗、写状态文件 | 生命周期由系统驱动；回收后由 UI 进程按策略重建 |
| 内核（Go 线程） | mihomo 主循环、DNS、规则、各入站、gVisor 协议栈 | 只暴露 StartVpn / StopVpn / ReloadConfig / ValidateConfig / CoreVersion |
| UI 侧定时器 | 订阅自动更新、流量月度归零、状态轮询 | 低频、可延后；不做秒级高频唤醒 |


### 3.4 模块划分


**表：模块划分**

| 模块 | 位置 | 职责 / 对外接口 |
|---|---|---|
| 页面与组件 | ets/pages、ets/components | 仪表盘 / 代理 / 配置 / 工具；只订阅状态与命令，不直接碰内核 |
| 连接状态机 | ets/commons/ConnectionService.ts | connect / disconnect / reconnect；单一状态源（IDLE→CONNECTING→CONNECTED→FAILED） |
| 配置服务 | ets/commons/ConfigService.ts | 生成 runtime.yaml；validate → stage → atomic swap → rollback |
| 订阅存储 | ets/commons/ProfileStore.ts | 原文落盘、元数据、刷新（ETag/UA）、分享链接转换 |
| 测速服务 | ets/commons/SpeedTestService.ts | 并发队列、取消、超时、结果缓存 |
| 内核桥 | ets/commons/CoreBridge.ts + cpp/napi_bridge.cpp | 会话命令编解码；参数二次校验 |
| VPN 扩展 | ets/vpnability/ | TUN 创建、长时任务、实况窗、状态回报、诊断 |
| 诊断与备份 | ets/commons/DiagService.ts、BackupService.ts | 脱敏诊断导出；AES-256-GCM 备份、WebDAV |


### 3.5 关键流程


#### 3.5.1 首次连接

1. 用户点「连接」→ ConnectionService 状态机置 CONNECTING。
2. 若未授予 VPN 权限 → 拉起系统 VPN 授权弹窗；用户确认后继续。
3. ConfigService 确认当前生效 runtime.yaml 已通过校验（首次则生成）。
4. 生成会话参数：协议栈 / MTU / controller secret（CSPRNG）写入 vpn-command.json。
5. 按三级回落申请长时任务；失败则直接结束并回报 UI。
6. 扩展进程 onConnect → 创建 TUN fd → 调 CoreBridge.startVpn(sessionJson, fd)。
7. 内核启动 mihomo、REST 监听 127.0.0.1:9090 → 写 vpn-status.json → UI 置 CONNECTED，订阅 /traffic 与 /connections。
8. 3 s 内未就绪视为失败：释放隧道、停止任务、写诊断日志。


### 3.5.2 配置更新

1. 拉取/编辑得到新 YAML（订阅原文 + 用户覆写 + 运行时合成）。
2. 调 core.ValidateConfig 让 mihomo 自身解析校验；不通过直接返回差异。
3. 通过 → 写入 runtime.yaml.staging → 原子 rename 为 runtime.yaml（保留上一份为 .bak）。
4. 如需热加载：调 controller PUT /configs 或 core.ReloadConfig；失败则回滚 .bak 并重试一次。
5. 连续失败 → 进入救援模式：保留救援入口与现场日志，禁止自动再次覆盖。


### 3.5.3 断线恢复

系统回收 VPN 进程或长时任务被撤销时，UI 进程由诊断日志与状态文件感知：先探测系统 VPN 网卡是否存在（不只看 running 文件与端口），不存在才执行一次受控重连（指数退避 1 s / 4 s / 16 s，连续 3 次失败后停止并提示用户手动重连）。


## 四、详细设计


### 4.1 内核集成与 N-API 桥

内核选 mihomo（GPL-3.0），以 git submodule 引入并锁定 commit；版本、标签、补丁集写入 third_party/LOCK.json。交叉编译使用 OpenHarmony 版 Go 与 OHOS LLVM 工具链：

```
export PATH=/path/to/ohos-go/bin:$PATH
CGO_ENABLED=1 GOOS=openharmony GOARCH=arm64 \
  CC=/path/to/ohos-sdk/native/llvm/bin/aarch64-linux-ohos-clang \
  go build -buildmode=c-shared -trimpath \
  -tags "with_gvisor,with_quic,with_dhcp,with_wireguard,with_utls,with_ech" \
  -o entry/libs/arm64-v8a/libclash.so ./bridge
```

产物入 entry/libs/arm64-v8a/，头文件进 entry/src/main/cpp/prebuilt/arm64-v8a/；脚本写入 scripts/build-core.sh（或 .ps1），构建前检查 LOCK.json 一致性。N-API 导出接口如下：


**表：内核桥导出接口**

| 函数 | 入参 | 说明 |
|---|---|---|
| StartVpn | sessionJson:string, tunFd:number → number | 启动内核并绑定 TUN fd；返回 0 成功，非 0 为错误码 |
| StopVpn | () → number | 停止内核，释放 fd 与监听端口 |
| ReloadConfig | () → number | 重载当前生效配置（失败保留旧配置） |
| ValidateConfig | yamlPath:string → string | 用内核解析校验，返回 JSON：{ok, message} |
| CoreVersion | () → string | 返回 mihomo 版本与构建标签 |

> 桥接层必须二次校验会话参数（协议栈枚举、MTU 整数与区间），不能只信 ArkTS 侧。


### 4.2 VPN 隧道与 TUN


**表：VPN 关键参数**

| 参数 | 取值 | 说明 |
|---|---|---|
| 协议栈 stack | system / gvisor / mixed（默认 system） | mixed / gvisor 依赖 gVisor 子模块与 with_gvisor 标签 |
| MTU | 1280–9000（默认 1400） | 系统网卡与内核取同一值；越界在停旧连接前拒绝 |
| IPv6 | 开 / 关 | 关闭时内核拒绝进入隧道的 IPv6 流量 |
| 会话文件 | vpn-command.json / vpn-status.json | 配置下发与状态回报；缺字段的旧会话回落 system/1400 |
| 模式切换 | 应用并重连 | 连接中途改参数只重连隧道，保留节点选择与分应用名单 |

实现要点：鸿蒙的 VPN 只有系统 TUN，不提供「关闭 TUN / 纯本地 HTTP 代理」模式，UI 只暴露协议栈与 MTU；修改参数在连接中会提示重连。网络切换（Wi-Fi/蜂窝切换、休眠恢复）时重置 DoH 与 DNS 连接池并重建路由，失败回退旧配置重试一次。


### 4.3 后台保活与系统集成


**表：三级保活回落策略**

| 级别 | 权限 | 长时任务类型 | 适用设备 | 要点 |
|---|---|---|---|---|
| 1 | KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO | specialScenarioProcessing | 手机 / 平板 | 需用户授权；优先申请 |
| 2 | KEEP_BACKGROUND_RUNNING | taskKeeping + RunningLock | PC / 2in1 | 无特殊权限时回落 |
| 3 | KEEP_BACKGROUND_RUNNING | dataTransfer（实况窗） | 手机 / 平板 | 通知需 downloadTemplate，progressValue 在 1..99 内推进 |

- 连接成功前必须确认长时任务申请成功 + 首次进度更新成功，任一失败则释放隧道并报因。
- 系统撤销任务 / 进程退出记诊断日志（runtime-ui.log、runtime-vpn.log，各 ≤ 64 KiB 轮转）。
- 多任务「一键清理」通常不断连；单独上滑杀掉卡片会断——明确写进用户说明。
- 桌面卡片（2×2 / 2×4）与快捷方式读持久化状态，点击后自愈；实况窗展示实时上行/下行。
- 状态判定以系统 VPN 网卡是否存在为准，避免只信 running 文件或端口是否可达。


### 4.4 配置与订阅管理


**表：沙箱文件布局**

| 路径 | 用途 |
|---|---|
| files/profiles/{id}.yaml | 订阅原文（不修改），作为回滚依据 |
| files/profiles/{id}.meta.json | 名称、来源 URL、更新时间、ETag、用量/到期 |
| files/config/overrides.json | 用户覆写（模式、DNS、分应用、规则追加） |
| files/config/runtime.yaml | 合成后的生效配置（交给内核的那一份） |
| files/config/runtime.yaml.bak | 上一份可用配置，用于回滚 |
| files/config/rescue/ | 救援副本 + 现场日志（禁止自动覆盖事件时写入） |
| files/geo/ | geoip.metadb、geosite.dat、ASN.mmdb（随包内置） |

写入流程固定为：生成草稿 → 内核校验 → 写 staging → 原子替换 → 失败回滚 .bak。订阅刷新带 ETag / If-None-Match 与固定 User-Agent，默认拒绝明文 HTTP（可显式解锁）；直连失败时回落经本地代理拉取（双通道）。订阅原文、用户覆写、运行时合成三者分离，保证可解释、可回滚。


### 4.5 控制器对接与已知坑


**表：mihomo controller 接口使用清单**

| 用途 | 接口 | 方法 | 说明 |
|---|---|---|---|
| 节点与策略组 | /proxies | GET | 分组、当前选择、延迟 |
| 测速 | /proxies/{name}/delay | GET | 超时 3–5 s，并发 8–16 |
| 代理模式 | /configs | PATCH | mode: rule / global / direct |
| 流量流 | /traffic | WS | 页面隐藏即取消订阅 |
| 连接流 | /connections | GET / WS / DELETE | 关闭指定连接 |
| 日志流 | /logs?level=info | WS | 按级别过滤 |
| DNS 诊断 | /dns/query | GET | 真实查询，不做假数据 |
| 规则与提供者 | /rules、/providers/proxies/{name} | GET / PUT | 规则集更新与校验 |

- 分组名含 `/` 会被 REST 路径拆开，拼接时必须 encodeURIComponent(name)。
- controller 只监听 127.0.0.1，secret 用 CSPRNG 生成并随会话文件下发；不暴露到 0.0.0.0。
- WebSocket 断线按 1 s / 2 s / 4 s 退避重连，页面 onHidden 时全部取消订阅。
- 测速跳过占位信息节点；取消后立即中断队列；失败一律显示失败，不编造延迟。


### 4.6 分应用代理

白名单 / 黑名单三态：全部代理、排除所选、仅限所选。包名来源为系统应用选择器 + 手工录入（支持 名称|包名 逐行批量导入）；下发通道依所用 mihomo 分支能力，走 tun 的包名包含/排除字段或由 VPN 扩展侧设置允许应用集合，两条路径需在真机上验证能力边界。切换名单后提示「应用并重连」，节点选择与代理链保留。


### 4.7 隐私与防泄漏

- IPv4 / IPv6 双栈，IPv6 可在设置中关闭。
- 代理 DNS，避免使用系统 DNS 造成泄漏；UDP 失败做阻断策略。
- 导出诊断报告前脱敏：订阅地址、域名、密码、UUID 一律打码。
- 默认拒绝明文 HTTP 订阅；开启需用户显式操作。
- 凭据（节点密码、订阅 Authorization）写 Asset Store，不落明文文件。


### 4.8 流量统计与测速

数据源为 /traffic 每秒采样，写环形缓冲 60 点；界面按 1 Hz 节流刷新。统计分三层：本次会话上下行、单配置本机累计与月度用量（跨月归零）、订阅响应头 subscription-userinfo 解析出的套餐余额与到期。测速走 controller 的 delay 接口或本地内核 TCP 通道，结果区分「测速中 / 超时 / 成功」并保留最近一次成功值。


### 4.9 界面与多端适配


**表：多端布局策略**

| 形态 | 断点 | 导航 | 布局 |
|---|---|---|---|
| 手机 | < 600 vp | 底部标签栏 | 单列卡片流 |
| 折叠展开 / 平板 | 600–840 vp | 侧边栏 | 双列，主从分栏 |
| 2in1 / 宽屏 | > 840 vp | 常驻左侧栏 | 三列 Bento，工具页主从视图 |

性能要点：列表用 LazyForEach 虚拟化；测速与网速走独立数据通道；图表用节流采样；页面隐藏取消 WebSocket 订阅；尊重系统「减少动画」，低版本 API 回退传统底栏样式。


### 4.10 安全设计

- controller secret 与备份口令由 CSPRNG 生成；备份采用 PBKDF2-SHA256（≥ 100k 次迭代）+ AES-256-GCM。
- clash:// DeepLink 只接受有限长度的合法参数，先校验后导入。
- Release 开启 ArkGuard 混淆并校验 keep 白名单。
- 禁止把 build-profile.json5、证书、已签名 HAP、设备 UDID 纳入版本库。


### 4.11 诊断与可观测性

UI 侧与 VPN 侧各写一份轮转日志（≤ 64 KiB），记录连接发起、任务申请/撤销、进程退出原因、重连失败次数；日志不记节点域名与订阅地址，仅记可读事件与错误码。


## 五、接口与数据契约


### 5.1 会话命令 vpn-command.json

```
{
  "version": 1,
  "action": "start",
  "stack": "system",
  "mtu": 1400,
  "ipv6": true,
  "controllerPort": 9090,
  "secret": "<32-byte hex, CSPRNG>",
  "configPath": "files/config/runtime.yaml"
}
```


### 5.2 状态回报 vpn-status.json

```
{
  "state": "connected",
  "since": 1797870520430,
  "stack": "system",
  "mtu": 1400,
  "rxBytes": 0,
  "txBytes": 0,
  "error": null
}
```


### 5.3 订阅元数据 profile.meta.json

```
{
  "id": "p_01",
  "name": "example",
  "source": "https://...",
  "etag": "W/\"abc\"",
  "updatedAt": 1797870520430,
  "expireAt": null,
  "usedBytes": 0,
  "totalBytes": 0
}
```


### 5.4 CoreBridge 接口（ArkTS 侧）

```
export interface CoreBridge {
  startVpn(sessionJson: string, fd: number): number;
  stopVpn(): number;
  reloadConfig(): number;
  validateConfig(yamlPath: string): string;
  version(): string;
}
```


### 5.5 错误码


**表：错误码约定**

| 错误码 | 含义 | 处置 |
|---|---|---|
| E_VPN_PERMISSION | 未获 VPN 权限或 ACL 未申请 | 引导授权；检查 AGC 配置 |
| E_TUN_CREATE | TUN 创建失败 | 释放任务、记录日志、回报原因 |
| E_CONFIG_INVALID | 配置校验失败 | 显示差异，保留旧配置 |
| E_CORE_START | 内核启动失败 | 回滚上次可用配置并重试一次 |
| E_TASK_START | 长时任务申请失败 | 释放隧道，降级提示 |
| E_CTRL_UNREACHABLE | controller 不可达 | 退避重连；仍失败则重新探测网卡 |


## 六、工程与构建


### 6.1 仓库结构

```
repo/
├─ AppScope/app.json5
├─ build-profile.json5.example        # 真配置 gitignore
├─ entry/
│  ├─ src/main/module.json5           # extensionAbilities: type vpn; 长时任务
│  ├─ src/main/ets/{pages,commons,vpnability}/
│  ├─ src/main/cpp/                   # N-API 桥 + prebuilt 头文件
│  └─ libs/arm64-v8a/libclash.so
├─ native/                            # Go 桥接、mihomo 子模块、补丁
├─ scripts/                           # build-core.sh、sign.sh、回归脚本
├─ third_party/LOCK.json              # 内核版本锁定
└─ docs/                              # tun.md、app-routing.md、privacy.md
```


### 6.2 工具链版本


**表：工具链要求**

| 组件 | 版本 | 备注 |
|---|---|---|
| DevEco Studio | 26.0.0 及以上 | 含 ArkTS / C++ 工具链；hvigor 需 JDK（DevEco 的 jbr/bin） |
| HarmonyOS SDK | API 26.0.0（兼容下限 17） | 不通过降低 compatibleSdkVersion 绕过检查 |
| OpenHarmony Go | 1.24.5+/go126ohos | 官方 Go 无法编译 ohos/arm64 的 c-shared |
| OHOS NDK/LLVM | 随 SDK | aarch64-linux-ohos-clang |
| hdc | 随 SDK | 真机安装与日志 |


### 6.3 内核构建流程

1. git submodule update --init --recursive（mihomo + gVisor + native/bridge）。
2. 核对 third_party/LOCK.json 的 commit / tag / 补丁集。
3. 运行 scripts/build-core.sh（Windows 用 .ps1），设置 OHOS Go 与 LLVM 路径。
4. 产物拷入 entry/libs/arm64-v8a/libclash.so 与 cpp/prebuilt/arm64-v8a/libclash.h。
5. 记录产物 SHA-256 到 docs/prebuilt.sha256。


### 6.4 构建与签名

```
# 构建（hvigor 需要 java）
node "<DevEco>/tools/hvigor/bin/hvigorw.js" --mode module \
  -p product=default -p module=entry@default -p buildMode=debug \
  clean assembleHap --no-daemon
# 产物: entry/build/default/outputs/default/entry-default-signed.hap

# 仅签名（已有 p12 / cer / 已签名 p7b）
java -jar hap-sign-tool.jar sign-app -mode localSign -keyAlias "<alias>" \
  -signAlg SHA256withECDSA -appCertFile "<app.cer>" -profileFile "<signed.p7b>" \
  -inFile "app-unsigned.hap" -keystoreFile "<app.p12>" -outFile "app-signed.hap" \
  -keyPwd "***" -keystorePwd "***" -signCode 1

hdc install -r app-signed.hap
```

> 调试证书未实名约 14 天、实名后 180 天/一年；同一 p12 重签可用 hdc install -r 保留数据。华为签名服务器屏蔽非中国大陆 IP。


### 6.5 CI 流水线


**表：CI 阶段与门禁**

| 阶段 | 命令 / 动作 | 门禁 |
|---|---|---|
| 内核构建 | scripts/build-core.sh | LOCK.json 一致、产物 SHA 记录 |
| 静态检查 | ArkTS / C++ 静态检查、gitignore 敏感文件扫描 | 无证书/无签名配置入库 |
| 单测 | 配置生成、参数校验、订阅解析等主机侧用例 | 全部通过 |
| 回归脚本 | scripts/verify-*.mjs、scripts/test-*.cjs | 不变量断言通过 |
| 打包 | hvigorw assembleHap（unsigned） | 产出 HAP + 校验和 |
| 真机冒烟 | hdc install + 连接用例 | 授权→连通→断开→重连通过 |


### 6.6 分支与版本

- main 保持可构建；功能走短分支；发布打 tag（vX.Y.Z）。
- 版本号与内核版本双记录：App 版本 + mihomo commit。
- 有分叉自上游时，记录上游版本与本地修复序号（如 2.11.36.1）。


## 七、测试与验收


### 7.1 测试层次


**表：测试层次与覆盖**

| 层次 | 工具/方式 | 覆盖内容 |
|---|---|---|
| 主机单测 | Node / Go test | 配置生成、会话解析、参数校验、订阅解析、测速聚合 |
| 集成测试 | 模拟系统 VPN 的单元驱动 | 协议栈/MTU 生效、链式代理切换回滚 |
| 真机用例 | hdc + 手工/脚本 | 授权、连通、后台、切网、分应用、IPv6 |
| 回归门禁 | 仓内脚本（verify / test） | 架构不变量、配置原子性 |


### 7.2 真机验证矩阵


**表：真机验证用例**

| 编号 | 场景 | 步骤要点 | 通过标准 |
|---|---|---|---|
| T01 | 首次授权 | 首次连接→允许弹窗 | 一次授权后连通，无需重启 App |
| T02 | 重复启停 | 连续 10 次连接/断开 | 无残留会话、无泄漏 fd，每次都成功 |
| T03 | 三协议栈 | system/gvisor/mixed 逐个 | TCP/UDP/DNS 均通，网卡 MTU 一致 |
| T04 | IPv4/IPv6 | 开关 IPv6 分别连接 | IPv6 关时无泄漏，开时可达 |
| T05 | 分应用 | 白名单与黑名单切换 | 名单生效，重连后保留节点选择 |
| T06 | 链式代理 | 选择链式出口并切换 | 切换成功或回滚可重试 |
| T07 | 网络切换 | Wi-Fi↔蜂窝 | 3 s 内恢复，DNS 池重建 |
| T08 | 锁屏与休眠 | 锁屏 30 min / 休眠 | 保持连接或自动恢复，日志可查原因 |
| T09 | 后台回收 | 系统回收 VPN 进程 | 一次受控重连成功或明确提示 |
| T10 | 配置回滚 | 注入非法 YAML | 拒绝应用，旧配置保持可用 |
| T11 | 测速 | 整组测速中途取消 | 结果真实，取消后队列清空 |
| T12 | 卡片与实况窗 | 桌面卡片连接/断开 | 状态同步，卡片自愈 |


### 7.3 自动化门禁

- scripts/verify-ui-bindings：资源引用与绑定检查。
- scripts/verify-config：配置生成器与校验器的黄金样例。
- scripts/test-atomic：原子替换与回滚注入测试。
- scripts/verify-invariants：架构不变量（UI 进程不加载 .so、controller 仅监听回环）。


### 7.4 验收指标


**表：验收标准**

| 指标 | 标准 | 取样 |
|---|---|---|
| 连接成功率 | ≥ 99%（Wi-Fi 稳定） | 连续 50 次连接 |
| 后台 24h 存活 | 断连 ≤ 1 次 | 长稳脚本 |
| 回滚正确率 | 100% | 20 次坏配置注入 |
| 崩溃率 | < 0.2% | 真机日志统计 |
| 授权与权限 | 受限权限说明齐备 | 人工核对 |


## 八、里程碑与排期


**表：里程碑（建议 10 周）**

| 阶段 | 周期 | 主要交付 | 出口标准 |
|---|---|---|---|
| M0 环境与骨架 | 1 周 | 工程骨架、SDK/Go 工具链、CI 空跑 | 能出 unsigned HAP |
| M1 内核打通 | 2 周 | libclash.so 编译、N-API 桥、ValidateConfig | 主机单测通过 |
| M2 VPN 闭环 | 2 周 | VpnExtensionAbility、TUN、会话文件、状态机 | T01/T02/T03 通过 |
| M3 订阅与节点 | 2 周 | ProfileStore、配置原子替换、测速、代理模式 | T10/T11 通过 |
| M4 保活与界面 | 2 周 | 三级保活、卡片、实况窗、多端布局、诊断 | T07/T08/T09/T12 通过 |
| M5 发布与合规 | 1 周 | 签名脚本、发布说明、NOTICE/LICENSE、内测 | 验收指标达标 |


## 九、风险与对策


**表：主要风险**

| 编号 | 风险 | 影响 | 对策 |
|---|---|---|---|
| R1 | VPN 受限权限未获批 | 无法连接/上架 | 提前在 AGC 申请 ACL；先用调试签名内测 |
| R2 | OHOS Go 工具链版本变化 | 内核构建失败 | 锁版本并记录 go version；CI 缓存工具链 |
| R3 | 后台被系统回收 | 断流 | 三级保活 + 网卡探测 + 受控重连 |
| R4 | 配置写坏 | 无法启动 | 校验 + 原子替换 + 回滚 + 救援入口 |
| R5 | 分组名含 / 等特殊字符 | REST 调用失败 | encodeURIComponent 统一编码 |
| R6 | 签名过期 | 真机无法更新 | 到期提醒；同 p12 重签 -r 覆盖 |
| R7 | GPL 合规遗漏 | 法律风险 | 发布包附源码地址、NOTICE 与许可证 |
| R8 | 系统 API 变更（API 26） | 低版本不兼容 | 分代适配与回退样式 |


## 十、合规与开源

- mihomo 与 CMFA 均为 GPL-3.0：分发 HAP 必须同时提供对应完整源码（含补丁），保留 LICENSE 与 NOTICE。
- 华为 HarmonyOS SDK 不可随仓库再分发，使用者自行安装 DevEco Studio。
- 应用内明确声明：非官方、与 MetaCubeX / Clash Meta / 华为无关，不提供任何节点或订阅。
- 不内置节点，不提供订阅代理服务；仅作为本地代理客户端工具。
- 合规提示：在中国大陆公开发布或分发代理类应用，需自行评估当地法规与商店资质要求。


## 十一、附录


### 附录 A 参考仓库（★ 为 2026-12-21 数值）


**表：参考仓库**

| 仓库 | ★ | 可借鉴内容 |
|---|---|---|
| xiaobaigroup/ClashBox | 5119 | Navigation 框架、多端、核心恢复 |
| VOD-Studio/ArkClash | 163 | 双进程隔离、API 26+ 架构 |
| xiaoli8571/TunBox | 156 | 订阅与配置管理、DNS 分域 |
| levinrinco/Clash-Mate-for-HarmonyOS | 51 | 构建/签名脚本、锁定内核版本 |
| richerfu/Paws | 35 | Rust 内核与三层契约（备选参考） |
| ykandbl/ClashBox-Enhanced | 19 | 一键构建与回归脚本 |
| peryixing-lab/LexiClash | 16 | 三级保活、TUN 诊断 |
| ls965526741/ClashOhos | 8 | OHOS Go 交叉编译、薄客户端 |


### 附录 B 上线前自检清单

1. 目标 API 级别与目标机型确认，兼容下限明确。
2. 内核 .so 为本地可复现构建，LOCK.json 记录版本与补丁。
3. UI 进程不加载 .so；会话参数经沙箱文件下发。
4. ohos.permission.VPN 的 ACL 已申请。
5. 三级保活回落完整，任务失败有清理。
6. 证书、build-profile.json5、已签名 HAP 未入库。
7. 配置变更具备校验、原子替换、回滚与救援入口。
8. 原生层对分组名、MTU、协议栈做二次校验。
9. 测速失败显示失败，不伪造数据。
10. NOTICE、LICENSE、免责声明齐备，发布包含完整源码。



## 附录 C 可复用资产与提效工具清单

配套文档：《鸿蒙 Clash 代理客户端 开发技术方案 V1.0》· Skill「鸿蒙 Clash 开发」· 知识库《鸿蒙 Clash 仓库完整清单》
整理日期：2026-12-21 ｜ ★ / 许可 / 更新时间为当日实测值（GitHub API）

---

### C.1 外部项目（现成可复用，不用自己写）

| 项目 | ★ | 语言 | 许可 | 最近更新 | 拿来干什么 |
|---|---:|---|---|---|---|
| [ClashMetaForAndroid](https://github.com/MetaCubeX/ClashMetaForAndroid) | 51930 | Kotlin | GPL-3.0 | 2026-12-21 | Android 参考实现。Go 桥接层、配置合成、TUN 参数、订阅解析逻辑可逐块对照移植（不合并代码） |
| [FlClash](https://github.com/chen08209/FlClash) | 72035 | Dart | GPL-3.0 | 2026-12-20 | 其 Go 内核封装（`libflclash_core` / `flclash_core.h`）已被 LexiClash、ClashBox-Enhanced 直接复用 —— 抄这个封装能省下整层 N-API 桥设计 |
| [sing-box](https://github.com/SagerNet/sing-box) | 41154 | Go | NOASSERTION | 2026-12-21 | 备选数据面引擎（协议覆盖广），Paws 已同时支持 mihomo / sing-box 的双后端形态可参考 |
| [gvisor](https://github.com/google/gvisor) | 20367 | Go | Apache-2.0 | 2026-12-21 | `mixed` / `gvisor` 协议栈依赖，随内核子模块引入（`with_gvisor` 标签） |
| [meow-rs](https://github.com/meow-rs/meow-rs) | 823 | Rust | MIT | 2026-12-21 | 想走 Rust 引擎路线时的现成实现（Paws 在用），协议覆盖：SS/Trojan/VLESS/VMess/Snell/Hysteria2/AnyTLS…  |
| [metacubexd](https://github.com/MetaCubeX/metacubexd) | 4925 | TypeScript | MIT | 2026-12-21 | mihomo 官方 Web 面板。做成「工具 → 面板」内嵌页指向 127.0.0.1:9090，省掉连接列表 / 日志 / 规则 / 请求视图的自研 |
| [yacd](https://github.com/haishanh/yacd) | 4828 | TypeScript | MIT | 2024-02-08 | 另一个轻量 Clash 面板，作为 metacubexd 的备选（已停更多时） |
| [subconverter](https://github.com/tindy2013/subconverter) | 17134 | C++ | GPL-3.0 | 2026-07-09 | 订阅格式互转（多格式 → Clash YAML），当分享链接/订阅格式兼容性不够时兜底；注意 GPL-3.0 |
| [v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat) | 21267 | — | 见仓库 | — | `geoip.dat` / `geosite.dat` 规则数据源，可直接作为内置规则数据 |
| [geoip](https://github.com/Loyalsoldier/geoip) | 6830 | Go | 见仓库 | — | `geoip.metadb` / mmdb 生成工具，用于自制/裁剪内置 Geo 数据 |
| [hpack](https://github.com/iHongRen/hpack) | 102 | Python | Apache-2.0 | 2026-04-30 | 鸿蒙内部测试分发一键签名打包（`.p12` + `.cer` + `.p7b`），适合 CI 签名，少写 hap-sign-tool 参数 |
| [auto-installer](https://github.com/likuai2010/auto-installer) | 3273 | — | — | 2026-03-28 | 多平台 HAP 安装/调试工具，官方 HAP 侧载安装器 |
| [hap-installer](https://github.com/amw1933/hap-installer) | 12 | C# | — | 2026-08-13 | Windows GUI：「签名并安装」，给非开发同学装包用 |

> **注 1**：`MetaCubeX/mihomo` 在 2026-12-21 的 GitHub 查询中已指向一个同名崩铁数据模型库（Python、MIT，README 为 `pip install mihomo` 说明），MetaCubeX 组织下也未搜到 mihomo 仓库。**落地前请重新确认内核源码来源**（各鸿蒙项目锁定的 commit / 发布包 / 镜像均可作为替代入口）。
> **注 2**：Cexing 项目 README 提到集成了「Mihomo Smart 与 Zashboard」，但 `zashboard/zashboard` 已 404，社区有 `liandu2024/AnGe-ClashBoard`（★578）等 fork，引用前需自行核实。

---

### C.2 可直接借鉴的鸿蒙项目工程资产（"抄文件"清单）

| 来自项目 | 直接可用的文件/目录 | 用途 |
|---|---|---|
| ClashBox-Enhanced | `scripts/build-public-unsigned.sh`、`scripts/test-*.cjs`、`scripts/verify-stability-invariants.cjs`、`scripts/audit-public-snapshot.cjs` | 一键出 unsigned HAP；订阅/延迟/稳定性/内核生命周期回归脚本，直接当门禁 |
| Clash-Mate-for-HarmonyOS | `tools/build-bridge.ps1`、`tools/build.ps1`、`third_party/LOCK.json` | 内核桥构建脚本、App 构建脚本、内核版本锁定清单 |
| ClashOhos | `harmony/scripts/build-libclash-ohos.ps1`、`PLAN.md`、`VERIFICATION.md` | OHOS Go 交叉编译 `libclash.a`；架构计划与真机门禁记录模板 |
| LexiClash | `entry/libs/arm64-v8a/libflclash_core.so` + `cpp/prebuilt/arm64-v8a/flclash_core.h`、`native/build-core.sh`、`docs/tun.md`、`docs/app-routing.md`、`docs/privacy.md` | **预编译内核可直接起步**（克隆后无需装 Go）；TUN / 分应用 / 隐私三篇实现说明 |
| TunBox | `scripts/verify-ui-resource-bindings.mjs`、`switch-signing.ps1`、`README_HarmonyOS.md` | UI 资源绑定自检脚本；签名配置切换脚本 |
| XFX-939/harmonyos-clashbox-guide | 安装实录 + 验证脚本 | 签名/验签/证书升级的实机踩坑对照 |
| ClashBox | `master` 分支源码、Navigation 框架用法 | Navigation 框架用法与多端布局参考 |

> 除 ClashBox（GPL-3.0）、LexiClash（GPL-3.0）等 GPL 项目外，复用文件请连同 LICENSE / NOTICE 一起保留；直接复制代码到自己仓里会引入对应的 GPL 传染义务。

---

### C.3 鸿蒙官方 Kit / API：已在同类项目验证过的能力（别再自研）

| 要做的功能 | 官方能力 | 在哪个项目里出现过 |
|---|---|---|
| 扫码 / 相册识别导入订阅 | Scan Kit | LexiClash、clashh |
| 选择本地 YAML | Core File Kit · `DocumentViewPicker` | LexiClash、clashh |
| WebDAV 云同步 | RemoteCommunicationKit | LexiClash、ArkClash |
| 存节点密码 / 订阅凭据 | Asset Store Kit | TunBox、LexiClash |
| 桌面卡片 | Form Kit | Clash-Mate、LexiClash、clashh、ArkClash |
| 实况窗（进度通知） | Live View Kit | Clash-Mate、ArkClash |
| 后台长时任务 | Background Tasks Kit（`specialScenarioProcessing` / `taskKeeping` / `dataTransfer`） | LexiClash、TunBox |
| 网络切换监听 | Network Kit | TunBox、ClashBox-Enhanced |
| 加密备份 / 密钥派生 | Crypto Framework（PBKDF2-SHA256 / AES-256-GCM） | LexiClash、clashh |
| 配置持久化 | Preferences / 文件存储 | 全部项目 |
| 侧载与测试分发 | AppGallery Connect 邀请测试 | LexiClash（已上架邀请测试） |
| 应用市场内测 | DevEco Testing / AGC 内部测试 Profile | Clash-Mate README 提及 |

> 版本差异注意：API 17–25 没有「沉浸光感」等 API 26 才有的特性，涉及处需回退旧样式（ClashBox-Enhanced 的处理方式可参考）。

---

### C.4 提效路线（建议照着这个顺序用）

1. **起步少写一层内核桥**：克隆 LexiClash，直接用它的预编译 `libflclash_core.so` + `flclash_core.h` + `native/build-core.sh`（GPL-3.0，保留许可与 NOTICE），跳过从零编译 Go 内核的 2 周。
2. **构建门禁直接抄**：把 ClashBox-Enhanced 的 `scripts/test-*.cjs` + `scripts/verify-stability-invariants.cjs` 挪来当成你的回归门禁；再补 LexiClash 的 `verify-ui-resource-bindings` 思路。
3. **连接/日志/规则视图先不自研**：先用 metacubexd（MIT）嵌一个 WebView 面板顶住工具页，把时间留给连接状态机与保活。
4. **加密与二维码不自写**：加密备份用 Crypto Framework，二维码用 Scan Kit。
5. **签名链路**：本地开发用 DevEco 自动签名；CI 用 hpack 或 `hap-sign-tool.jar`；给朋友装包用 auto-installer / hap-installer。
6. **测试分发**：AGC 邀请测试（对标 LexiClash 做法），不用等正式上架。
7. **订阅格式兼容**：先用 mihomo 内置 share-link 转换；不够再本地/服务端挂 subconverter。

---

### C.5 许可汇总（一眼看清能怎么用）

| 组件 | 许可 | 使用约束 |
|---|---|---|
| mihomo / CMFA / FlClash / subconverter | GPL-3.0 | 分发链接改后的 HAP/二进制就要提供完整源码；自己用不受限 |
| sing-box | NOASSERTION | 引用前核对 LICENSE 文件 |
| meow-rs / metacubexd / yacd / hpack | MIT / Apache-2.0 | 保留声明，可商用可闭源（混入 GPL 内核时仍受 GPL 整体约束） |
| gVisor | Apache-2.0 | 保留 NOTICE |
| gvisor（静态库） | 同为 Apache-2.0 | 随包分发时附 NOTICE |
| 规则数据（v2ray-rules-dat / geoip） | 见仓库 LICENSE | 需核对后再内置 |

---

### C.6 未确认事项

- `MetaCubeX/mihomo` 的 GitHub 入口异常，需重新确认内核源码来源（见注 1）。
- `zashboard/zashboard` 仓库 404，Cexing 描述的 Zashboard 集成需核实来源（见注 2）。
- Kit / API 能力清单来自各项目 README 的自我描述，落地前按 HarmonyOS SDK API 26 官方文档逐项核对权限申请方式与 API 签名。
- 本清单未收录任何机场、订阅、节点或代理服务，仅列技术组件与工具。
