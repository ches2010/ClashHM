#!/usr/bin/env bash
# M1 占位脚本：交叉编译 mihomo → entry/libs/arm64-v8a/libclash.so
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/entry/libs/arm64-v8a"
SRC="$ROOT/native/bridge"

if [ -z "${OHOS_GO_BIN:-}" ] || [ -z "${OHOS_CLANG:-}" ]; then
  echo "[build-core] 请设置 OHOS_GO_BIN（OpenHarmony Go bin 目录）与 OHOS_CLANG（LLVM clang 路径）" >&2
  echo "[build-core] 例如：export OHOS_GO_BIN=/opt/ohos-go/bin OHOS_CLANG=/path/ohos-sdk/.../aarch64-linux-ohos-clang" >&2
  exit 1
fi

export PATH="$OHOS_GO_BIN:$PATH"
mkdir -p "$OUT"
cd "$SRC"

CGO_ENABLED=1 GOOS=openharmony GOARCH=arm64 CC="$OHOS_CLANG" \
  go build -buildmode=c-shared -trimpath \
  -tags "with_gvisor,with_quic,with_dhcp,with_wireguard,with_utls,with_ech" \
  -o "$OUT/libclash.so" ./bridge

echo "[build-core] done: $OUT/libclash.so"
