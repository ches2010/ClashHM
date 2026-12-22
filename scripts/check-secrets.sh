#!/usr/bin/env bash
# 禁止把证书 / 根签名配置 / 已签名 HAP 提交到仓库
# 注意：entry/build-profile.json5 是模块级构建配置（合法，必须入库），不在检查范围
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
fail=0

bad_files=$(find . -type f \( \
    -name '*.p12' -o -name '*.p7b' -o -name '*.cer' -o -name '*.csr' \
    -o -name '*.keystore' -o -name '*.jks' -o -name '*.hap' -o -name '*.app' \) \
  -not -path './.git/*' 2>/dev/null || true)

if [ -n "$bad_files" ]; then
  echo "❌ 发现敏感文件（禁止提交）：" >&2
  echo "$bad_files" >&2
  fail=1
fi

if [ -f "./build-profile.json5" ]; then
  echo "❌ 根目录存在 build-profile.json5（含真实签名配置，禁止入库）" >&2
  fail=1
fi

if [ -d "./material" ] || [ -d "./.hvigor" ] && [ -d "./material" ]; then
  echo "❌ 发现 DevEco material/ 目录（自动签名材料）" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  exit 1
fi
echo "✅ check-secrets: 未发现证书 / 根 build-profile.json5 / 已签名 HAP"
