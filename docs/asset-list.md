# 鸿蒙 Clash 开发提效 · 可复用资产清单

配套文档：《鸿蒙 Clash 代理客户端 开发技术方案 V1.0》· Skill「鸿蒙 Clash 开发」· 知识库《鸿蒙 Clash 仓库完整清单》
整理日期：2026-12-21 ｜ ★ / 许可 / 更新时间为当日实测值（GitHub API）

---

## 一、外部项目（现成可复用，不用自己写）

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

## 二、可直接借鉴的鸿蒙项目工程资产（"抄文件"清单）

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

## 三、鸿蒙官方 Kit / API：已在同类项目验证过的能力（别再自研）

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

## 四、提效路线（建议照着这个顺序用）

1. **起步少写一层内核桥**：克隆 LexiClash，直接用它的预编译 `libflclash_core.so` + `flclash_core.h` + `native/build-core.sh`（GPL-3.0，保留许可与 NOTICE），跳过从零编译 Go 内核的 2 周。
2. **构建门禁直接抄**：把 ClashBox-Enhanced 的 `scripts/test-*.cjs` + `scripts/verify-stability-invariants.cjs` 挪来当成你的回归门禁；再补 LexiClash 的 `verify-ui-resource-bindings` 思路。
3. **连接/日志/规则视图先不自研**：先用 metacubexd（MIT）嵌一个 WebView 面板顶住工具页，把时间留给连接状态机与保活。
4. **加密与二维码不自写**：加密备份用 Crypto Framework，二维码用 Scan Kit。
5. **签名链路**：本地开发用 DevEco 自动签名；CI 用 hpack 或 `hap-sign-tool.jar`；给朋友装包用 auto-installer / hap-installer。
6. **测试分发**：AGC 邀请测试（对标 LexiClash 做法），不用等正式上架。
7. **订阅格式兼容**：先用 mihomo 内置 share-link 转换；不够再本地/服务端挂 subconverter。

---

## 五、许可汇总（一眼看清能怎么用）

| 组件 | 许可 | 使用约束 |
|---|---|---|
| mihomo / CMFA / FlClash / subconverter | GPL-3.0 | 分发链接改后的 HAP/二进制就要提供完整源码；自己用不受限 |
| sing-box | NOASSERTION | 引用前核对 LICENSE 文件 |
| meow-rs / metacubexd / yacd / hpack | MIT / Apache-2.0 | 保留声明，可商用可闭源（混入 GPL 内核时仍受 GPL 整体约束） |
| gVisor | Apache-2.0 | 保留 NOTICE |
| gvisor（静态库） | 同为 Apache-2.0 | 随包分发时附 NOTICE |
| 规则数据（v2ray-rules-dat / geoip） | 见仓库 LICENSE | 需核对后再内置 |

---

## 六、未确认事项

- `MetaCubeX/mihomo` 的 GitHub 入口异常，需重新确认内核源码来源（见注 1）。
- `zashboard/zashboard` 仓库 404，Cexing 描述的 Zashboard 集成需核实来源（见注 2）。
- Kit / API 能力清单来自各项目 README 的自我描述，落地前按 HarmonyOS SDK API 26 官方文档逐项核对权限申请方式与 API 签名。
- 本清单未收录任何机场、订阅、节点或代理服务，仅列技术组件与工具。
