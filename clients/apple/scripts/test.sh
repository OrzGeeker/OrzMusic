#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/_common.sh"
note "swift test ($APP_NAME $VERSION)"
xcrun swift test

# 图标回归（APP-03）：PNG 进 asset catalog（iOS 需要 Assets.car），icns 留给 macOS。
# bundle.sh 负责 actool 编译 + Info.plist 只声明 CFBundleIconName。
note "检查应用图标"
ICON="$APPLE_DIR/Resources/Assets.xcassets/AppIcon.appiconset"
MAC_ICON="$APPLE_DIR/Resources/AppIcon"
for name in AppIcon60x60@2x.png AppIcon60x60@3x.png AppIcon76x76@2x~ipad.png AppIcon83.5x83.5@2x~ipad.png AppIcon-1024.png; do
  [ -f "$ICON/$name" ] || { echo "缺少图标: Resources/Assets.xcassets/AppIcon.appiconset/$name" >&2; exit 1; }
done
[ -f "$ICON/Contents.json" ] || { echo "缺少 AppIcon.appiconset/Contents.json" >&2; exit 1; }
[ -f "$MAC_ICON/AppIcon.icns" ] || { echo "缺少图标: Resources/AppIcon/AppIcon.icns" >&2; exit 1; }
grep -q 'Assets.xcassets' "$APPLE_DIR/scripts/bundle.sh" || { echo "bundle.sh 没有编译 Assets.xcassets" >&2; exit 1; }
grep -q 'actool' "$APPLE_DIR/scripts/bundle.sh" || { echo "bundle.sh 没有调用 actool" >&2; exit 1; }
grep -q 'CFBundleIconName' "$APPLE_DIR/scripts/bundle.sh" || { echo "bundle.sh 没有声明 CFBundleIconName" >&2; exit 1; }
grep -q 'CFBundleIcons' "$APPLE_DIR/scripts/bundle.sh" && { echo "bundle.sh 不应再 declare CFBundleIcons（已改用 Assets.car）" >&2; exit 1; } || true
ok "图标完整（asset catalog + macOS icns）"

# 上架/分发必需的 Info.plist 字段与隐私清单（APP-04/05/06）。
# 这些是**打包时**生成的，源码里查不到，所以只能查 bundle.sh 与资源文件。
note "检查隐私清单与出口合规声明"
plutil -lint "$APPLE_DIR/Resources/PrivacyInfo.xcprivacy" >/dev/null \
  || { echo "Resources/PrivacyInfo.xcprivacy 不是合法 plist" >&2; exit 1; }
grep -q 'NSPrivacyAccessedAPICategoryUserDefaults' "$APPLE_DIR/Resources/PrivacyInfo.xcprivacy" \
  || { echo "隐私清单缺少 UserDefaults 的 required-reason 声明" >&2; exit 1; }
for key in ITSAppUsesNonExemptEncryption CFBundleDisplayName NSHumanReadableCopyright; do
  grep -q "<key>$key</key>" "$APPLE_DIR/scripts/bundle.sh" \
    || { echo "bundle.sh 的 Info.plist 缺少 $key" >&2; exit 1; }
done
grep -q 'PrivacyInfo.xcprivacy' "$APPLE_DIR/scripts/bundle.sh" \
  || { echo "bundle.sh 没有把 PrivacyInfo.xcprivacy 拷进 bundle" >&2; exit 1; }
ok "隐私清单 + 出口合规 + 显示名齐全"
