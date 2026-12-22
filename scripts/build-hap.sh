#!/usr/bin/env bash
# M0 占位：调用 hvigor 构建 HAP
set -euo pipefail

MODE="${1:-debug}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [ -z "${DEVECO_HOME:-}" ]; then
  echo "[build-hap] 请设置 DEVECO_HOME 指向 DevEco Studio 安装目录" >&2
  exit 1
fi

export PATH="$DEVECO_HOME/jbr/bin:$DEVECO_HOME/tools/hvigor/bin:$PATH"
node "$DEVECO_HOME/tools/hvigor/bin/hvigorw.js" --mode module \
  -p product=default -p module=entry@default -p buildMode="$MODE" \
  clean assembleHap --no-daemon

echo "[build-hap] 产物：entry/build/default/outputs/default/"
