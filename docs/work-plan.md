# ClashHM 后续工作计划（v0.4.3 → v1.0.0）

依据：《鸿蒙 Clash 代理客户端（ClashHM）验收报告（v0.4.2）》缺陷清单 D-01～D-11；《开发技术方案 V1.0》§7.2 真机验证矩阵、§7.4 验收指标、§8 里程碑 M5。

## 0. 总体安排

| 阶段 | 目标版本 | 主题 | 出口标准 |
|---|---|---|---|
| P1 | v0.4.3 | 验收缺陷修复（P1 两项 + 时延打点） | CI 绿 + Release v0.4.3 + 真机回归日志 |
| P2 | v0.5.0 | 功能补齐（T03/T05/T07/T09/T11/T12 等） | 真机矩阵补齐通过 + Release v0.5.0 |
| P3 | v1.0.0 | 发布与合规（M5）、长稳与取样 | §7.4 五项指标达标 + 正式验收复核 |

---

## P1（v0.4.3）— 本轮执行

| 编号 | 任务 | 对应缺陷 | 涉及文件 | 验收方式 |
|---|---|---|---|---|
| P1-1 | 面板 WebSocket 自动重连（退避 1/2/4/8 s），`stop()` 后不再重连；错误日志改为 `code=… msg=…` | D-01 | `commons/TrafficMonitor.ts` | 真机日志应出现 `traffic closed` → `reconnect in …ms` → `traffic connected`，面板持续刷新 |
| P1-2 | 配置写入改为 `staging → 旧文件备份 .bak → rename 原子替换`，新增 `rollbackRuntime()` | D-02 | `commons/ConfigService.ts` | 文件 `runtime.yaml.staging` / `.bak` / `.bad` 可见；导入后旧配置留在 `.bak` |
| P1-3 | 重载前先 `validateConfig`：ok 才 reload；不 ok 回滚 `.bak` 保留旧配置；启动失败回滚 `.bak` 重试一次 | D-02 / T10 | `vpnability/ClashVpnAbility.ets` | 日志 `validateConfig ok=false msg=…` + `rolled back`；旧配置继续生效 |
| P1-4 | 连接耗时打点：`startVpnExtensionAbility returned, timing=…ms`、`status running -> CONNECTED, total=…ms` | D-09 | `commons/ConnectionService.ts` | 日志直接读到总时延，用于后续定位 >2 s 的样本 |

**本轮交付**：commit + CI 绿 + tag `v0.4.3` + Release（unsigned HAP + SHA256SUMS）。

---

## P2（v0.5.0）— 功能补齐

| 编号 | 任务 | 对应项 | 说明 |
|---|---|---|---|
| P2-1 | 分应用代理（白/黑名单，包名集合） | D-03 / T05 / F07 | VPN 扩展按包名限制进入 VPN 的应用；设置页增加名单管理 |
| P2-2 | 协议栈切换 `system / gvisor / mixed` | D-04 / T03 | 会话 `stack` 可配置并真机验证 TCP/UDP/DNS 与 MTU 一致 |
| P2-3 | 断线自动恢复 + 状态探测 | D-05 / F01 / T09 | CONNECTED 期间探测 controller 可达性；失效则受控重连（指数退避，最多 3 次） |
| P2-4 | 网络切换（Wi-Fi↔蜂窝）处理 | T07 | 监听网络变化，重建 DNS 池/连接，3 s 内恢复 |
| P2-5 | 测速完善 | T11 / F04 | 结果写日志留痕；二次点击取消；整组测速进度 |
| P2-6 | 订阅能力补齐 | D-08 / F02 / F11 | 本地 YAML 导入、base64 分享链接转换、定时自动更新（12/24/72h） |
| P2-7 | 规则页 / 关闭连接 / 日志流 | F08 / F10 | `/rules` 查看、`DELETE /connections/{id}`、`/logs` WS 流 |
| P2-8 | 外观 | F15 | 深色/跟随系统、主题色 |
| P2-9 | 卡片 / 实况窗补测 | D-10 / T12 | 2×2 卡片状态同步；dataTransfer 档实况窗进度触发验证 |

**出口**：T03 / T05 / T07 / T09 / T11 / T12 真机通过并有日志证据；Release v0.5.0。

---

## P3（v1.0.0）— 发布、合规与正式验收

