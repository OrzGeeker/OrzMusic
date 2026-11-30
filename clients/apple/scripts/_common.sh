#!/usr/bin/env bash
# OrzMusic Apple 客户端本地脚本基座。只依赖当前子工程，不 source EasyApple。
set -euo pipefail

APPLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$APPLE_DIR/../.." && pwd)"
cd "$APPLE_DIR"

APP_NAME="OrzMusic"
VERSION="$(sed -n 's/^version[[:space:]]*=[[:space:]]*//p' "$APPLE_DIR/version.properties" | tr -d '[:space:]' | head -1)"
[ -n "$VERSION" ] || { echo "version.properties 缺少 version=" >&2; exit 1; }
IFS=. read -r V_MAJOR V_MINOR V_PATCH <<< "$VERSION"
BUNDLE_VERSION="$((V_MAJOR * 10000 + V_MINOR * 100 + V_PATCH))"
BUNDLE_ID="$(sed -n 's/^[[:space:]]*bundle_id[[:space:]]*=[[:space:]]*//p' "$APPLE_DIR/bundle.properties" | tr -d '[:space:]' | head -1)"
BUNDLE_ID="${BUNDLE_ID:-com.jokerhub.orzmusic.apple}"

die() { printf '\033[1;31m[die ]\033[0m %s\n' "$*" >&2; exit 1; }
note() { printf '\033[1;34m[note]\033[0m %s\n' "$*"; }
ok() { printf '\033[1;32m[ ok ]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
