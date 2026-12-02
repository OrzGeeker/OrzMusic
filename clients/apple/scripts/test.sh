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
