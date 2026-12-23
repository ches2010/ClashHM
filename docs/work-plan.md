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
| P3-1 | 正式签名脚本 + 发布说明 | M5 | 复用 `hap-sign-tool` 流程，文档化 DevEco 自动签名与 CI 签名 |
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
- [ ] P1 追加：v0.4.3 真机新发现（已记入待修）
  - D-12 连接状态下应用内拉订阅失败：`导入失败：Failed to resolve the host name`（18:52:44）——VPN 开启时 UI 进程 DNS 解析失败
  - D-13 断开耗时约 8 s：VPN 侧 `publish('stopped')` 未落盘（导出时 vpn-status.json 仍为 `state=stopping`），UI 等到 `STOP_TIMEOUT_MS=8000` 超时
- [ ] P2-1 … P2-9
- [ ] P3-1 … P3-5
