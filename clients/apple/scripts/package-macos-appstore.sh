#!/usr/bin/env bash
# 构建 macOS bundle，并委托 EasyRelease `apple-mas-pkg` 生成 Mac App Store .pkg。
#
#   APPLE_DISTRIBUTION_IDENTITY="Apple Distribution: ..." \
#   APPLE_MAC_INSTALLER_IDENTITY="3rd Party Mac Developer Installer: ..." \
#   APPLE_MACOS_PROFILE=/path/to/OrzMusic-macos-appstore.provisionprofile \
#     ./scripts/package-macos-appstore.sh
#
# 输出：clients/apple/.build/appstore/OrzMusic-macos-<version>-appstore.pkg (+ .sha256)
set -euo pipefail
source "$(dirname "$0")/_common.sh"

IDENTITY="${APPLE_DISTRIBUTION_IDENTITY:-}"
INSTALLER_IDENTITY="${APPLE_MAC_INSTALLER_IDENTITY:-}"
PROFILE="${APPLE_MACOS_PROFILE:-}"
OUT="${APPLE_MACOS_OUT:-$APPLE_DIR/.build/appstore}"
ENTITLEMENTS="$APPLE_DIR/Config/OrzMusic-macOS.entitlements"

while [ $# -gt 0 ]; do
  case "$1" in
    --identity) IDENTITY="${2:?}"; shift 2 ;;
    --installer-identity) INSTALLER_IDENTITY="${2:?}"; shift 2 ;;
    --profile) PROFILE="${2:?}"; shift 2 ;;
    --out) OUT="${2:?}"; shift 2 ;;
    *) die "未知参数: $1" ;;
  esac
done

[ -n "$IDENTITY" ] || die "缺少 Apple Distribution 签名身份（--identity / APPLE_DISTRIBUTION_IDENTITY）"
[ -n "$INSTALLER_IDENTITY" ] || die "缺少 Mac Installer Distribution 签名身份（--installer-identity / APPLE_MAC_INSTALLER_IDENTITY）"
[ -f "$PROFILE" ] || die "缺少 Mac App Store profile: $PROFILE"
[ -f "$ENTITLEMENTS" ] || die "缺少 entitlements: $ENTITLEMENTS"
plutil -lint "$ENTITLEMENTS" >/dev/null
grep -q 'com.apple.security.app-sandbox' "$ENTITLEMENTS" || die "entitlements 缺少 app-sandbox"
grep -q 'com.apple.security.network.client' "$ENTITLEMENTS" || die "entitlements 缺少 network.client"

# 业务仓只负责构建 bundle；Profile 注入、签名、productbuild/productsign 由 EasyRelease 统一实现。
"$APPLE_DIR/scripts/bundle.sh" --platform macOS >/dev/null
APP="$APPLE_DIR/.build/bundle/$APP_NAME.app"
[ -x "$APP/Contents/MacOS/$APP_NAME" ] || die "找不到 macOS 可执行文件: $APP"

ER="$(bash "$APPLE_DIR/scripts/easyrelease.sh")"
PKG="$OUT/$APP_NAME-macos-$VERSION-appstore.pkg"
mkdir -p "$OUT"
EASYRELEASE_APP="$APP" \
EASYRELEASE_MAS_PROFILE="$PROFILE" \
EASYRELEASE_ENTITLEMENTS="$ENTITLEMENTS" \
EASYRELEASE_IDENTITY="$IDENTITY" \
EASYRELEASE_INSTALLER_IDENTITY="$INSTALLER_IDENTITY" \
EASYRELEASE_PKG_ID="$BUNDLE_ID.pkg" \
EASYRELEASE_VERSION="$VERSION" \
EASYRELEASE_OUTPUT="$PKG" \
EASYRELEASE_OUTPUT_DIR="$OUT/easyrelease" \
  bash "$ER/apple-mas-pkg/scripts/main.sh"

# 兼容既有调用方的产物位置/名称
test -s "$PKG"
test -s "$PKG.sha256"
ok "Mac App Store PKG: $PKG"
printf '%s\n' "$PKG"
