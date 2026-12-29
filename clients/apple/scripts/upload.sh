#!/usr/bin/env bash
# 上传 .ipa 到 App Store Connect（APP-02）。
# 认证（App Store Connect API key，三个都必须）：
#   ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID
# 用法：
#   ./scripts/upload.sh                       # 传 archive.sh 导出的 .ipa
#   ./scripts/upload.sh path/to/OrzMusic.ipa
set -euo pipefail
source "$(dirname "$0")/_common.sh"
[ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] \
  || die "需要 ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID"
export API_PRIVATE_KEYS_DIR="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)"

IPA="${1:-$APPLE_DIR/.build/store/export/OrzMusic.ipa}"
[ -f "$IPA" ] || die "找不到 .ipa: $IPA"

# 校验 + 上传交给 EasyIndie/EasyRelease 的 apple-upload（CI 里是同名 composite action）。
ER="$(bash "$APPLE_DIR/scripts/easyrelease.sh")"
note "校验并上传 ${IPA}（EasyRelease apple-upload）"
env \
  EASYRELEASE_ARTIFACT="$IPA" \
  EASYRELEASE_PLATFORM="ios" \
  EASYRELEASE_ASC_KEY_ID="$ASC_KEY_ID" \
  EASYRELEASE_ASC_ISSUER_ID="$ASC_ISSUER_ID" \
  EASYRELEASE_ASC_KEY_P8="$(cat "$ASC_KEY_PATH")" \
  EASYRELEASE_VALIDATE="true" \
  EASYRELEASE_UPLOAD="true" \
  EASYRELEASE_OUTPUT_DIR="$APPLE_DIR/.build/store/easyrelease" \
  GITHUB_WORKSPACE="$APPLE_DIR" \
  bash "$ER/apple-upload/scripts/main.sh" | tail -8
