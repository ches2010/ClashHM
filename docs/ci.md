# CI：自动构建未签名 HAP 与发布 Release

工作流：`.github/workflows/build-unsigned-hap.yml`

| 触发 | 结果 |
|---|---|
| push main / PR | 构建未签名 HAP，上传 artifact `clashhm-unsigned-hap` |
| push tag `v*` | 构建 + 自动创建/更新 GitHub Release |
| Actions → Run workflow（填 tag） | 同上（也可只留空只出 artifact） |

## 一、Command Line Tools：默认已内置直链（无需配置）

`.ci/clt-url.txt` 里存了华为官方 CDN 直链（`commandline-tools-linux-x64-26.0.1.450.zip`，约 2.95 GB，带 `HW-CC-*` 签名参数）。
workflow 的「获取 HarmonyOS Command Line Tools」步骤默认直接下载并解压（下载后会打印 sha256）。

- 链接失效（403/404）时：去华为开发者官网重新获取链接，替换 `.ci/clt-url.txt` 即可；
- 也可以用更高优先级的覆盖方式，无需改仓库文件：
  1. Variables：`HARMONYOS_TOOLS_REPO` + `HARMONYOS_TOOLS_TAG`；Secrets：`HARMONYOS_TOOLS_TOKEN`（私有仓库存 zip，`gh release download`）
  2. Secrets：`CLT_URL`（任意直链）+ 可选 `CLT_SHA256`

### 本地开发参考（非 CI 使用）

- Linux x64：同 `.ci/clt-url.txt`
- macOS arm64：`https://contentcenter-vali-drcn.dbankcdn.cn/pvt_2/DeveloperAlliance_package_901_9/15/v3/AomWkzpPS52wvWcEeKCYOw/commandline-tools-mac-arm64-26.0.1.450.zip?HW-CC-KV=V1&HW-CC-Date=20261222T033622Z&HW-CC-Expire=315360000&HW-CC-Sign=08A801CD9948A5F8268E8A731EE8A697D7C59AA5D60A47AB7DBBBC4BFA547275`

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
