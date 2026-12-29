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

note "校验 $IPA"
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" | tail -4

note "上传 $IPA"
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" | tail -6
