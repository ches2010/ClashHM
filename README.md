# ClashHM

[![Build unsigned HAP](https://github.com/ches2010/ClashHM/actions/workflows/build-unsigned-hap.yml/badge.svg)](https://github.com/ches2010/ClashHM/actions/workflows/build-unsigned-hap.yml)

HarmonyOS 原生 Clash / mihomo 代理客户端（ArkTS/ArkUI + mihomo 内核 + 系统 TUN，双进程隔离）。

> **状态：M0 工程骨架。** 技术方案已定稿；界面、内核桥与 VPN 扩展待开工。当前仓库包含工程骨架、方案文档与脚本占位。

- 目标系统：HarmonyOS 7 / API 26（兼容下限 5.0.5(17)）
- 目标架构：arm64-v8a（手机 / 折叠屏 / 平板 / 2in1）
- 许可：GPL-3.0

## 特性（规划）

- 系统级 TUN（`VpnExtensionAbility`），规则 / 全局 / 直连热切换
- 订阅导入：URL、本地 YAML、分享链接、二维码、`clash://` DeepLink
- 策略组与节点选择、延迟测速（并发、可取消）、离线预选
- 分应用代理（白名单 / 黑名单）
- 实时流量、连接、日志、DNS 诊断
- 三级后台保活、桌面卡片、实况窗
- 本地 AES-256-GCM 加密备份、WebDAV 同步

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
AppScope/                 应用级配置与资源
entry/                    主模块（ArkTS + NAPI + VPN 扩展）
  src/main/ets/           pages / commons / vpnability / entryability
  src/main/cpp/           N-API 桥（CMake）
native/                   Go 内核桥与构建说明
scripts/                  构建、自检脚本
third_party/LOCK.json     内核版本锁定
docs/                     方案、调研、架构契约
.github/workflows/ci.yml  CI 占位
```

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M0 | 工程骨架、文档、CI 占位 | 进行中 |
| M1 | 内核构建（libclash.so）+ N-API 桥 | 代码已入库（待本机编译验证） |
| M2 | VpnExtensionAbility、TUN、连接状态机 | 代码已入库（待本机编译验证） |
| M3 | 订阅、配置合成、controller 客户端、测速、代理模式 | 进行中（精简版已入库） |
| M4 | 三级保活、卡片、实况窗、多端布局 | 代码已入库（待本机编译验证） |
| M5 | 签名脚本、发布说明、合规材料 | 待开始 |

## 开发环境

- DevEco Studio 26.0.0+（含 HarmonyOS SDK API 26、Native 工具链、hdc）
- OpenHarmony Go 1.24.5+（`GOOS=openharmony`，官方 Go 无法编 c-shared）
- Node 18+（hvigor 需要 java，使用 DevEco 自带 jbr）

## 构建

```bash
# 1. 首次：生成构建配置
cp build-profile.example.json5 build-profile.json5   # 在 DevEco 中配置签名

# 2. 内核（首次或升级内核时）
bash scripts/build-core.sh

# 3. HAP
bash scripts/build-hap.sh debug
```

当前为 M1：先跑 `scripts/build-core.sh` 产出 `libclash.so`，再由 hvigor 编译 HAP。

## CI：自动构建未签名 HAP 与发布

- 工作流 `.github/workflows/build-unsigned-hap.yml`（含 `core` job：公开 NDK + 补丁 Go 自动编 `libclash.so`）：
  - push main / PR → 构建未签名 HAP 并上传 artifact
  - push tag `v*` 或 Actions 手动填 tag → 自动创建/更新 GitHub Release（附 `ClashHM-<tag>-unsigned.hap` + `SHA256SUMS.txt`）
- Command Line Tools 受华为许可限制不可公开分发，需要先配置来源：见 [docs/ci.md](docs/ci.md)
- 未签名包真机安装步骤、应用内「导出日志」与 hdc 取日志：见 [docs/testing.md](docs/testing.md)

## 文档

- [CI 与发布](docs/ci.md)
- [真机测试与日志导出](docs/testing.md)
- [开发技术方案 V1.0](docs/technical-plan.md)
- [架构契约](docs/architecture.md)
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
