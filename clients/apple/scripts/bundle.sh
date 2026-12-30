#!/usr/bin/env bash
# OrzMusic Apple 客户端打包：macOS / iOS 模拟器 / iOS 真机。
# 真机需要 Xcode Automatic Signing 生成的 profile（不入库）。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

PLATFORM="macOS"
CONFIG="release"
DEVICE_PROFILE=""
DEVICE_IDENTITY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --platform) PLATFORM="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --profile) DEVICE_PROFILE="$2"; shift 2 ;;
    --identity) DEVICE_IDENTITY="$2"; shift 2 ;;
    *) die "未知参数: $1" ;;
  esac
done

BUNDLE="$APPLE_DIR/.build/bundle/$APP_NAME.app"
case "$PLATFORM" in
  macOS)
    note "构建 macOS ($CONFIG)"
    xcrun swift build -c "$CONFIG"
    EXEC="$(xcrun swift build -c "$CONFIG" --show-bin-path)/$APP_NAME"
    ;;
  iOSSimulator|ios-simulator)
    SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
    # 模拟器二进制必须与宿主架构一致：arm64 Mac 用 arm64 模拟器，Intel runner 用 x86_64。
    case "$(uname -m)" in
      arm64)  SIM_TRIPLE="arm64-apple-ios-simulator" ;;
      x86_64) SIM_TRIPLE="x86_64-apple-ios-simulator" ;;
      *) die "不支持的模拟器宿主架构: $(uname -m)" ;;
    esac
    note "构建 iOS 模拟器 ($CONFIG, $SIM_TRIPLE)"
    xcrun swift build -c "$CONFIG" --triple "$SIM_TRIPLE" --sdk "$SDK"
    EXEC="$(xcrun swift build -c "$CONFIG" --triple "$SIM_TRIPLE" --sdk "$SDK" --show-bin-path)/$APP_NAME"
    ;;
  iOSDevice|ios-device)
    SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
    note "构建 iOS 真机 ($CONFIG)"
    xcrun swift build -c "$CONFIG" --triple arm64-apple-ios --sdk "$SDK"
    EXEC="$(xcrun swift build -c "$CONFIG" --triple arm64-apple-ios --sdk "$SDK" --show-bin-path)/$APP_NAME"
    ;;
  *) die "不支持: ${PLATFORM}（macOS / iOSSimulator / iOSDevice）" ;;
esac
[ -x "$EXEC" ] || die "找不到可执行文件: $EXEC"

rm -rf "$BUNDLE"
if [ "$PLATFORM" = "macOS" ]; then
  mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
  cp "$EXEC" "$BUNDLE/Contents/MacOS/$APP_NAME"
  INFO="$BUNDLE/Contents/Info.plist"
else
  mkdir -p "$BUNDLE"
  cp "$EXEC" "$BUNDLE/$APP_NAME"
  INFO="$BUNDLE/Info.plist"
fi

# 图标：
# - macOS：AppIcon.icns（Resources/AppIcon 由 scripts/make-icon.swift 生成并入库）
# - iOS：Resources/Assets.xcassets 由 actool 编译成 Assets.car（App Store 校验依赖它）
ICON_DIR="$APPLE_DIR/Resources/AppIcon"
if [ "$PLATFORM" = "macOS" ]; then
  [ -f "$ICON_DIR/AppIcon.icns" ] && cp "$ICON_DIR/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"
else
  case "$PLATFORM" in
    iOSSimulator|ios-simulator) ACTOOL_PLATFORM="iphonesimulator" ;;
    *)                          ACTOOL_PLATFORM="iphoneos" ;;
  esac
  ACTOOL_PLIST="$APPLE_DIR/.build/bundle/assetcatalog.plist"
  xcrun actool "$APPLE_DIR/Resources/Assets.xcassets" \
    --compile "$BUNDLE" \
    --platform "$ACTOOL_PLATFORM" \
    --minimum-deployment-target 26.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$ACTOOL_PLIST" \
    --output-format human-readable-text --warnings --errors >/dev/null
  [ -f "$BUNDLE/Assets.car" ] || die "actool 没有生成 Assets.car"
