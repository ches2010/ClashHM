# 发布与安装说明（未签名 HAP 为最终产物）

## 最终产物

- GitHub Release 资产：`ClashHM-vX.Y.Z-unsigned.hap` + `SHA256SUMS.txt`
- **未签名 HAP 是本项目的最终交付物**：仓库不提供正式签名包，也不提供签名脚本。
- 版本号来自 `AppScope/app.json5` 的 `versionName`；每次 push tag `v*` 由 CI 自动构建并创建/更新 Release。

## 安装步骤

1. 从 [Releases](https://github.com/ches2010/ClashHM/releases) 下载 `ClashHM-vX.Y.Z-unsigned.hap` 与 `SHA256SUMS.txt`，并校验：

   ```bash
   sha256sum -c SHA256SUMS.txt
   ```

2. 用 **DevEco Studio 自动签名** 重新签名：
   - DevEco Studio 打开本工程 → Project Structure → Signing Configs → 勾选 *Automatically generate signature*（登录华为开发者账号）
   - 或用 DevEco 对 HAP 走「签名」流程生成已签名包。
   - 未签名 HAP 不能直接 `hdc install`。

3. 安装到真机：

   ```bash
   hdc install -r <已签名>.hap
   ```

## 受限 ACL 权限提示（重要）

`entry/src/main/module.json5` 声明了受限 ACL 权限 `ohos.permission.USE_FRAUD_APP_PICKER`（用于「分应用」页的系统应用选择器）。

- 签名 Profile 必须包含该 ACL，否则安装会失败并报 **`9568289 grant request permissions failed`**。
- DevEco 自动签名会向 AGC 申请调试 Profile 并自动把 ACL 写入 `acls.allowed-acls`。
- 若 DevEco 复用了旧的同名 `.p7b`（`~/.ohos/config`），ACL 不会补进去：先把旧 `.p7b` 移走，再重新自动签名（证书与密钥会重新生成）。

## 升级

- 覆盖安装即可（`versionCode` 单调递增）。
- App 内「设置 → 检查更新」会查询 GitHub latest release 的 tag，与当前版本比较并提示。

## 相关

- CI 流程：[docs/ci.md](ci.md)
- 真机测试与日志导出：[docs/testing.md](testing.md)
