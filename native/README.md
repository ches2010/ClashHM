# native —— Go 内核桥（M1）

```
native/
└─ bridge/
   ├─ go.mod          require github.com/metacubex/mihomo v1.7.0
   ├─ main.go         c-shared 导出：ClashStartVpn / ClashStopVpn / ClashReloadConfig / ClashValidateConfig / ClashCoreVersion / ClashFreeString
   ├─ session.go      会话参数解析与二次校验（stack / mtu / port / secret / configPath）
   ├─ hub.go          配置加载（UnmarshalRawConfig → ParseRawConfig → hub.ApplyConfig）
   ├─ tun.go          sing_tun + TUN fd（AutoRoute=false，路由由 VPN 扩展负责）
   └─ session_test.go 纯参数解析单测（无需 mihomo）
```

## 构建

```bash
export OHOS_GO_BIN=/path/to/ohos-go/bin
export OHOS_CLANG=/path/to/ohos-sdk/native/llvm/bin/aarch64-linux-ohos-clang
bash scripts/build-core.sh
```

产物：`entry/libs/arm64-v8a/libclash.so` + `entry/src/main/cpp/prebuilt/arm64-v8a/libclash.h`（均不入库）。

## 接口约定

| 导出函数 | 入参 | 返回 |
|---|---|---|
| `ClashStartVpn(sessionJSON, fd)` | 会话 JSON、TUN fd | 0 OK；1 参数错；2 会话非法；3 配置失败；4 TUN 启动失败 |
| `ClashStopVpn()` | — | 0 OK；5 未运行 |
| `ClashReloadConfig()` | — | 0 OK；5 未运行；6 重载失败（保留旧配置） |
| `ClashValidateConfig(yamlPath)` | YAML 路径 | JSON `{"ok":bool,"message":string}`（调用后需 `ClashFreeString`） |
| `ClashCoreVersion()` | — | 版本字符串（调用后需 `ClashFreeString`） |
| `ClashFreeString(p)` | C 字符串 | — |

## 已知未验证点（首次在本机构建时要核对）

- `mihomo v1.7.0` 的 `config.RawConfig` 字段名（`ExternalController` / `Secret` / `Tun`）与 `sing_tun.New(options, tunnel.Tunnel)`、`lc.Tun.MTU`（按 `uint32`）签名为按 CMFA 桥接写法推断，需以实际 go.sum 拉到的版本校验。
- `mihomo` 源码来源待确认：`third_party/LOCK.json` 记录了 CMFA 子模块指针 `af0c8cd…`。
