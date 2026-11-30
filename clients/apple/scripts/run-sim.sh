#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/_common.sh"
DEVICE="${SIM_DEVICE:-iPhone 18 Pro}"
while [ $# -gt 0 ]; do
  case "$1" in
    --device|--udid) DEVICE="$2"; shift 2 ;;
    *) die "未知参数: $1" ;;
  esac
done
UDID="$(python3 - "$DEVICE" <<'PY'
import json, subprocess, sys
name = sys.argv[1]
data = json.loads(subprocess.run(['xcrun','simctl','list','devices','available','--json'], capture_output=True, check=True).stdout)
items=[]
for rt, ds in data['devices'].items():
    for d in ds:
        if d.get('isAvailable', True) and (name in d.get('name','') or name == d['udid']):
            items.append((d.get('state')=='Booted', d['udid']))
print((sorted(items, reverse=True) or [('', '')])[0][1])
PY
)"
[ -n "$UDID" ] || die "找不到模拟器: $DEVICE"
"$APPLE_DIR/scripts/bundle.sh" --platform iOSSimulator --config debug
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true
xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APPLE_DIR/.build/bundle/$APP_NAME.app"
xcrun simctl launch "$UDID" "$BUNDLE_ID"
ok "已启动 $APP_NAME @ $UDID"
