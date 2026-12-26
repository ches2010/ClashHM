# ClashHM

[![Build unsigned HAP](https://github.com/ches2010/ClashHM/actions/workflows/build-unsigned-hap.yml/badge.svg)](https://github.com/ches2010/ClashHM/actions/workflows/build-unsigned-hap.yml)

HarmonyOS 原生 Clash / mihomo 代理客户端（ArkTS/ArkUI + mihomo 内核 + 系统 TUN，双进程隔离）。

- 当前版本：v0.5.11（最新 Release 见 [Releases](https://github.com/ches2010/ClashHM/releases)）
- 目标系统：HarmonyOS 7 / API 26（兼容下限 5.0.5(17)）
- 目标架构：arm64-v8a
- 许可：GPL-3.0

## 功能

- 系统级 TUN（`VpnExtensionAbility`），协议栈 `system / gvisor / mixed`，MTU 1400
- 订阅管理：多订阅列表（切换 / 删除）、URL 订阅（Clash YAML 或 base64）、本地 YAML 文件导入、自动更新（12 / 24 / 72 小时）
- 节点与测速：分组与节点选择（global 模式走 GLOBAL 组）、逐节点测速（并发 8、3 s 超时）、实时进度与状态、按速度排序、定位当前节点
- 分应用代理：白名单 / 黑名单，系统应用选择器（DeviceSecurityKit `antifraudPicker`）
- 规则查看、活动连接（关闭单条 / 全部）、内核日志流（独立滚动框）
- 实时流量、连接面板、模式热切换（规则 / 全局 / 直连）
- 三级后台保活（specialScenarioProcessing → taskKeeping → dataTransfer 实况窗）、桌面 2×2 卡片
- 健康探活 + 断线自动恢复、网络切换（Wi-Fi ↔ 蜂窝）自动恢复
- 诊断日志导出（DiagExport，含设置、日志、netdiag、forms.json）
- 深色「仪表」界面（底部页签：首页 / 订阅 / 节点 / 规则 / 分应用 / 活动 / 设置）

## 下载与安装（未签名 HAP 为最终产物）

本项目的最终产物就是 **未签名 HAP**：每个 GitHub Release 提供
`ClashHM-<tag>-unsigned.hap` 与 `SHA256SUMS.txt`，仓库不提供正式签名包，也不含签名脚本。

1. 从 [Releases](https://github.com/ches2010/ClashHM/releases) 下载 HAP 与 `SHA256SUMS.txt`，校验 SHA-256。
2. 用 **DevEco Studio 的自动签名** 对未签名 HAP 重新签名后再安装（未签名 HAP 不能直接安装）。
3. 注意：`module.json5` 声明了受限 ACL 权限 `ohos.permission.USE_FRAUD_APP_PICKER`（分应用系统选择器用）。
   **签名 Profile 必须包含该 ACL**（DevEco 自动签名会申请并写入调试 Profile），否则安装报 `9568289`。
   若复用了旧 `.p7b` 导致 ACL 没写进去：先移除 `~/.ohos/config` 下同名 `.p7b` 再自动签名。
4. 完整步骤见 [docs/release.md](docs/release.md)。

## 架构

```
ArkUI 应用进程（entry，不加载内核 .so）
   │  N-API 会话命令 / controller 127.0.0.1:9090 REST+WS / 沙箱会话文件
   ▼
VPN 扩展进程（VpnExtensionAbility：TUN fd、长时任务、实况窗）
   │  Go c-shared 内核 libclash.so（mihomo）+ gVisor 协议栈
   ▼
系统 TUN 虚拟网卡 → 物理网络（协议栈 system/gvisor/mixed，MTU 1400）
```

详细设计见 [docs/technical-plan.md](docs/technical-plan.md)。

## 目录结构

```
AppScope/                 应用级配置与资源（图标、版本号）
entry/                    主模块（ArkTS + NAPI + VPN 扩展）
  src/main/ets/           pages / commons / vpnability / entryability / formability / widget
  src/main/cpp/           N-API 桥（CMake）
native/bridge/            Go 内核桥（libclash.so）
scripts/                  构建、自检脚本
scripts/ci/               CI 构建脚本（内核、HAP）
third_party/LOCK.json     内核版本锁定
docs/                     方案、架构契约、CI、测试、发布
.github/workflows/        CI 与自动发布
```

## 构建

```bash
# 1. 首次：生成构建配置（在 DevEco 中配置签名）
cp build-profile.example.json5 build-profile.json5

# 2. 内核（首次或升级内核时）
bash scripts/build-core.sh

# 3. HAP
bash scripts/build-hap.sh debug
```

## CI：自动构建未签名 HAP 与发布

- 工作流 `.github/workflows/build-unsigned-hap.yml`（含 `core` job：公开 NDK + 补丁 Go 自动编 `libclash.so`）：
  - push main / PR → 构建未签名 HAP 并上传 artifact
  - push tag `v*` 或 Actions 手动填 tag → 自动创建/更新 GitHub Release（附 `ClashHM-<tag>-unsigned.hap` + `SHA256SUMS.txt`）
- Command Line Tools 受华为许可限制不可公开分发，来源配置见 [docs/ci.md](docs/ci.md)

## 文档

- [发布与安装说明（未签名 HAP）](docs/release.md)
- [CI 与发布](docs/ci.md)
- [真机测试与日志导出](docs/testing.md)
- [开发技术方案 V1.0](docs/technical-plan.md)
- [架构契约](docs/architecture.md)
- [后续工作计划](docs/work-plan.md)
- [生态调研](docs/research-ecosystem.md)
- [鸿蒙 Clash 仓库清单](docs/repo-inventory.md)
- [提效资产清单](docs/asset-list.md)

## 许可与致谢

本项目以 **GPL-3.0** 发布。设计参考并致谢 mihomo（MetaCubeX）、gVisor（Google）、FlClash、
LexiClash、ArkClash、ClashBox、TunBox、Clash-Mate-for-HarmonyOS、ClashOhos 等开源项目。
分发二进制时必须同时提供对应完整源码与 NOTICE。

## 免责声明

- 本项目**非官方**，与 MetaCubeX、Clash Meta、华为均无隶属关系。
- 本项目仅提供客户端工具，**不提供**任何节点、订阅或代理服务。
- 本项目与 GitHub 上其他同名项目（如 maxin0324/ClashHM）无关。
- 使用本项目须遵守所在地法律法规。