| 编号 | 任务 | 对应项 | 说明 |
|---|---|---|---|
| P3-1 | 发布说明 + 安装/签名指引（**未签名 HAP 为最终产物**，不做正式签名脚本） | M5 | 见 docs/release.md：Release 只提供 unsigned HAP + SHA256SUMS；用 DevEco 自动签名后安装；注意 `USE_FRAUD_APP_PICKER` ACL |
| P3-2 | AGC `ohos.permission.VPN` 受限 ACL 申请 | D-07 / R1 | 上架与真机正式安装前置；附申请材料清单 |
| P3-3 | 应用内「关于 / 免责声明 / 许可」页 | D-11 / R7 | GPL-3.0 源码与声明入口 |
| P3-4 | 24 h 长稳 + 50 次连接成功率取样 | D-06 / §7.4 | 记录断连次数、成功率，形成数据表 |
| P3-5 | 全量回归 + 正式验收复核 | §7.2 / §7.4 | 更新验收报告为 v1.0.0 版本并给出「通过」结论 |

**出口**：§7.4 五项指标全部达标；验收报告复核通过 → v1.0.0。

---

## 风险与依赖

- P2-1/P2-2 依赖 VPN 扩展侧系统 API 的能力边界，需要真机验证；若受限则调整为「分应用列表 + 提示」的降级方案。
- P3-2 的 AGC ACL 审批周期不可控，建议提前提交。
- 每个阶段结束都打 tag 由 CI 自动发布 unsigned HAP，便于真机回归。

## 进度跟踪

- [x] P1-1 WS 自动重连（v0.4.3，真机已验证 18:53:39/18:53:40 `reconnect in 1000ms` → `traffic connected`；退避 1/2/4/8 s 正常）
- [ ] P1-2 原子替换 + .bak + .bad（v0.4.3 代码已上线；真机未取证：诊断导出未列 config 目录，待 v0.4.4 补清单后复验）
- [ ] P1-3 validate 后 reload / 失败回滚 / 启动重试（v0.4.3 代码已上线；真机本次无重载、无启动失败，未触发）
- [x] P1-4 连接耗时打点（v0.4.3，真机 `timing=1632ms` / `total=1933ms`，≤2 s）
- [x] P1-5 **D-12** 内核 DNS 强制启用（v0.4.4）：`native/bridge/hub.go` 在配置未启用 dns 时强制 `raw.DNS.Enable=true` 并给纯 IP nameserver（223.5.5.5 / 119.29.29.29）。根因：订阅 YAML 无 `dns:` 段 → mihomo 默认 dns.enable=false → VPN 把系统 DNS 劫持到 172.19.0.2:53 后无人应答。**真机待复验**
- [x] P1-6 **D-13** 断开秒完成（v0.4.4）：`ClashVpnAbility.finishStop()` 先 `CoreBridge.stopVpn()` → `publish('stopped')` → 再 `releaseResources()`；`ConnectionService.disconnect()` 把 `state=stopping` 也视为终止状态，不再等 `STOP_TIMEOUT_MS=8000`。**真机待复验**
- [x] P1-7 诊断导出补目录清单（v0.4.4）：`DiagExport.buildReport()` 增加 `--- dir: files ---` 与 `--- dir: files/config ---`（文件名 + 字节数），用于 D-02 的 `.bak` / `.bad` / `.staging` 取证
- [x] 版本号补齐（v0.4.4）：`AppScope/app.json5` versionName 0.4.4 / versionCode 1000004（此前一直是 0.1.0）
- [x] v0.4.4 真机回归（日志 1797996081228，12-23 03:18–03:21 会话）
  - [x] D-13 已验证：03:21:00.73 VPN onDestroy → 03:21:01.05 `disconnected`（≈0.3 s），导出时 vpn-status.json 为 `state=stopped`（原为 stopping + 8 s 超时）
  - [x] P1-2 已验证：`--- dir: files/config ---` 出现 `runtime.yaml` 129771 与 `runtime.yaml.bak` 129771
  - [ ] P1-3 仍未触发：本次无重载/无启动失败（`validateConfig` 分支仍待真机）
  - [ ] D-12 未修复：VPN 开启时仍 `导入失败：Failed to resolve the host name`（03:19:53 / 03:20:16 / 03:20:28 三次）；断开后同一 URL 返回 HTTP 404 → 说明联网恢复、故障仅在 VPN 开启时
  - [ ] D-09 回归样本：03:19:18 connect → 03:19:41 CONNECTED，total=22539 ms（`startVpnExtensionAbility` 阻塞 22.2 s；疑似新装后首次 VPN 授权弹窗等待，待分段打点确认）
