#!/usr/bin/env bash
# 交叉编译 mihomo 内核桥 → entry/libs/arm64-v8a/libclash.so（+ 头文件）
# 需要：OpenHarmony 版 Go（GOOS=openharmony）、OHOS NDK LLVM clang
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BRIDGE="$ROOT/native/bridge"
OUT="$ROOT/entry/libs/arm64-v8a"
PRE="$ROOT/entry/src/main/cpp/prebuilt/arm64-v8a"
TAGS="with_gvisor,with_quic,with_dhcp,with_wireguard,with_utls,with_ech"

if [ -z "${OHOS_GO_BIN:-}" ] || [ -z "${OHOS_CLANG:-}" ]; then
  echo "[build-core] 请先设置环境变量：" >&2
  echo "  OHOS_GO_BIN   指向 OpenHarmony 版 Go 的 bin 目录" >&2
  echo "  OHOS_CLANG   指向 aarch64-linux-ohos-clang" >&2
  echo "  （可选）MIHOMO_VERSION 覆盖 go.mod 中的 mihomo 版本" >&2
  exit 1
fi

export PATH="$OHOS_GO_BIN:$PATH"
export CGO_ENABLED=1
export GOOS=openharmony
export GOARCH=arm64
export CC="$OHOS_CLANG"

cd "$BRIDGE"
if [ -n "${MIHOMO_VERSION:-}" ]; then
  go get "github.com/metacubex/mihomo@${MIHOMO_VERSION}"
fi

mkdir -p "$OUT" "$PRE"
go build -buildmode=c-shared -trimpath -tags "$TAGS" -o "$OUT/libclash.so" .

# c-shared 会同时生成头文件，拷进 prebuilt 供 N-API 桥 include
if [ -f "$OUT/libclash.h" ]; then
  mv "$OUT/libclash.h" "$PRE/libclash.h"
fi

echo "[build-core] 完成：$OUT/libclash.so"
echo "[build-core] 头文件：$PRE/libclash.h"
( cd "$ROOT" && sha256sum entry/libs/arm64-v8a/libclash.so | tee docs/prebuilt.sha256 )
