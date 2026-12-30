#!/usr/bin/env bash
# 上传 AAB 到 Google Play 测试轨道（委托 EasyRelease play-publish）。
#
# 用法：
#   ./scripts/upload-play.sh <path/to/app.aab> [--track internal] [--status completed]
#                            [--notes <text>] [--notes-file <path>] [--language zh-CN]
#
# 凭据默认读取（统一在 ~/Downloads/Credentials 管理，不入库）：
#   ~/Downloads/Credentials/Projects/OrzMusic/GooglePlay/play-service-account.json
# 可用 ORZ_PLAY_JSON_KEY 覆盖。
set -euo pipefail
CLIENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY="${ORZ_PLAY_JSON_KEY:-$HOME/Downloads/Credentials/Projects/OrzMusic/GooglePlay/play-service-account.json}"
PACKAGE="com.orzmusic.app"
TRACK="internal"
STATUS="completed"
NOTES=""
NOTES_FILE=""
LANG_CODE="en-US"
AAB=""
EASYRELEASE_TAG="${EASYRELEASE_TAG:-android-v0.6.0}"
CACHE="${EASYRELEASE_CACHE:-$CLIENT_DIR/.tmp/easyrelease/$EASYRELEASE_TAG}"
ER="${EASYRELEASE_DIR:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --track) TRACK="${2:?}"; shift 2 ;;
    --status) STATUS="${2:?}"; shift 2 ;;
    --notes) NOTES="${2:?}"; shift 2 ;;
    --notes-file) NOTES_FILE="${2:?}"; shift 2 ;;
    --language) LANG_CODE="${2:?}"; shift 2 ;;
    --key) KEY="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) if [ -z "$AAB" ]; then AAB="$1"; else echo "未知参数: $1" >&2; exit 2; fi; shift ;;
  esac
done
[ -f "$AAB" ] || { echo "找不到 AAB: ${AAB:-<empty>}" >&2; exit 1; }
[ -f "$KEY" ] || { echo "找不到 Play 服务账号 JSON: $KEY" >&2; exit 1; }
if [ -z "$ER" ]; then
  ER="$CACHE"
  if [ ! -f "$ER/play-publish/scripts/main.sh" ]; then
    mkdir -p "$(dirname "$ER")"
    rm -rf "$ER"
    git clone --quiet --depth 1 --branch "$EASYRELEASE_TAG" https://github.com/EasyIndie/EasyRelease.git "$ER" >&2
  fi
fi
[ -n "$NOTES" ] || [ -z "$NOTES_FILE" ] || NOTES="$(cat "$NOTES_FILE")"
EASYRELEASE_PACKAGE_NAME="$PACKAGE" \
EASYRELEASE_AAB="$AAB" \
EASYRELEASE_TRACK="$TRACK" \
EASYRELEASE_RELEASE_STATUS="$STATUS" \
EASYRELEASE_RELEASE_NOTES="$NOTES" \
EASYRELEASE_RELEASE_NOTES_LANGUAGE="$LANG_CODE" \
EASYRELEASE_PLAY_SERVICE_ACCOUNT_JSON="$(cat "$KEY")" \
EASYRELEASE_OUTPUT_DIR="${EASYRELEASE_OUTPUT_DIR:-$CLIENT_DIR/.tmp/easyrelease/out}" \
  bash "$ER/play-publish/scripts/main.sh"
