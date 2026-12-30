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

# Xcode 上架工程（APP-02）：project.yml 用现代写法（syncedFolder + 生成式 Info.plist），
# 并发默认与 Package.swift 对齐；归档/上传脚本齐全。
note "检查 Xcode 上架工程配置"
YML="$APPLE_DIR/project.yml"
[ -f "$YML" ] || { echo "缺少 project.yml" >&2; exit 1; }
grep -q 'type: syncedFolder' "$YML" || { echo "project.yml 未使用 syncedFolder（Xcode 16+ synchronized folders）" >&2; exit 1; }
grep -q 'GENERATE_INFOPLIST_FILE: YES' "$YML" || { echo "project.yml 未启用 GENERATE_INFOPLIST_FILE" >&2; exit 1; }
grep -q 'INFOPLIST_KEY_' "$YML" || { echo "project.yml 未使用 INFOPLIST_KEY_* 生成 Info.plist" >&2; exit 1; }
grep -q 'SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor' "$YML" || { echo "project.yml 未设 MainActor 默认隔离" >&2; exit 1; }
grep -q 'SWIFT_APPROACHABLE_CONCURRENCY: YES' "$YML" || { echo "project.yml 未设 approachable concurrency" >&2; exit 1; }
grep -q 'defaultIsolation(MainActor.self)' Package.swift || { echo "Package.swift 与 project.yml 的 MainActor 默认隔离不一致" >&2; exit 1; }
plutil -lint Config/Info.plist >/dev/null || { echo "Config/Info.plist 不是合法 plist" >&2; exit 1; }
# 导出/上传的 ExportOptions 与 altool 逻辑已下沉到 EasyIndie/EasyRelease：
# archive.sh / upload.sh 只做本地委托（scripts/easyrelease.sh 取固定 tag），CI 直接 uses action。
[ ! -e Config/ExportOptions.plist ] || { echo "Config/ExportOptions.plist 应由 EasyRelease 生成，不应再入库" >&2; exit 1; }
grep -q 'apple-ios-export' scripts/archive.sh || { echo "archive.sh 未委托 EasyRelease apple-ios-export" >&2; exit 1; }
grep -q 'apple-upload' scripts/upload.sh || { echo "upload.sh 未委托 EasyRelease apple-upload" >&2; exit 1; }
grep -q 'EASYRELEASE_REF:-apple-v' scripts/easyrelease.sh || { echo "easyrelease.sh 未 pin EasyRelease tag" >&2; exit 1; }
python3 -c "import json,sys; d=json.load(open('$APPLE_DIR/Config/profiles.json')); assert any(b['identifier']=='com.orzmusic.app' for b in d['bundles'])" \
  || { echo "Config/profiles.json 不合法或缺少 bundle id" >&2; exit 1; }
for s in scripts/gen-project.sh scripts/archive.sh scripts/upload.sh scripts/easyrelease.sh scripts/profiles.sh scripts/package-macos-appstore.sh; do
  [ -x "$APPLE_DIR/$s" ] || { echo "缺少可执行脚本: $s" >&2; exit 1; }
done
python3 -c "import json; d=json.load(open('$APPLE_DIR/Config/profiles.json')); b=[x for x in d['bundles'] if x['identifier']=='com.orzmusic.app'][0]; assert 'appstore' in b['profile_names'] and 'appstore' in b['file_names']" \
  || { echo "Config/profiles.json 缺少 macos appstore profile 配置" >&2; exit 1; }
[ -f "$APPLE_DIR/Config/OrzMusic-macOS.entitlements" ] || { echo "缺少 macOS App Store entitlements" >&2; exit 1; }
grep -q 'com.apple.security.app-sandbox' "$APPLE_DIR/Config/OrzMusic-macOS.entitlements" \
  || { echo "macOS entitlements 缺少 app-sandbox" >&2; exit 1; }
ok "Xcode 上架工程配置齐全"
