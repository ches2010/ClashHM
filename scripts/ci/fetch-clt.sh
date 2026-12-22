#!/usr/bin/env bash
# 获取 HarmonyOS Command Line Tools（Linux x64）并设置环境变量。
# 来源优先级：
#   1) vars.HARMONYOS_TOOLS_REPO + vars.HARMONYOS_TOOLS_TAG (+ secrets.HARMONYOS_TOOLS_TOKEN)  → gh release download
#   2) secrets.CLT_URL（可配 secrets.CLT_SHA256）
#   3) 仓库内 .ci/clt-url.txt（默认：华为官方 CDN 直链，linux-x64 26.0.1.450）
set -euo pipefail

OUT="${RUNNER_TOOL_CACHE:-$HOME/.cache}/harmonyos-tools"
mkdir -p "$OUT"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

source_kind=""
if [[ -n "${TOOLS_REPO:-}" && -n "${TOOLS_TAG:-}" ]]; then
  source_kind="release"
elif [[ -n "${CLT_URL:-}" ]]; then
  source_kind="secret-url"
elif [[ -f "$ROOT/.ci/clt-url.txt" ]]; then
  CLT_URL="$(tr -d '\r\n' < "$ROOT/.ci/clt-url.txt")"
  source_kind="repo-url"
fi

if [[ "$source_kind" == "release" ]]; then
  echo "[clt] source: gh release ${TOOLS_TAG} @ ${TOOLS_REPO}"
  gh release download "$TOOLS_TAG" -R "$TOOLS_REPO" -D "$TMP" \
    -p 'commandline-tools-linux-x64-*' -p 'SHA256*' || true
  if ls "$TMP"/*.zip.part-* >/dev/null 2>&1; then
    cat "$TMP"/*.zip.part-* > "$TMP/tools.zip"
  else
    z="$(ls "$TMP"/commandline-tools-linux-x64-*.zip 2>/dev/null | head -1 || true)"
    if [[ -z "$z" ]]; then
      echo "::error::${TOOLS_REPO}@${TOOLS_TAG} 中没有 commandline-tools-linux-x64-*.zip" >&2
      exit 1
    fi
    mv "$z" "$TMP/tools.zip"
  fi
  sha_file="$(ls "$TMP"/SHA256* 2>/dev/null | head -1 || true)"
  if [[ -z "${CLT_SHA256:-}" && -n "$sha_file" ]]; then
    CLT_SHA256="$(awk 'NF>=1{print $1; exit}' "$sha_file")"
  fi
elif [[ "$source_kind" == "secret-url" || "$source_kind" == "repo-url" ]]; then
  echo "[clt] source: $source_kind"
  curl -fsSL --retry 3 -o "$TMP/tools.zip" "$CLT_URL"
else
  echo "::error::未配置 Command Line Tools 来源：请设置 vars.HARMONYOS_TOOLS_REPO / vars.HARMONYOS_TOOLS_TAG / secrets.HARMONYOS_TOOLS_TOKEN，或 secrets.CLT_URL，或在 .ci/clt-url.txt 写入直链。详见 docs/ci.md" >&2
  exit 1
fi

echo "[clt] downloaded: $(ls -lh "$TMP/tools.zip" | awk '{print $5}')"
actual="$(sha256sum "$TMP/tools.zip" | awk '{print $1}')"
echo "[clt] sha256: $actual"

if [[ -n "${CLT_SHA256:-}" ]]; then
  if [[ "$actual" != "$CLT_SHA256" ]]; then
    echo "::error::CLT SHA256 不一致：期望 ${CLT_SHA256}，实际 ${actual}" >&2
    exit 1
  fi
  echo "[clt] SHA256 OK"
fi

unzip -q -o "$TMP/tools.zip" -d "$OUT"

SDK_DEFAULT="$(find "$OUT" -maxdepth 5 -type d -path '*/sdk/default' | head -1 || true)"
if [[ -n "$SDK_DEFAULT" ]]; then
  ROOT_DIR="$(dirname "$(dirname "$SDK_DEFAULT")")"
else
  HV="$(find "$OUT" -maxdepth 5 -type f -name 'hvigorw*' | head -1 || true)"
  if [[ -z "$HV" ]]; then
    echo "::error::解压后找不到 sdk/default 或 hvigorw，Command Line Tools 目录结构可能已变化" >&2
    find "$OUT" -maxdepth 3 | head -60 >&2
    exit 1
  fi
  ROOT_DIR="$(dirname "$(dirname "$HV")")"
fi

# zip 可能丢失可执行位
find "$ROOT_DIR" -type f \( -path '*/bin/*' -o -name '*.sh' \) -exec chmod +x {} + 2>/dev/null || true

{
  echo "HARMONYOS_TOOLS_HOME=$ROOT_DIR"
  echo "DEVECO_SDK_HOME=$ROOT_DIR/sdk"
} >> "$GITHUB_ENV"

{
  echo "$ROOT_DIR/hvigor/bin"
  echo "$ROOT_DIR/bin"
  echo "$ROOT_DIR/tools"
} >> "$GITHUB_PATH"

echo "[clt] ROOT=$ROOT_DIR"
ls "$ROOT_DIR" | head -20
