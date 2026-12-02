#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/_common.sh"
note "swift test ($APP_NAME $VERSION)"
xcrun swift test

# 图标回归：Resources/AppIcon 是入库产物（scripts/make-icon.swift 生成），
# bundle.sh 负责拷贝 + Info.plist 声明。少了任何一个，装到设备上就是默认白图标。
note "检查应用图标"
ICON="$APPLE_DIR/Resources/AppIcon"
for name in AppIcon60x60@2x.png AppIcon60x60@3x.png AppIcon76x76@2x~ipad.png AppIcon83.5x83.5@2x~ipad.png AppIcon-1024.png AppIcon.icns; do
  [ -f "$ICON/$name" ] || { echo "缺少图标: Resources/AppIcon/$name" >&2; exit 1; }
done
grep -q 'CFBundleIcons' "$APPLE_DIR/scripts/bundle.sh" || { echo "bundle.sh 没有声明 CFBundleIcons" >&2; exit 1; }
ok "图标完整（iOS 8 个尺寸 + macOS icns）"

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
