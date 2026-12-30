#!/usr/bin/env bash
# 本地取一份固定 tag 的 EasyRelease，供 archive.sh / upload.sh 复用它的
# apple-ios-export / apple-upload 脚本（CI 里直接 uses EasyIndie/EasyRelease/<action>@tag）。
# 输出仓库路径到 stdout。EASYRELEASE_REF 可覆盖 tag。
set -euo pipefail
source "$(dirname "$0")/_common.sh"

REF="${EASYRELEASE_REF:-apple-v0.10.0}"
DEST="$APPLE_DIR/.build/easyrelease"
if [ ! -d "$DEST/.git" ]; then
  command -v git >/dev/null || die "需要 git"
  mkdir -p "$APPLE_DIR/.build"
  rm -rf "$DEST"
  git clone --depth 1 --branch "$REF" https://github.com/EasyIndie/EasyRelease.git "$DEST" >/dev/null 2>&1 \
    || die "克隆 EasyRelease@$REF 失败（离线时可手动放进 ${DEST}）"
else
  CUR="$(git -C "$DEST" describe --tags --exact-match 2>/dev/null || true)"
  if [ "$CUR" != "$REF" ]; then
    git -C "$DEST" fetch --depth 1 origin "refs/tags/$REF:refs/tags/$REF" >/dev/null 2>&1 || true
    git -C "$DEST" checkout -q "$REF" 2>/dev/null || die "切换 EasyRelease 到 $REF 失败"
  fi
fi
echo "$DEST"
