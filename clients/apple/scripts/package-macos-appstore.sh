#!/usr/bin/env bash
# 构建并签名 Mac App Store 分发的 macOS .pkg（APP-02）。
#
#   APPLE_DISTRIBUTION_IDENTITY="Apple Distribution: ..." \
#   APPLE_MAC_INSTALLER_IDENTITY="Mac Installer Distribution: ..." \
#   APPLE_MACOS_PROFILE=/path/to/OrzMusic-macos-appstore.provisionprofile \
#     ./scripts/package-macos-appstore.sh
#
# 输出：clients/apple/.build/appstore/OrzMusic-macos-<version>-appstore.pkg (+ .sha256)
# 需要：Apple Distribution / Mac Installer Distribution 证书、MAC_APP_STORE profile。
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

# 先用项目既有方式构建 macOS bundle（含 Info.plist、图标、隐私清单），再重签为 App Store 签名。
"$APPLE_DIR/scripts/bundle.sh" --platform macOS >/dev/null
APP="$APPLE_DIR/.build/bundle/$APP_NAME.app"
[ -x "$APP/Contents/MacOS/$APP_NAME" ] || die "找不到 macOS 可执行文件: $APP"

# Prov profile 必须对应当前 bundle id。
PROFILE_APPID="$(security cms -D -i "$PROFILE" 2>/dev/null | python3 -c 'import plistlib,sys; print(plistlib.loads(sys.stdin.buffer.read()).get("Entitlements", {}).get("com.apple.application-identifier", ""))' 2>/dev/null || true)"
case "$PROFILE_APPID" in
  *."$BUNDLE_ID") ;;
  *) die "profile 的 application-identifier=$PROFILE_APPID 与 bundle id=$BUNDLE_ID 不一致" ;;
esac

cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
chmod 0644 "$APP/Contents/embedded.provisionprofile"

note "签名 macOS App Store bundle ($APP_NAME $VERSION build $BUNDLE_VERSION)"
codesign --force --options runtime --timestamp \
  --entitlements "$ENTITLEMENTS" --sign "$IDENTITY" "$APP" >/dev/null
chmod -R a+rX "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" >/dev/null
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -q 'com.apple.security.app-sandbox' \
  || die "签名后缺少 app-sandbox entitlement"
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -q 'com.apple.security.network.client' \
  || die "签名后缺少 network.client entitlement"
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" | grep -qx "$VERSION" \
  || die "Info.plist 版本不是 $VERSION"
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist" | grep -qx "$BUNDLE_VERSION" \
  || die "Info.plist build 不是 $BUNDLE_VERSION"

mkdir -p "$OUT"
PKG="$OUT/$APP_NAME-macos-$VERSION-appstore.pkg"
UNSIGNED="$OUT/$APP_NAME-macos-$VERSION-appstore-unsigned.pkg"
rm -f "$PKG" "$PKG.sha256" "$UNSIGNED"

note "打包 Mac App Store PKG"
productbuild \
  --component "$APP" /Applications \
  --identifier "$BUNDLE_ID.pkg" \
  --version "$VERSION" \
  "$UNSIGNED"
productsign --timestamp --sign "$INSTALLER_IDENTITY" "$UNSIGNED" "$PKG"
rm -f "$UNSIGNED"
pkgutil --check-signature "$PKG" >/dev/null
( cd "$OUT" && shasum -a 256 "$(basename "$PKG")" > "$(basename "$PKG").sha256" )

ok "Mac App Store PKG: $PKG"
printf '%s\n' "$PKG"
