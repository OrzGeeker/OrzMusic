#!/usr/bin/env bash
# 真机冒烟：自动从 Xcode Automatic Signing 目录找 profile → bundle → devicectl 安装。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

UDID=""; PROFILE="${IOS_DEVICE_PROFILE:-}"; IDENTITY="${IOS_DEVICE_IDENTITY:-}"
SHOT=""; WAIT=8; ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --udid) UDID="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --identity) IDENTITY="$2"; shift 2 ;;
    --screenshot) SHOT="$2"; shift 2 ;;
    --wait) WAIT="$2"; shift 2 ;;
    --launch-arg) ARGS+=("$2"); shift 2 ;;
    *) die "未知参数: $1" ;;
  esac
done
if [ -z "$UDID" ]; then
  UDID="$(python3 - <<'PY'
import json, subprocess, tempfile
p=tempfile.mktemp(suffix='.json')
subprocess.run(['xcrun','devicectl','list','devices','--json-output',p], check=True, capture_output=True)
d=json.load(open(p)); items=[]
for x in d['result']['devices']:
    hw=x.get('hardwareProperties') or {}; cp=x.get('connectionProperties') or {}
    if hw.get('reality')=='physical' and cp.get('pairingState')=='paired':
        items.append((hw.get('deviceType')=='iPhone', hw.get('marketingName',''), hw.get('udid')))
print((sorted(items, reverse=True) or [('', '', '')])[0][2])
PY
)"
fi
[ -n "$UDID" ] || die "没有已配对的 physical iPhone；用 --udid 指定"

if [ -z "$PROFILE" ]; then
  PROFILE="$(python3 - "$UDID" "$BUNDLE_ID" <<'PY'
import glob, os, plistlib, subprocess, sys, time
udid,bid=sys.argv[1:3]; best=None
for p in glob.glob(os.path.expanduser('~/Library/MobileDevice/Provisioning Profiles/*.mobileprovision')):
    try: d=plistlib.loads(subprocess.run(['security','cms','-D','-i',p],check=True,capture_output=True).stdout)
    except Exception: continue
    if d.get('ExpirationDate') and d['ExpirationDate'].timestamp() < time.time(): continue
    if udid not in (d.get('ProvisionedDevices') or []): continue
    team=(d.get('TeamIdentifier') or [''])[0]
    aid=(d.get('Entitlements') or {}).get('application-identifier','')
    if team and aid in (f'{team}.*',f'{team}.{bid}'):
        key=(d.get('ExpirationDate') or 0,p)
        if best is None or key>best[0]: best=(key,p)
print(best[1] if best else '')
PY
)"
fi
[ -n "$PROFILE" ] || die "找不到包含 $UDID 的有效 profile；先用 Xcode Automatic Signing 生成"
note "真机 $UDID / profile $(basename "$PROFILE")"
BUNDLE_ARGS=(--platform iOSDevice --config debug --profile "$PROFILE")
[ -n "$IDENTITY" ] && BUNDLE_ARGS+=(--identity "$IDENTITY")
"$APPLE_DIR/scripts/bundle.sh" "${BUNDLE_ARGS[@]}"
APP="$APPLE_DIR/.build/bundle/$APP_NAME.app"
xcrun devicectl device install app --device "$UDID" "$APP" >/dev/null
if [ ${#ARGS[@]} -gt 0 ]; then
  xcrun devicectl device process launch --terminate-existing --device "$UDID" "$BUNDLE_ID" -- "${ARGS[@]}" \
    || warn "launch 未返回 PID，继续截图"
else
  xcrun devicectl device process launch --terminate-existing --device "$UDID" "$BUNDLE_ID" \
    || warn "launch 未返回 PID，继续截图"
fi
sleep "$WAIT"
if [ -n "$SHOT" ]; then
  mkdir -p "$(dirname "$SHOT")"
  xcrun devicectl device capture screenshot --device "$UDID" --destination "$SHOT" >/dev/null
  ok "截图: $SHOT"
fi
ok "真机冒烟完成: $APP_NAME @ $UDID"
