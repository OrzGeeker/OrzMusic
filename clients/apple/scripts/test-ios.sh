#!/usr/bin/env bash
# 在 iOS 模拟器运行时跑 OrzMusic 单测（SwiftPM 聚合 scheme）。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

DEVICE="${SIM_DEVICE:-iPhone 17}"
FILTER=""
while [ $# -gt 0 ]; do
  case "$1" in
    --device) DEVICE="$2"; shift 2 ;;
    --filter) FILTER="$2"; shift 2 ;;
    *) die "未知参数: $1" ;;
  esac
done

# 用 simctl 解析 UDID，避免同名设备多 runtime 时 xcodebuild 选错。
UDID="$(python3 - "$DEVICE" <<'PY'
import json, subprocess, sys
name = sys.argv[1]
data = json.loads(subprocess.run(['xcrun','simctl','list','devices','available','--json'], capture_output=True, check=True).stdout)
cands = []
for runtime, devices in data['devices'].items():
    for d in devices:
        if d.get('isAvailable', True) and (d.get('name') == name or name in d.get('name','')):
            cands.append((d.get('state') == 'Booted', d['udid']))
print((sorted(cands, reverse=True) or [('', '')])[0][1])
PY
)"
[ -n "$UDID" ] || die "找不到 iOS 模拟器: $DEVICE"

OUT="$APPLE_DIR/.build/ios-test"
rm -rf "$OUT/result.xcresult"
mkdir -p "$OUT"
ARGS=(test -scheme "OrzMusic-Package" -destination "id=$UDID"
      -derivedDataPath "$OUT/DerivedData" -resultBundlePath "$OUT/result.xcresult" -quiet)
[ -n "$FILTER" ] && ARGS+=(-only-testing "$FILTER")
note "xcodebuild test → $DEVICE ($UDID)"
xcrun xcodebuild "${ARGS[@]}"

SUMMARY="$(xcrun xcresulttool get test-results summary --path "$OUT/result.xcresult" --compact 2>/dev/null || true)"
PASSED="$(printf '%s' "$SUMMARY" | sed -n 's/.*"passedTests"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -1)"
FAILED="$(printf '%s' "$SUMMARY" | sed -n 's/.*"failedTests"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -1)"
ok "iOS 单测: ${PASSED:-?} 通过 / ${FAILED:-0} 失败"
[ "${FAILED:-0}" = 0 ]
