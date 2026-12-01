#!/usr/bin/env bash
# Vendor `Sources/OrzAudioCoreStream` from the pinned OrzAudioCore Apple artifact.
#
# The streaming wrapper ships as a source target inside
# OrzAudioCore-<ver>-apple-full.xcframework.zip; SwiftPM can't expose source from a
# binary target, so the client keeps a copy and this script keeps it in sync.
#
# Usage:
#   clients/apple/scripts/update-orz-audio-core-stream.sh           # vendor/update
#   clients/apple/scripts/update-orz-audio-core-stream.sh --check   # CI: fail if stale
set -euo pipefail

APPLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$APPLE_DIR/Sources/OrzAudioCoreStream"
MARKER="$DEST/.orz-sdk-version"
CACHE="$APPLE_DIR/.tmp/orz-audio-core-stream"
CHECK=0
[[ "${1:-}" == "--check" ]] && CHECK=1

VERSION="$(sed -n 's|.*OrzAudioCore/releases/download/v\([0-9][0-9.]*\)/.*|\1|p' "$APPLE_DIR/Package.swift" | head -1)"
[[ -n "$VERSION" ]] || { echo "无法从 clients/apple/Package.swift 解析 OrzAudioCore 版本" >&2; exit 2; }

REPO="https://github.com/OrzGeeker/OrzAudioCore/releases/download/v$VERSION"
ASSET="OrzAudioCore-$VERSION-apple-full.xcframework.zip"
mkdir -p "$CACHE"

if [[ ! -f "$CACHE/$ASSET" ]]; then
  echo "==> 下载 $ASSET"
  curl -fsSL --retry 3 "$REPO/$ASSET" -o "$CACHE/$ASSET"
  curl -fsSL --retry 3 "$REPO/$ASSET.sha256" -o "$CACHE/$ASSET.sha256"
  expected="$(awk '{print $1}' "$CACHE/$ASSET.sha256")"
  actual="$(shasum -a 256 "$CACHE/$ASSET" | awk '{print $1}')"
  [[ "$expected" == "$actual" ]] || { echo "校验失败:$ASSET" >&2; exit 1; }
fi

STAGE="$CACHE/extract-$VERSION"
rm -rf "$STAGE"
mkdir -p "$STAGE"
unzip -q "$CACHE/$ASSET" 'Sources/OrzAudioCoreStream/*' -d "$STAGE"
[[ -f "$STAGE/Sources/OrzAudioCoreStream/PCMStream.swift" ]] || {
  echo "$ASSET 里没有 Sources/OrzAudioCoreStream" >&2; exit 1;
}

if [[ $CHECK -eq 1 ]]; then
  stale=0
  [[ -f "$MARKER" && "$(cat "$MARKER")" == "$VERSION" ]] || stale=1
  # Compare every source file (the version marker lives only in DEST, so a
  # whole-directory diff would always report it).
  for file in "$STAGE/Sources/OrzAudioCoreStream"/*; do
    name="$(basename "$file")"
    cmp -s "$file" "$DEST/$name" || stale=1
  done
  for file in "$DEST"/*; do
    name="$(basename "$file")"
    [[ -f "$STAGE/Sources/OrzAudioCoreStream/$name" ]] || stale=1
  done
  if [[ $stale -eq 1 ]]; then
    echo "clients/apple/Sources/OrzAudioCoreStream 与锁定的 v$VERSION 不一致;" >&2
    echo "运行 clients/apple/scripts/update-orz-audio-core-stream.sh 更新" >&2
    exit 1
  fi
  echo "OrzAudioCoreStream 与 v$VERSION 一致"
  exit 0
fi

rm -rf "$DEST"
mkdir -p "$DEST"
cp -R "$STAGE/Sources/OrzAudioCoreStream/." "$DEST/"
printf '%s\n' "$VERSION" > "$MARKER"
# The wrapper's own doc comment references the module names; keep the marker out
# of the diff used by --check.
echo "==> 已从 v$VERSION 同步 Sources/OrzAudioCoreStream"
