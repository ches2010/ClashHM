#!/usr/bin/env bash
# 从公开的 OpenHarmony SDK 包里只提取 Linux NDK（编内核用，不需要华为账号）。
# 参考社区做法：边下载边解压，取到 NDK 成员后 tar 即停止读取。
set -euo pipefail

RELEASE="${OHOS_RELEASE:-7.0-Release}"
MEMBER="${OHOS_NDK_MEMBER:-ohos-sdk/linux/native-linux-x64-26.0.0.38-Beta.zip}"
BASE="${RUNNER_TOOL_CACHE:-$HOME/.cache}"
OUT="$BASE/ohos-ndk/$RELEASE"
URL="https://repo.huaweicloud.com/openharmony/os/$RELEASE/ohos-sdk-windows_linux-public.tar.gz"
CLANG_REL="native/llvm/bin/aarch64-unknown-linux-ohos-clang"

if [ -x "$OUT/$CLANG_REL" ]; then
  echo "[ndk] cache hit: $OUT"
else
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  echo "[ndk] download $URL (only member: $MEMBER)"
  set +o pipefail
  curl -fsSL "$URL" | tar -xzf - -C "$TMP" --occurrence=1 "$MEMBER" || true
  set -o pipefail
  if [ ! -f "$TMP/$MEMBER" ]; then
    echo "::error::SDK 包里找不到 $MEMBER，检查 OHOS_RELEASE / OHOS_NDK_MEMBER" >&2
    exit 1
  fi
  rm -rf "$OUT"
  mkdir -p "$OUT"
  unzip -q "$TMP/$MEMBER" -d "$OUT"
fi

if [ ! -x "$OUT/$CLANG_REL" ]; then
  echo "::error::解压后找不到 $OUT/$CLANG_REL" >&2
  ls "$OUT" | head -20 >&2
  exit 1
fi
chmod +x "$OUT"/native/llvm/bin/* 2>/dev/null || true

echo "OHOS_SDK=$OUT" >> "$GITHUB_ENV"
echo "[ndk] OHOS_SDK=$OUT"
"$OUT/$CLANG_REL" --version | head -1
