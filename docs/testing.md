# 真机测试与日志导出

## 1. 装包（未签名 HAP 不能直接装）

Release 里的 `ClashHM-<tag>-unsigned.hap` 是**未签名**包，`hdc install` 会报 `9568320 no signature file`。三种签名方式：

- **DevEco Studio 自动签名（推荐）**：打开工程 → File → Project Structure → Signing Configs → 自动签名 → Build 出已签名 HAP 或直接 Run
- **hap-sign-tool.jar 命令行**：

```bash
java -jar hap-sign-tool.jar sign-app -mode localSign -keyAlias "<alias>" \
  -signAlg SHA256withECDSA -appCertFile "<app.cer>" -profileFile "<signed.p7b>" \
  -inFile "ClashHM-v0.2.0-unsigned.hap" -keystoreFile "<app.p12>" -outFile "clashhm-signed.hap" \
  -keyPwd "***" -keystorePwd "***" -signCode 1
hdc install -r clashhm-signed.hap
```

- **hpack / hap-installer / auto-installer**（一键签名安装工具）

调试证书未实名约 14 天、实名后 180 天/一年；过期需重签。

## 2. 应用内导出日志（手机端）

首页 → **「导出日志」** → 系统保存面板 → 选位置（如「下载」）。
报告包含：设备信息（brand / model / osFullName / sdkApiVersion）、`vpn-status.json`、
`vpn-command.json`（secret 已打码）、ui / vpn 两份日志、内存最近 100 行。
同时在沙箱 `files/logs/clashhm-diag-<ts>.txt` 留一份。

## 3. 用 hdc 拉日志（PC 端）

```bash
# 先确认沙箱目录（包名 com.ches2010.clashhm，系统版本不同路径略有差异）
hdc shell ls /data/app/el2/100/base/com.ches2010.clashhm/haps/entry/files/logs/
hdc shell ls /data/app/el2/100/base/com.ches2010.clashhm/haps/entry/files/

hdc file recv /data/app/el2/100/base/com.ches2010.clashhm/haps/entry/files/logs/clashhm-ui.log ./
hdc file recv /data/app/el2/100/base/com.ches2010.clashhm/haps/entry/files/logs/clashhm-vpn.log ./
hdc file recv /data/app/el2/100/base/com.ches2010.clashhm/haps/entry/files/vpn-status.json ./

# 实时 hilog
hdc hilog | grep -E "ClashHM"
```

## 4. M2 真机预期现象

1. 点「连接」→ 系统 VPN 授权弹窗 → 允许。
2. `vpn-status.json` 阶段变化：`starting(init → tun → core)` → `running` 或 `error`。
3. 没配 `CORE_SO_URL` 的 CI 包（stub 内核）：状态 `FAILED`，详情「内核启动失败，返回码 3」，
   vpn 日志里有 `core stub: libclash.so not built` —— 预期行为。
4. 带真内核时：还需要 `files/config/runtime.yaml` 存在（M3 才会自动生成）。
   测试前可手工放一个最小配置，例如：

```yaml
mixed-port: 7890
mode: rule
rules:
  - MATCH,DIRECT
```

## 5. 常见故障

| 现象 | 排查 |
|---|---|
| 安装失败 `9568320` | 未签名，见第 1 节 |
| 连接失败「系统已有 VPN 连接（2203002）」 | 先断开其它 VPN 再试 |
| 连接超时 | 看 vpn-status.json / vpn-vpn 日志；确认授权弹窗被允许 |
| 一直 FAILED 且返回码 3 | stub 内核包，或 runtime.yaml 缺失/不合法 |
| 其它 SDK 权限错误 | 查看日志里的错误码；必要时声明 `ohos.permission.VPN` 并申请 ACL |
