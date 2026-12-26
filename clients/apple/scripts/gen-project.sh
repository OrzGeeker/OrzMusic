#!/usr/bin/env bash
# 从 version.properties 注入版本号并生成 OrzMusic.xcodeproj（APP-02）。
# 生成物不入库（见 .gitignore），需要时跑一次即可。
set -euo pipefail
source "$(dirname "$0")/_common.sh"
command -v xcodegen >/dev/null || die "需要 xcodegen（brew install xcodegen）"
export APPLE_VERSION="$VERSION"
export APPLE_BUILD="$BUNDLE_VERSION"
cd "$APPLE_DIR"
xcodegen generate --spec project.yml
echo "已生成 ${APPLE_DIR}/OrzMusic.xcodeproj (version ${APPLE_VERSION}, build ${APPLE_BUILD})"