- [x] v0.4.5 诊断增强（commit 15b10e5，Release v0.4.5，HAP 88,400,882 B）
  - `CoreLogMonitor.ts`：WS 订阅控制器 `/logs?level=debug`，按关键字（DNS/error/timeout/dial/reject）落 DiagLog 标签 `CORE`，连接后自动订阅、断开停
  - `ClashApi.dnsQuery()`：连接成功后自动 `GET /dns/query?name=www.example.com&type=A` 并写日志（DNS 未启用时内核会回 "DNS section is disabled"），用二分法区分「内核解析」与「TUN 劫持」两段
  - `ConnectionService`：`startVpnExtensionAbility calling at timing=…` 分段打点，定位 D-09 的 22 s 阻塞点
  - `hub.go`：注入 DNS 时同步设 `EnhancedMode = fake-ip`、`FakeIPRange = 198.18.0.1/16`（与 ArkClash 已验证做法一致）
  - 修复 CI 编译错误：`ClashApi.dnsQuery` 必须用 `http.RequestMethod.GET`（run #30 失败 → #31/#32 通过）
- [x] v0.4.5 真机验证（日志 1798007637981，12-23 06:18–06:34 会话）——**定位到 D-12 根因**
  - 连接耗时：`startVpnExtensionAbility calling at timing=36ms` → `returned timing=47ms` → `CONNECTED total=348ms`（分段打点生效；v0.4.4 那次 22 s 确为首次 VPN 授权弹窗等待，排除后时延 348 ms 达标）
  - CORE 日志 196 行：110 次 `route ip+net: netlinkrib: permission denied`
    - `[UDP] dial DIRECT (match GeoIP/cn) 172.19.0.1 → 114.114.114.114:53 / 223.5.5.5:53` 失败（DNS 上游全部挂）
    - `[TCP]/[UDP] dial PROXY (match Match/) → …:443 error: context deadline exceeded`（32 次）
    - `[DNS] resolve doh.pub … from udp://…` 全部因 UDP DIRECT 失败而无法解析
  - **根因**：鸿蒙禁用 netlink → mihomo `component/loopback/detector.go` 的 `CheckPacketConn` 调 `iface.IsLocalIp` → `net.Interfaces()` 报 permission denied → 所有 DIRECT UDP（含 DNS 上游）拨号在起跑前就失败；同时出站 socket 会再次进入 TUN
  - D-12 判定：**已定位，v0.4.6 修复**（不是 `dns.enable` 开关问题）
- [x] v0.4.6 根因修复（commit a5a0a89，Release v0.4.6，HAP 88,404,050 B）
  - 新增 `native/bridge/ohos_net.go`：
    - `//go:linkname disableLoopBackDetector` 关闭 loopback 检测（与 CMFA / ArkClash 一致）
    - cgo 调 `OH_NetConn_GetDefaultNet` + `OH_NetConn_BindSocket`（`-lnet_connection`，`__has_include` 兼容头）把每个出站 socket 绑定到默认物理网络，避免回环进 TUN
  - `scripts/ci/build-core-ci.sh`：ldflags 增加 `-checklinkname=0`
  - 版本号 0.4.6 / 1000006；CI run #33（main）+ #34（tag v0.4.6）绿
- [x] v0.4.6 真机验证（日志 1798017312465，12-23 09:12–09:15 会话）→ **D-12 关闭**
  - `netlinkrib` / `permission denied` / `dial DIRECT` 报错：**110 次 → 0 次**
  - DNS 全链路可用：`[DNS] hijack udp:172.19.0.2:53 from 172.19.0.1:…`（105 次）、`[DNS] resolve … from https://doh.pub:443/dns-query / tls://223.5.5.5:853` 成功返回 IP、大量 `cache hit`
  - 连接状态下订阅导入成功：09:14:00 `saved active profile bytes=116358` / `normalized profile lines: 49`（09:13:11 第一次失败是 `dial PROXY → raw.githubusercontent.com:443 context deadline exceeded`，切到 global 模式后成功）
  - **P1-3 正分支已验证**：09:14:01 VPN `validateConfig ok=true` → `config reloaded`（重载走通，失败回滚分支仍未触发）
  - 残余：2 次 `dial PROXY … context deadline exceeded`（cube-model.cubeagent.app、raw.githubusercontent.com，均在切 global 前，疑为所选节点超时，非系统缺陷）
- [ ] 待验证（P1 遗留）：坏配置注入 → `validateConfig ok=false` → `runtime.yaml rolled back from .bak` 且连接不断
- [x] **P2-2 协议栈切换**（v0.4.7，commit 5e0c2c1，Release v0.4.7 / HAP 88,419,282 B）
  - 新增 `commons/AppSettings.ts`：`filesDir/settings.json`（tmp+rename 原子写），字段 `stack`（system/gvisor/mixed）+ `mtu`（1280–1500）
  - `ConnectionService.connect()` 从设置读 `stack/mtu` 写入 `vpn-command.json`，日志 `CONN session settings stack=… mtu=…`
  - `Index.ets` 新增「协议栈」区块（三分段按钮 + 当前值 ✓）；已连接时切换自动 `disconnect → connect` 重建 TUN，未连接时下次连接生效
  - 内核侧无需改动：`session.go` 已校验 stack ∈ {system,gvisor,mixed}，`tun.go` 用 `StackTypeMapping`（gvisor/system/mixed 键名一致），CI `-tags with_gvisor` 已含 gVisor
  - 真机待测：切 system/gvisor/mixed 后连接、页面访问、日志确认 `TUN … ip stack: …`
