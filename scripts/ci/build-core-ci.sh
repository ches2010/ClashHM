#!/usr/bin/env bash
# CI：交叉编译 mihomo 内核桥 → entry/libs/arm64-v8a/libclash.so
# 依赖：OHOS_SDK（scripts/ci/fetch-ohos-ndk.sh 设置）+ Go（.go-version）
# 说明：HarmonyOS 用 musl，stock Go 的 c-shared 库无法被 musl dlopen（golang/go#54805），
#       因此先给 Go 工具链打 .ci/patches/go-ohos-arm64.patch，再按 GOOS=linux + OHOS clang 链接。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

: "${OHOS_SDK:?OHOS_SDK 未设置，请先运行 scripts/ci/fetch-ohos-ndk.sh}"

LLVM="$OHOS_SDK/native/llvm/bin"
TRIPLE="aarch64-unknown-linux-ohos"
CC_BIN="$LLVM/$TRIPLE-clang"
if [ ! -x "$CC_BIN" ]; then
  echo "::error::找不到 $CC_BIN" >&2
  ls "$LLVM" | head -20 >&2 || true
  exit 1
fi

PATCH="$ROOT/.ci/patches/go-ohos-arm64.patch"

# 1) 给 Go 工具链打补丁（只改本地拷贝，不动系统 Go）
WANT_GO="$(tr -d '[:space:]' < "$ROOT/.go-version")"
export GOTOOLCHAIN="go${WANT_GO}"
GO_VERSION="$(go env GOVERSION)"
TOOLCHAIN="$ROOT/.toolchain/${GO_VERSION}-ohos-arm64"
STAMP="$TOOLCHAIN/.clashhm-patch"
if [ ! -f "$STAMP" ] || ! cmp -s "$PATCH" "$STAMP"; then
  echo "[core] patching ${GO_VERSION} -> $TOOLCHAIN"
  rm -rf "$TOOLCHAIN" "$TOOLCHAIN.tmp"
  mkdir -p "$ROOT/.toolchain"
  cp -R "$(go env GOROOT)" "$TOOLCHAIN.tmp"
  chmod -R u+w "$TOOLCHAIN.tmp"
  patch -s -p1 -d "$TOOLCHAIN.tmp" < "$PATCH"
  cp "$PATCH" "$TOOLCHAIN.tmp/.clashhm-patch"
  mv "$TOOLCHAIN.tmp" "$TOOLCHAIN"
fi
export GOROOT="$TOOLCHAIN"
export GOTOOLCHAIN=local
export PATH="$TOOLCHAIN/bin:$PATH"

# 2) 依赖
cd "$ROOT/native/bridge"
go mod tidy

# 3) 编译 c-shared
OUT="$ROOT/entry/libs/arm64-v8a"
mkdir -p "$OUT"
CGO_ENABLED=1 GOOS=linux GOARCH=arm64 \
  CC="$CC_BIN" \
  go build -buildmode=c-shared -tags "with_gvisor" -trimpath \
    -ldflags "-s -w -checklinkname=0 -extldflags=-Wl,-soname,libclash.so" \
    -o "$OUT/libclash.so" .

# 4) c-shared 头文件（留档；N-API 侧是手写 extern 声明）
if [ -f "$OUT/libclash.h" ]; then
  mkdir -p "$ROOT/entry/src/main/cpp/prebuilt/arm64-v8a"
  cp "$OUT/libclash.h" "$ROOT/entry/src/main/cpp/prebuilt/arm64-v8a/libclash.h"
  rm -f "$OUT/libclash.h"
fi

echo "[core] built: $OUT/libclash.so"
ls -lh "$OUT"
if command -v file >/dev/null 2>&1; then file "$OUT/libclash.so" || true; fi
"$LLVM/llvm-readelf" -h "$OUT/libclash.so" | grep -E 'Class|Machine' || true
