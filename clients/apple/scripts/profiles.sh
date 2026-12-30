#!/usr/bin/env bash
# Provisioning profile 配置化管理（委托 EasyIndie/EasyRelease 的 apple-profiles）。
# 配置：Config/profiles.json
#   ./scripts/profiles.sh --dry-run      # 只校验配置并生成 plan manifest（不需要 Apple 凭据）
#   ./scripts/profiles.sh                # 用 ASC API key 幂等创建/复用 profile
# 凭据（真实运行）：ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID；sign SHA-1 取
#   security find-identity -v -p codesigning 里 Apple Distribution / Developer ID 的 SHA-1。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

ER="$(bash "$APPLE_DIR/scripts/easyrelease.sh")"
OUT="$APPLE_DIR/.build/profiles"
mkdir -p "$OUT"
# 默认 dry_run 不看 sign_sha1；真跑时要求提供（Developer ID 与 Apple Distribution 是两个不同 SHA-1，
# 用 APPLE_SIGN_SHA1 指定本次要用的证书）。
SIGN_SHA1="${APPLE_SIGN_SHA1:-}"
DIST="${APPLE_PROFILES_DISTRIBUTION:-ios,developer-id}"
if [ "$DRY" = 0 ]; then
  [ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] \
    || die "需要 ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID"
  [ -n "$SIGN_SHA1" ] || die "需要 APPLE_SIGN_SHA1（证书 SHA-1，见脚本头部注释）"
fi
env \
  EASYRELEASE_PROFILES_CONFIG="$APPLE_DIR/Config/profiles.json" \
  EASYRELEASE_PROFILES_DISTRIBUTION="$DIST" \
  EASYRELEASE_SIGN_SHA1="$SIGN_SHA1" \
  EASYRELEASE_ASC_KEY_ID="${ASC_KEY_ID:-}" \
  EASYRELEASE_ASC_ISSUER_ID="${ASC_ISSUER_ID:-}" \
  EASYRELEASE_ASC_KEY_P8="$([ -n "${ASC_KEY_PATH:-}" ] && cat "$ASC_KEY_PATH" || true)" \
  EASYRELEASE_PROFILES_OUT="$OUT" \
  EASYRELEASE_DRY_RUN="$([ "$DRY" = 1 ] && echo true || echo false)" \
  GITHUB_WORKSPACE="$APPLE_DIR" \
  python3 "$ER/apple-profiles/scripts/profiles.py"