- [x] v0.4.7 真机回归（日志 1798020881858，12-23 10:11–10:14 会话）——切协议栈/重连暴露 2 个问题
  - 现象：6 次 `core started` 中 3 次伴随 `E/VPN start failed code=4 start tun: unix.Fstat(34,...) failed: permission denied`；随后 `rolled back from .bak` + 重试成功
  - 问题①（D-14）：TUN fd 刚创建时偶发 `Fstat permission denied`（code 4）；原逻辑对 code 4 也回滚配置并生成 `.bad`，属误判（配置没坏）
  - 问题②：CORE 日志过吵（`[DNS]` debug 行占满 64KB 轮转），把 CONN 的 `session settings stack=…` 等关键行挤掉了 → 协议栈切换无法从日志取证
  - `settings.json` 出现（29B）；末段 `SET saved stack=system mtu=1400` 说明 UI 设置写入正常；`vpn-command.json` 曾为 `stack=gvisor`
- [x] v0.4.8 修复（commit 425c0d2，Release v0.4.8，HAP 88,422,887 B）
  - `ClashVpnAbility.start()`：`code=4` 时同一 fd 重试 3 次（200/400/800ms）**不回滚配置**；仅 `code=3`（配置失败）才 `rollbackRuntime`；新增日志 `core start request stack=… mtu=…`
  - `CoreLogMonitor`：只保留 warning/error/fatal + 含 `hijack` 的行（debug 行过滤），避免轮转吃掉 CONN 行
  - `DiagExport`：新增 `--- settings.json ---` 段
  - CI run #37（main）+ #38（tag）绿
- [x] v0.4.8 真机验证（日志 1798022707777，12-23 10:43–10:45 会话）→ **T03 通过 / D-14 关闭**
  - 三种协议栈依次切换连接，日志：`core start request stack=gvisor`→`CONNECTED total=2002ms`；`stack=mixed`→`total=717ms`；`stack=system`→`total=645ms`
  - D-14 重试生效：gvisor 那次出现 `start tun failed code=4, retry in 200ms` → `core started, running`（无感成功）
  - 本次会话无 `rolled back from .bak` 误回滚（3 条 rolled back 属 v0.4.7 旧会话 10:11–10:13；`runtime.yaml.bad` 是旧版遗留文件）
  - 每个协议栈连接后 `API dns query ok`（共 6 条，含重复展列）→ 内核 DNS 均正常；`netlinkrib` 0 次
  - 备注：连接前两次订阅导入 `Operation timeout`（未连 VPN 时直连 raw.githubusercontent.com 被墙，属网络环境；第三次成功）
- [x] **P2-1 分应用代理**（v0.4.9，commit 6d689fe，Release v0.4.9 / HAP 88,441,411 B）
  - `AppSettings` 扩展：`appMode`（off/allow/deny）+ `appList`（包名数组，正则校验、去重、上限 256）；日志 `SET saved stack=… mtu=… appMode=… apps=N`
  - `ClashVpnAbility.buildVpnConfig()`：白名单 → `config.trustedApplications`；黑名单 → `config.blockedApplications`；日志 `app access: whitelist/blacklist count=N`
  - `Index.ets` 新增「分应用代理」区块：关闭/白名单/黑名单三个按钮 + 包名输入（逗号分隔）+ 保存按钮；已连接时保存自动断开重连；白名单空列表拒绝并提示
  - CI run #39（main）+ #40（tag）绿（`trustedApplications/blockedApplications` 在 SDK API 26 存在）
  - 真机待测：白名单（如只加浏览器包名）→ 仅该应用走 VPN；黑名单 → 该应用绕过
- [ ] P2-3 断线自动恢复
- [ ] P2-6 订阅补齐（本地 YAML / base64 / 自动更新）
- [ ] P2-5 测速完善
- [ ] P2-7 规则页 / 关闭连接 / 日志流
- [ ] P2-8 深色主题
- [ ] P2-9 卡片 / 实况窗补测
- [ ] P2-1 … P2-9
- [ ] P3-1 … P3-5
