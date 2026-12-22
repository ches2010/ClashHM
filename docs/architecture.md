# 架构契约（M0）

## 1. 进程边界（不变量）

- `entry`（UI 进程）**禁止** import / dlopen 内核 `.so`。
- 内核与 TUN 只存在于 `ClashVpnAbility`（VPN 扩展进程）。
- UI ↔ VPN 进程只交换三类数据：会话命令（N-API / 会话文件）、controller REST/WS、状态文件。

## 2. 会话文件

- `vpn-command.json`：下发给 VPN 扩展的启动参数（见技术方案 5.1）
- `vpn-status.json`：VPN 扩展回报的状态（见技术方案 5.2）
- 缺字段的旧会话按默认值回落：`stack=system`、`mtu=1400`

## 3. 控制器

- 监听 `127.0.0.1:9090`（可配），`secret` 由 CSPRNG 生成，只存在于会话与运行时配置中。
- 路径拼接统一 `encodeURIComponent(name)`，防止分组名含 `/` 破坏 REST 路径。
- WebSocket 订阅：页面隐藏即取消；断线按 1s/2s/4s 退避。

## 4. 配置事务

```
draft → validate（内核校验） → staging → atomic swap（runtime.yaml） → 失败回滚 .bak → 救援模式
```

## 5. 错误码（见技术方案 5.5）

E_VPN_PERMISSION / E_TUN_CREATE / E_CONFIG_INVALID / E_CORE_START / E_TASK_START / E_CTRL_UNREACHABLE

## 6. 保活（见技术方案 4.3）

1. `specialScenarioProcessing`（需 `KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO`）
2. `taskKeeping` + RunningLock（PC / 2in1）
3. `dataTransfer` 实况窗（手机 / 平板回落）

## 7. 状态判定

以系统 VPN 网卡存在性为准，禁止仅凭 `running` 文件或端口可达判定为已连接。
