#!/usr/bin/env bash
#
# 快速切歌压测门禁（模拟器）。
#
# 背景：2026-12-03 真机反馈「OGG 播放中快速切换音乐必崩」。根因是
# `NativePCMPlayer.handleSpectrumTap` 把 `AVAudioPCMBuffer.floatChannelData`
# 的指针带进了异步队列 —— buffer 内存只在回调期间有效，切歌后立刻复用，
# 队列里读就是 use-after-free（SIGSEGV + pointer authentication failure）。
#
# 单测很难覆盖这类"指针活过回调"的错，所以这里直接跑真实链路：
#   构建 → 装模拟器 → 遍历 23 个格式各取一首、每首只播 250ms 快速切换
#   → 断言进程没崩、并且打印了 `OrzStressSwitch done`。
#
# 用法:
#   ./scripts/test-ios-stress.sh                 # 默认 3 轮（≈66 次快速切歌）
#   ./scripts/test-ios-stress.sh --rounds 5
#   ./scripts/test-ios-stress.sh --device "iPhone 17"
#
set -uo pipefail
source "$(dirname "$0")/_common.sh"

ROUNDS=3
DEVICE_NAME="${ORZ_STRESS_DEVICE:-iPhone 17}"
TIMEOUT=420

while [ $# -gt 0 ]; do
  case "$1" in
    --rounds) shift; ROUNDS="${1:-3}" ;;
    --device) shift; DEVICE_NAME="${1:-}" ;;
    --timeout) shift; TIMEOUT="${1:-420}" ;;
    -h|--help) sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "未知参数: $1" ;;
  esac
  shift
done

command -v xcrun >/dev/null || die "缺少 xcrun（需要 Xcode 命令行工具）"
BUNDLE="$APPLE_DIR/.build/bundle/OrzMusic.app"

LOG="$(mktemp -t orz-ios-stress)"
trap 'rm -f "$LOG"' EXIT

note "构建 iOS 模拟器包"
"$APPLE_DIR/scripts/bundle.sh" --platform iOSSimulator --config debug >/dev/null || die "bundle.sh 失败"

UDID="${ORZ_STRESS_UDID:-}"
if [ -z "$UDID" ]; then
  UDID="$(xcrun simctl list devices available | grep -F "$DEVICE_NAME (" | head -1 | sed -n 's/.*(\([0-9A-F-]\{36\}\)).*/\1/p')"
fi
[ -n "$UDID" ] || die "找不到模拟器: $DEVICE_NAME"

note "启动模拟器 $DEVICE_NAME ($UDID)"

# CoreSimulator 在 CI 上偶发 `(ipc/mig) server died`，安装会直接失败。
# 装不上就重启一次该模拟器再试，最多 3 次 —— 这是环境抖动，不该让门禁变红。
install_with_retry() {
  local attempt=1
  while [ "$attempt" -le 3 ]; do
    xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
    xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true
    if xcrun simctl install "$UDID" "$BUNDLE" 2>/tmp/orz-ios-stress-install.log; then
      return 0
    fi
    warn "第 $attempt 次安装失败：$(tail -2 /tmp/orz-ios-stress-install.log | tr '\n' ' ')"
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    sleep 5
    attempt=$((attempt + 1))
  done
  return 1
}

xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
install_with_retry || die "安装失败（重试 3 次仍失败）"

note "压测：$ROUNDS 轮 × 23 格式（每首 250ms 快速切换）"

# 默认用**本地假后端**打 `keygenmusic/` 子模块里的真实曲目：
#   - 真曲目才会走真实解码路径（合成音频覆盖不到 tap / 解码器）
#   - 不打生产，CI 不会因为网络抖动而超时（2026-12-03 就这么红过）
# 想打别的后端：ORZ_STRESS_SERVER=https://... ./scripts/test-ios-stress.sh
SERVER="${ORZ_STRESS_SERVER:-}"
STUB_PID=""
if [ -z "$SERVER" ]; then
  LIBRARY_ROOT="${ORZ_STRESS_LIBRARY:-$REPO_ROOT/keygenmusic}"
  [ -d "$LIBRARY_ROOT" ] || die "找不到曲库 ${LIBRARY_ROOT}（子模块没初始化？跑 git submodule update --init）"
  PORT="${ORZ_STRESS_PORT:-8097}"
  python3 "$APPLE_DIR/scripts/stub-api.py" --root "$LIBRARY_ROOT" --port "$PORT" >/tmp/orz-ios-stress-stub.log 2>&1 &
  STUB_PID=$!
  trap 'rm -f "$LOG"; [ -n "${STUB_PID:-}" ] && kill "$STUB_PID" 2>/dev/null' EXIT
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    curl -sf "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && break
    sleep 0.3
  done
  SERVER="http://127.0.0.1:$PORT"
  note "本地假后端就绪：${SERVER}（曲库 ${LIBRARY_ROOT}）"
fi

xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" orzmusic.serverURL "$SERVER"

( xcrun simctl launch --console-pty "$UDID" "$BUNDLE_ID" \
    -OrzStressSwitch -OrzStressSwitchRounds "$ROUNDS" >"$LOG" 2>&1 & ) || die "启动失败"

deadline=$(( $(date +%s) + TIMEOUT ))
status=""
while [ "$(date +%s)" -lt "$deadline" ]; do
  if grep -qa "OrzStressSwitch done" "$LOG"; then status="done"; break; fi
  if grep -qaE "SIGSEGV|EXC_BAD_ACCESS|Fatal error" "$LOG"; then status="crash"; break; fi
  sleep 3
done

# 解析日志时不要让 `set -e` 因为 grep 没匹配到就静默退出（CI 上就踩过：
# 只看到 note 之后直接 exit 1，没有任何错误信息）。
probes="$(grep -aoE "OrzStressSwitch probes=[0-9]+" "$LOG" 2>/dev/null | tail -1 | cut -d= -f2 || true)"
done_lines="$(grep -ac "OrzStressSwitch round=" "$LOG" 2>/dev/null || true)"
: "${probes:=0}"
: "${done_lines:=0}"

xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true

case "$status" in
  done)
    if [ "${probes:-0}" -lt 10 ]; then
      die "只取到 ${probes:-0} 个格式的探针（<10），压测没有真正跑起来；检查后端 $SERVER"
    fi
    ok "快速切歌压测通过：$ROUNDS 轮 × $probes 格式，${done_lines} 次切换，无崩溃"
    ;;
  crash)
    grep -aE "SIGSEGV|EXC_BAD_ACCESS|Fatal error" -A3 "$LOG" | head -20 >&2
    die "压测中崩溃"
    ;;
  exited)
    tail -30 "$LOG" >&2
    die "压测进程提前退出（未打印完成标记）"
    ;;
  *)
    warn "日志尾部："
    tail -40 "$LOG" >&2 || true
    die "压测超时（${TIMEOUT}s）：既没有完成标记也没有崩溃"
    ;;
esac
