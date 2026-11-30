#!/usr/bin/env bash
# Apple 端跨端 conformance 手动门禁（不进入常规 CI：fixture 是外部音乐文件）。
#
# 用 Package.swift 锁定的 OrzAudioCore 版本的 macOS arm64 报告比对 Apple XCFramework：
#   - 23 个 full 格式（thx 在 pinned corpus 无 fixture，upstream 也是 skipped）
#   - 首 8192 帧 PCM 的 float / int16 SHA-256
#   - seek 后 1024 帧（MO3 跳过 seek，SID 用 0.001 checkpoint 容差）
#
# 用法：./scripts/conformance.sh [--format mod] [--refresh]
set -euo pipefail

APPLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="$APPLE_DIR"
CACHE="$APPLE_DIR/.tmp/orz-conformance"
# 版本从 Package.swift 的 binaryTarget URL 解析：升级 SDK 只需改一处，
# conformance 门禁自动跟着换，不会再出现「包锁了 A 版本、门禁比 B 版本」。
VERSION="$(sed -n 's|.*OrzAudioCore/releases/download/v\([0-9][0-9.]*\)/.*|\1|p' "$APPLE_DIR/Package.swift" | head -1)"
[[ -n "$VERSION" ]] || { echo "无法从 clients/apple/Package.swift 解析 OrzAudioCore 版本" >&2; exit 2; }
SHA_FILE="$CACHE/conformance-$VERSION.tar.gz.sha256"
FIXTURES="$CACHE/fixtures"
EXPECTED="$CACHE/expected"
FORMAT=""
REFRESH=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --format) FORMAT="${2:?--format 需要值}"; shift 2 ;;
    --refresh) REFRESH=1; shift ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$CACHE"

if [[ ! -f "$CACHE/conformance-$VERSION.tar.gz" || ! -d "$EXPECTED/macos-arm64" ]]; then
  echo "==> 下载 OrzAudioCore v$VERSION conformance 报告"
  curl -fL --retry 3 \
    "https://github.com/OrzGeeker/OrzAudioCore/releases/download/v$VERSION/conformance-$VERSION.tar.gz" \
    -o "$CACHE/conformance-$VERSION.tar.gz"
  curl -fL --retry 3 \
    "https://github.com/OrzGeeker/OrzAudioCore/releases/download/v$VERSION/conformance-$VERSION.tar.gz.sha256" \
    -o "$SHA_FILE"
  expected_hash="$(awk '{print $1}' "$SHA_FILE")"
  actual_hash="$(shasum -a 256 "$CACHE/conformance-$VERSION.tar.gz" | awk '{print $1}')"
  [[ "$expected_hash" == "$actual_hash" ]] || {
    echo "conformance tarball SHA-256 不匹配" >&2
    exit 1
  }
  rm -rf "$EXPECTED"
  mkdir -p "$EXPECTED"
  tar xzf "$CACHE/conformance-$VERSION.tar.gz" -C "$EXPECTED"
fi

if [[ ! -f "$CACHE/manifest.json" ]]; then
  echo "==> 下载 pinned conformance manifest"
  curl -fL --retry 3 \
    "https://raw.githubusercontent.com/OrzGeeker/OrzAudioCore/v$VERSION/Tests/conformance/manifest.json" \
    -o "$CACHE/manifest.json"
fi

echo "==> 准备 fixture（已缓存的会校验 SHA-256）"
python3 - "$CACHE/manifest.json" "$FIXTURES" "$FORMAT" "$REFRESH" <<'PY'
import hashlib
import json
import pathlib
import sys
import urllib.parse
import urllib.request

manifest_path, out_dir, only, refresh = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], sys.argv[4] == "1"
manifest = json.loads(pathlib.Path(manifest_path).read_text())
repo = manifest["corpus"]["repository"].replace("https://github.com/", "")
commit = manifest["corpus"]["commit"]
wanted = {x for x in only.split(",") if x}

for entry in manifest["formats"]:
    fmt = entry["format"]
    if wanted and fmt not in wanted:
        continue
    if not entry.get("path"):
        print(f"{fmt}: skipped (no fixture in pinned corpus)")
        continue
    relative = entry["path"]
    target = out_dir / fmt / pathlib.Path(relative).name
    target.parent.mkdir(parents=True, exist_ok=True)
    digest = hashlib.sha256(target.read_bytes()).hexdigest() if target.exists() and not refresh else ""
    if digest != entry["sha256"]:
        url = f"https://raw.githubusercontent.com/{repo}/{commit}/" + urllib.parse.quote(relative, safe="/")
        print(f"{fmt}: fetch")
        with urllib.request.urlopen(url, timeout=60) as response:
            target.write_bytes(response.read())
        digest = hashlib.sha256(target.read_bytes()).hexdigest()
    if digest != entry["sha256"]:
        raise SystemExit(f"{fmt}: sha256 mismatch ({digest})")
    print(f"{fmt}: ok")
PY

echo "==> 运行 Apple conformance（macOS arm64 XCFramework vs upstream macOS arm64 报告）"
cd "$APPLE_DIR"
if [[ -n "$FORMAT" ]]; then
  ORZ_CONFORMANCE_FIXTURES="$FIXTURES" \
  ORZ_CONFORMANCE_EXPECTED="$EXPECTED/macos-arm64" \
  ORZ_CONFORMANCE_FORMAT="$FORMAT" \
    xcrun swift test --filter ConformanceTests
else
  ORZ_CONFORMANCE_FIXTURES="$FIXTURES" \
  ORZ_CONFORMANCE_EXPECTED="$EXPECTED/macos-arm64" \
    xcrun swift test --filter ConformanceTests
fi
