#!/usr/bin/env bash
# 用 Google Play Developer API（经 fastlane supply）上传 AAB 到 Play Console 测试轨道。
#
# 用法：
#   ./scripts/upload-play.sh <path/to/app.aab> [--track internal] [--status completed] [extra fastlane args...]
#
# 凭据默认读取（统一在 ~/Downloads/Credentials 管理，不入库）：
#   ~/Downloads/Credentials/Projects/OrzMusic/GooglePlay/play-service-account.json
# 可用 ORZ_PLAY_JSON_KEY 覆盖。
set -euo pipefail
source "$(dirname "$0")/_common.sh" 2>/dev/null || true
APPLE_DIR=""
CLIENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY="${ORZ_PLAY_JSON_KEY:-$HOME/Downloads/Credentials/Projects/OrzMusic/GooglePlay/play-service-account.json}"
PACKAGE="com.orzmusic.app"
TRACK="internal"
STATUS="completed"
AAB=""

while [ $# -gt 0 ]; do
  case "$1" in
    --track) TRACK="${2:?}"; shift 2 ;;
    --status) STATUS="${2:?}"; shift 2 ;;
    --key) KEY="${2:?}"; shift 2 ;;
    -h|--help) sed -n '1,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) if [ -z "$AAB" ]; then AAB="$1"; else echo "未知参数: $1" >&2; exit 2; fi; shift ;;
  esac
done

[ -f "$AAB" ] || { echo "找不到 AAB: ${AAB:-<empty>}" >&2; exit 1; }
[ -f "$KEY" ] || { echo "找不到 Play 服务账号 JSON: $KEY" >&2; exit 1; }
command -v fastlane >/dev/null || { echo "需要 fastlane（brew install fastlane）" >&2; exit 1; }

fastlane supply run \
  --package_name "$PACKAGE" \
  --json_key "$KEY" \
  --aab "$AAB" \
  --track "$TRACK" \
  --release_status "$STATUS" \
  --skip_upload_metadata true \
  --skip_upload_images true \
  --skip_upload_screenshots true \
  --skip_upload_apk true
