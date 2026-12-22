#!/usr/bin/env bash
# 用 HarmonyOS Command Line Tools 构建未签名 HAP。
# 用法：build-hap.sh [debug|release]
set -euo pipefail

MODE="${1:-debug}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

if [[ -z "${HARMONYOS_TOOLS_HOME:-}" ]]; then
  echo "::error::HARMONYOS_TOOLS_HOME 未设置，请先执行 scripts/ci/fetch-clt.sh" >&2
  exit 1
fi

# 1) ohpm 依赖（无依赖时这一步没什么可做）
OHPM=""
if [[ -x "$HARMONYOS_TOOLS_HOME/bin/ohpm" ]]; then
  OHPM="$HARMONYOS_TOOLS_HOME/bin/ohpm"
elif command -v ohpm >/dev/null 2>&1; then
  OHPM="$(command -v ohpm)"
fi
if [[ -n "$OHPM" ]]; then
  echo "[build-hap] ohpm: $OHPM"
  "$OHPM" install --all || echo "::warning::ohpm install 返回非 0，继续尝试构建"
else
  echo "[build-hap] 未找到 ohpm，跳过依赖安装"
fi

# 2) hvigorw
HV="$HARMONYOS_TOOLS_HOME/hvigor/bin/hvigorw"
if [[ ! -f "$HV" ]]; then
  HV="$(find "$HARMONYOS_TOOLS_HOME" -maxdepth 5 -type f -name 'hvigorw' | head -1 || true)"
fi
if [[ -z "$HV" || ! -f "$HV" ]]; then
  echo "::error::找不到 hvigorw（Command Line Tools 目录结构变化？）" >&2
  find "$HARMONYOS_TOOLS_HOME" -maxdepth 4 -type f -name 'hvigorw*' >&2 || true
  exit 1
fi
chmod +x "$HV" || true
echo "[build-hap] hvigorw: $HV"

# 3) 构建
"$HV" assembleHap -p product=default -p module=entry@default -p buildMode="$MODE" --no-daemon

echo "[build-hap] outputs:"
ls -l entry/build/default/outputs/default/ 2>/dev/null || true
