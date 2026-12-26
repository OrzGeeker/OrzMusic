#!/usr/bin/env bash
# iOS 归档 + 导出可上传的 .ipa（APP-02）。
#
#   ./scripts/archive.sh                 # archive + export
#   ./scripts/archive.sh --archive-only  # 只归档
#
# 认证（可选，CI 用）：App Store Connect API key 三个环境变量
#   ASC_KEY_PATH   AuthKey_<KEY_ID>.p8 路径
#   ASC_KEY_ID     Key ID
#   ASC_ISSUER_ID  Issuer ID
# 配了会带 -allowProvisioningUpdates + API key（Xcode 自动创建 Distribution 证书与 profile）；
# 没配就走本机 Xcode 已登录的账号（需要 Apple Distribution 证书 + App Store profile）。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

ARCHIVE_ONLY=0
[ "${1:-}" = "--archive-only" ] && ARCHIVE_ONLY=1

"$APPLE_DIR/scripts/gen-project.sh" >/dev/null

OUT="$APPLE_DIR/.build/store"
ARCHIVE="$OUT/$APP_NAME.xcarchive"
rm -rf "$ARCHIVE"; mkdir -p "$OUT"

AUTH=()
if [ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ]; then
  export API_PRIVATE_KEYS_DIR="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)"
  AUTH=(-allowProvisioningUpdates \
        -authenticationKeyPath "$ASC_KEY_PATH" \
        -authenticationKeyID "$ASC_KEY_ID" \
        -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

note "归档 $APP_NAME $VERSION (build $BUNDLE_VERSION)"
xcodebuild archive \
  -project "$APPLE_DIR/OrzMusic.xcodeproj" \
  -scheme OrzMusicApp \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  "${AUTH[@]}" \
  | tail -6

[ "$ARCHIVE_ONLY" = 1 ] && { echo "归档产物: $ARCHIVE"; exit 0; }

EXPORT_DIR="$OUT/export"
rm -rf "$EXPORT_DIR"
note "导出 app-store-connect"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$APPLE_DIR/Config/ExportOptions.plist" \
  -exportPath "$EXPORT_DIR" \
  "${AUTH[@]}" \
  | tail -6
ls -la "$EXPORT_DIR"/*.ipa