fi

# 隐私清单：App Store 上传时会校验（required-reason API），
# 放在 bundle 根（iOS）/ Contents/Resources（macOS）。
PRIVACY="$APPLE_DIR/Resources/PrivacyInfo.xcprivacy"
if [ -f "$PRIVACY" ]; then
  if [ "$PLATFORM" = "macOS" ]; then
    cp "$PRIVACY" "$BUNDLE/Contents/Resources/PrivacyInfo.xcprivacy"
  else
    cp "$PRIVACY" "$BUNDLE/PrivacyInfo.xcprivacy"
  fi
fi

{
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
<key>CFBundleName</key><string>$APP_NAME</string>
<key>CFBundleExecutable</key><string>$APP_NAME</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUNDLE_VERSION</string>
<key>CFBundleDisplayName</key><string>$APP_NAME</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Joker Hub. GPL-3.0-or-later.</string>
<!-- 只用系统网络栈（TLS），没有自研加密：声明后每次上传不用回答出口合规问卷。 -->
<key>ITSAppUsesNonExemptEncryption</key><false/>
PLIST
  if [ "$PLATFORM" = "macOS" ]; then
    cat <<PLIST
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSApplicationCategoryType</key><string>public.app-category.music</string>
PLIST
  else
    cat <<PLIST
<key>MinimumOSVersion</key><string>26.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
<key>CFBundleIconName</key><string>AppIcon</string>
<key>UILaunchScreen</key><dict/>
<key>UIBackgroundModes</key><array><string>audio</string></array>
PLIST
  fi
  cat <<PLIST
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
} > "$INFO"
plutil -lint "$INFO" >/dev/null || die "Info.plist 无效"

if [ "$PLATFORM" = "iOSDevice" ] || [ "$PLATFORM" = "ios-device" ]; then
  [ -n "$DEVICE_PROFILE" ] && [ -f "$DEVICE_PROFILE" ] \
    || die "iOSDevice 需要 --profile <mobileprovision>（不要提交到仓库）"
  if [ -z "$DEVICE_IDENTITY" ]; then
    DEVICE_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
      | sed -n 's/^[[:space:]]*[0-9]*) [A-F0-9]* "\(Apple Development:.*\)"/\1/p' | head -1)"
  fi
  [ -n "$DEVICE_IDENTITY" ] || die "找不到 Apple Development 签名身份"
  cp "$DEVICE_PROFILE" "$BUNDLE/embedded.mobileprovision"
  ENT="$APPLE_DIR/.build/bundle/entitlements.plist"
  python3 - "$DEVICE_PROFILE" "$BUNDLE_ID" "$ENT" <<'PY'
import plistlib, subprocess, sys
profile, bundle_id, output = sys.argv[1:4]
data = plistlib.loads(subprocess.run(["security","cms","-D","-i",profile], check=True, capture_output=True).stdout)
team = data["TeamIdentifier"][0]
ents = dict(data.get("Entitlements") or {})
ents["application-identifier"] = f"{team}.{bundle_id}"
if "keychain-access-groups" in ents:
    ents["keychain-access-groups"] = [f"{team}.{bundle_id}"]
with open(output, "wb") as f: plistlib.dump(ents, f)
PY
  note "签名真机（$(basename "$DEVICE_PROFILE")）"
  codesign --force --sign "$DEVICE_IDENTITY" --entitlements "$ENT" \
    --timestamp=none --generate-entitlement-der "$BUNDLE" >/dev/null 2>&1 \
    || die "codesign 失败"
  codesign --verify --deep --strict "$BUNDLE" >/dev/null 2>&1 || die "codesign 验证失败"
else
  codesign --force --sign - "$BUNDLE" >/dev/null 2>&1 || die "ad-hoc codesign 失败"
fi

ok "打包完成: $BUNDLE"
