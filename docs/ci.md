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

## 二、可选：带真实内核的 HAP

- 默认（未配 `CORE_SO_URL`）：仓库里没有 `entry/libs/arm64-v8a/libclash.so`，CMake 自动改用 `entry/src/main/cpp/core_stub.cpp`。
  产物可安装、可启动、可授权 VPN、可创建 TUN，但点「连接」会在内核启动处失败（返回码 3）——用于验证 UI / VPN 扩展链路。
- 要带真内核：在具备 OHOS Go 工具链的机器上执行 `scripts/build-core.sh` 得到 `libclash.so`，
  上传到可访问 URL，配 Secrets：`CORE_SO_URL`（+ 可选 `CORE_SO_SHA256`）。workflow 会下载并链接真内核。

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
