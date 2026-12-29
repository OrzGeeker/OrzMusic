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

# -allowProvisioningUpdates 总是带上：配置了 ASC API key 就用 API key 认证，
# 没配就走本机 Xcode 已登录的账号（自动创建/更新 App Store provisioning profile）。
AUTH=(-allowProvisioningUpdates)
if [ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ]; then
  export API_PRIVATE_KEYS_DIR="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)"
  AUTH+=(-authenticationKeyPath "$ASC_KEY_PATH" \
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

# 导出交给 EasyIndie/EasyRelease 的 apple-ios-export（自己生成 ExportOptions.plist；
# CI 里是同名 composite action@apple-v0.9.0）。本地只保留 xcodebuild archive。
EXPORT_DIR="$OUT/export"
rm -rf "$EXPORT_DIR"
ER="$(bash "$APPLE_DIR/scripts/easyrelease.sh")"
note "导出 app-store-connect（EasyRelease apple-ios-export）"
env \
  EASYRELEASE_ARCHIVE="$ARCHIVE" \
  EASYRELEASE_EXPORT_DIR="$EXPORT_DIR" \
  EASYRELEASE_METHOD="app-store-connect" \
  EASYRELEASE_TEAM_ID="2N62934Y28" \
  EASYRELEASE_SIGNING_STYLE="automatic" \
  EASYRELEASE_ASC_KEY_ID="${ASC_KEY_ID:-}" \
  EASYRELEASE_ASC_ISSUER_ID="${ASC_ISSUER_ID:-}" \
  EASYRELEASE_ASC_KEY_P8="$([ -n "${ASC_KEY_PATH:-}" ] && cat "$ASC_KEY_PATH" || true)" \
  EASYRELEASE_OUTPUT_DIR="$OUT/easyrelease" \
  GITHUB_WORKSPACE="$APPLE_DIR" \
  bash "$ER/apple-ios-export/scripts/main.sh" | tail -8
ls -la "$EXPORT_DIR"/*.ipa
