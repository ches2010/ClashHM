#!/usr/bin/env bash
# 获取 HarmonyOS Command Line Tools（Linux x64）并设置环境变量。
# 来源优先级：
#   1) vars.HARMONYOS_TOOLS_REPO + vars.HARMONYOS_TOOLS_TAG + secrets.HARMONYOS_TOOLS_TOKEN（gh release download）
#   2) secrets.CLT_URL（直链 zip，可配 secrets.CLT_SHA256 校验）
set -euo pipefail

OUT="${RUNNER_TOOL_CACHE:-$HOME/.cache}/harmonyos-tools"
mkdir -p "$OUT"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [[ -n "${TOOLS_REPO:-}" && -n "${TOOLS_TAG:-}" ]]; then
  echo "[clt] gh release download ${TOOLS_TAG} @ ${TOOLS_REPO}"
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
elif [[ -n "${CLT_URL:-}" ]]; then
  echo "[clt] curl ${CLT_URL}"
  curl -fsSL --retry 3 -o "$TMP/tools.zip" "$CLT_URL"
else
  echo "::error::未配置 Command Line Tools 来源：请设置 vars.HARMONYOS_TOOLS_REPO / vars.HARMONYOS_TOOLS_TAG / secrets.HARMONYOS_TOOLS_TOKEN，或 secrets.CLT_URL。详见 docs/ci.md" >&2
  exit 1
fi

if [[ -n "${CLT_SHA256:-}" ]]; then
  actual="$(sha256sum "$TMP/tools.zip" | awk '{print $1}')"
  if [[ "$actual" != "$CLT_SHA256" ]]; then
    echo "::error::CLT SHA256 不一致：期望 ${CLT_SHA256}，实际 ${actual}" >&2
    exit 1
  fi
  echo "[clt] SHA256 OK"
else
  echo "::warning::未提供 CLT SHA256，跳过校验"
fi

unzip -q -o "$TMP/tools.zip" -d "$OUT"

SDK_DEFAULT="$(find "$OUT" -maxdepth 5 -type d -path '*/sdk/default' | head -1 || true)"
if [[ -n "$SDK_DEFAULT" ]]; then
  ROOT="$(dirname "$(dirname "$SDK_DEFAULT")")"
else
  HV="$(find "$OUT" -maxdepth 5 -type f -name 'hvigorw*' | head -1 || true)"
  if [[ -z "$HV" ]]; then
    echo "::error::解压后找不到 sdk/default 或 hvigorw，Command Line Tools 目录结构可能已变化" >&2
    find "$OUT" -maxdepth 3 | head -60 >&2
    exit 1
  fi
  ROOT="$(dirname "$(dirname "$HV")")"
fi

# zip 可能丢失可执行位
find "$ROOT" -type f \( -path '*/bin/*' -o -name '*.sh' \) -exec chmod +x {} + 2>/dev/null || true

{
  echo "HARMONYOS_TOOLS_HOME=$ROOT"
  echo "DEVECO_SDK_HOME=$ROOT/sdk"
} >> "$GITHUB_ENV"

{
  echo "$ROOT/hvigor/bin"
  echo "$ROOT/bin"
  echo "$ROOT/tools"
} >> "$GITHUB_PATH"

echo "[clt] ROOT=$ROOT"
ls "$ROOT" | head -20
