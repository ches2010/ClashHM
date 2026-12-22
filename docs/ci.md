# CI：自动构建未签名 HAP 与发布 Release

工作流：`.github/workflows/build-unsigned-hap.yml`

| 触发 | 结果 |
|---|---|
| push main / PR | 构建未签名 HAP，上传 artifact `clashhm-unsigned-hap` |
| push tag `v*` | 构建 + 自动创建/更新 GitHub Release |
| Actions → Run workflow（填 tag） | 同上（也可只留空只出 artifact） |

## 一、必须先配一次：Command Line Tools 来源

华为 Command Line Tools 受华为开发者许可约束，**不允许公开再分发**，所以不能直接写死下载地址。二选一：

### 方式 A：私有仓库 Release 托管（推荐，社区通用做法）

1. 从华为开发者官网下载**最新版** Command Line Tools（Linux x64）zip；
2. 建一个私有仓库（例如 `ches2010/harmonyos-tools`）；
3. 建 Release，tag 如 `clt-26.0.0`，上传：
   - `commandline-tools-linux-x64-<版本>.zip`（超过 2GB 就分卷：`.zip.part-aa`、`.zip.part-ab`…）
   - `SHA256` 文本文件（第一行写整包 sha256）
4. 本仓库 Settings → Secrets and variables → Actions：
   - Variables：`HARMONYOS_TOOLS_REPO` = `ches2010/harmonyos-tools`；`HARMONYOS_TOOLS_TAG` = `clt-26.0.0`
   - Secrets：`HARMONYOS_TOOLS_TOKEN` = 只读该私有仓库的 fine-grained token（Contents: Read）

### 方式 B：直链 zip

Secrets：`CLT_URL`（zip 直链 URL，Actions 运行时能访问）；可选 `CLT_SHA256`。

> 未配置任何来源时，`scripts/ci/fetch-clt.sh` 会直接失败并提示 `docs/ci.md`。

## 二、内核自动构建（core job）

workflow 里有一个 `core` job，**不依赖华为账号 / CLT**，全用公开资源：

1. `actions/setup-go` 按 `.go-version`（1.27.5）装 Go；
2. `scripts/ci/fetch-ohos-ndk.sh`：从公开源 `repo.huaweicloud.com/openharmony/os/<release>/ohos-sdk-windows_linux-public.tar.gz`
   边下边解，只取出 `ohos-sdk/linux/native-linux-x64-26.0.0.38-Beta.zip`（可用 `OHOS_RELEASE` / `OHOS_NDK_MEMBER` 覆盖）；
3. `scripts/ci/build-core-ci.sh`：
   - 把 `.ci/patches/go-ohos-arm64.patch`（musl/dlopen 修复，GPL-3.0，来自 ArkClash，见 NOTICE.md）打到本地 Go 拷贝上；
   - `cd native/bridge && go mod tidy`；
   - `CGO_ENABLED=1 GOOS=linux GOARCH=arm64 CC=aarch64-unknown-linux-ohos-clang go build -buildmode=c-shared -tags with_gvisor ... -o entry/libs/arm64-v8a/libclash.so`
4. 上传 artifact `libclash`。

`build` job `needs: core`，会先下载 `libclash` 放进 `entry/libs/arm64-v8a/`：
- core 成功 → CMake 链接真内核；
- core 失败 → 自动退回 `core_stub.cpp`（连接会失败，返回码 3），HAP 仍可构建（用来验证界面/VPN 扩展链路）。

> 本地也可以用 `scripts/ci/build-core-ci.sh`（需自备 OHOS_SDK）或原来的 `scripts/build-core.sh`。

## 三、触发

```bash
# 手动跑一次（只构建，不发布）
gh workflow run build-unsigned-hap.yml

# 指定 tag → 构建并发布 Release
gh workflow run build-unsigned-hap.yml -f tag=v0.2.0
```

或直接 `git tag v0.2.0 && git push origin v0.2.0`。

## 四、产物

- `dist/ClashHM-<ref>-unsigned.hap`
- `dist/SHA256SUMS.txt`
- Release 资产同名（未签名 HAP 不能直接在真机安装，见 `docs/testing.md`）

## 五、已知待验证点（首次真跑时重点看日志）

1. SDK 版本串：`build-profile.example.json5` 里写的是 `26.0.0`（对齐可运行项目），若报 SDK 不匹配按报错调整。
2. `hvigorw` 位置：脚本会在 CLT 目录里 `find` 查找；找不到时会打印目录结构。
3. `hvigor/hvigor-config.json5` 的 `modelVersion` 与 SDK 不匹配时需要同步。
4. `module.json5` 未声明 `ohos.permission.VPN`（可运行的参考项目也未声明，靠 `vpn` 类型扩展）；如你的 SDK 要求声明，按错误提示补回并在 AGC 申请 ACL。
5. 缺 `runtime.yaml`（M3 才生成）：带真内核时会因找不到配置报错，属阶段性预期。
6. core job 首次跑还要验证：`go mod tidy` 能否拉到 `github.com/metacubex/mihomo v1.7.0`、Go 补丁能否干净打到 1.27.5、`-tags with_gvisor` 是否足够（如缺 OHOS 适配可能需要参考 ArkClash 补 mihomo 补丁）。
