#!/usr/bin/env bash
#
# ci-changed-scope.sh 的行为测试。
#
# 这个脚本决定「CI 跳过哪些重活」,判错两个方向都有代价:
#   - 误判成"什么都没变" → 该跑的没跑,坏提交可能合进 main;
#   - 误判成"全都变了"   → 只是慢,不影响正确性。
# 所以测试重点是**前者**:文档-only 必须是 false,任何代码/资源改动必须是 true。
#
# 关键:测试自己造一个临时 git 仓库(CI_SCOPE_REPO),**不引用本仓库的历史**。
# 之前用真实 commit(`c794446~1..c794446`)时,CI 是浅克隆(fetch-depth=1),
# 那些 commit 不存在 → 脚本退化成全量 → 断言全挂(2026-12-02 PR #97 的 macos job)。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCOPE="$ROOT/script/ci-changed-scope.sh"
FAILED=0

pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILED=$((FAILED + 1)); }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK" || exit 1

git init -q .
git config user.email ci@example.com
git config user.name ci
git config commit.gpgsign false

commit() {  # commit <message>
  git add -A
  git commit -qm "$1" --allow-empty
}

# 每个提交的 SHA 直接记下来,不要用 HEAD~N —— 少一个提交就会算错区间,
# 脚本会因此退化成全量,断言看起来像"判定逻辑错了"。
echo "# init" > README.md
commit "init"
INIT="$(git rev-parse HEAD)"

# 1) 纯文档提交
mkdir -p Docs
echo "# a" > Docs/a.md
echo "# changelog" > CHANGELOG.md
echo "0.1.0" > VERSION
commit "docs only"
DOCS="$(git rev-parse HEAD)"

# 2) 只改 Apple 客户端
mkdir -p clients/apple/Sources
echo "// x" > clients/apple/Sources/A.swift
commit "apple only"
APPLE="$(git rev-parse HEAD)"

# 3) 只改 Web 资源
mkdir -p Resources/Public/audio
echo "// js" > Resources/Public/audio/app.js
commit "web only"
WEB="$(git rev-parse HEAD)"

# 4) 只改服务端脚本
mkdir -p script
echo "#!/bin/sh" > script/foo.sh
commit "script only"
SCRIPT="$(git rev-parse HEAD)"

# 5) 再一个纯文档提交(浅克隆场景用它当 PR 的 head)
echo "# b" > Docs/b.md
commit "docs again"
DOCS2="$(git rev-parse HEAD)"

DOCS_RANGE="$INIT..$DOCS"
APPLE_RANGE="$DOCS..$APPLE"
WEB_RANGE="$APPLE..$WEB"
SCRIPT_RANGE="$WEB..$SCRIPT"

# run_scope <range> [extra env...] -> 打印 key=value
run_scope() {
  local range="$1"; shift
  env CI_SCOPE_REPO="$WORK" CI_DIFF_RANGE="$range" "$@" "$SCOPE" 2>/dev/null
}

expect() {  # expect <description> <output> <key> <true|false>
  local desc="$1" out="$2" key="$3" want="$4"
  local got
  got="$(printf '%s\n' "$out" | grep -E "^${key}=" | cut -d= -f2)"
  if [ "$got" = "$want" ]; then
    pass "$desc ($key=$want)"
  else
    fail "$desc —— $key 期望 $want,实际 '${got:-<空>}'"
  fi
}

echo "ci-changed-scope"

# ── 纯文档 ─────────────────────────────────────────────────────────────────
DOCS_OUT="$(run_scope "$DOCS_RANGE")"
expect "纯文档 不触发 apple"   "$DOCS_OUT" apple   false
expect "纯文档 不触发 android" "$DOCS_OUT" android false
expect "纯文档 不触发 server"  "$DOCS_OUT" server  false
expect "纯文档 any=false"      "$DOCS_OUT" any     false

# ── 客户端 ─────────────────────────────────────────────────────────────────
APPLE_OUT="$(run_scope "$APPLE_RANGE")"
expect "改 Apple 触发 apple"      "$APPLE_OUT" apple   true
expect "改 Apple 不触发 android"  "$APPLE_OUT" android false
expect "改 Apple 触发 any"        "$APPLE_OUT" any     true

# ── 前端资源 ───────────────────────────────────────────────────────────────
WEB_OUT="$(run_scope "$WEB_RANGE")"
expect "改资源触发 web"      "$WEB_OUT" web    true
expect "改资源不触发 server" "$WEB_OUT" server false

# ── 脚本 ───────────────────────────────────────────────────────────────────
SCRIPT_OUT="$(run_scope "$SCRIPT_RANGE")"
expect "改 script 触发 scripts" "$SCRIPT_OUT" scripts true

# ── 强制全量 ───────────────────────────────────────────────────────────────
FULL_OUT="$(run_scope "$DOCS_RANGE" env FORCE_FULL=true)"
for key in apple android server web scripts sdk any; do
  expect "FORCE_FULL 强制 $key" "$FULL_OUT" "$key" true
done

# ── 区间不可用(浅克隆缺 base / force push)必须退化成全量 ────────────────────
BROKEN_OUT="$(run_scope "no-such-ref..HEAD")"
expect "区间无效时退化为全量" "$BROKEN_OUT" apple true
expect "区间无效时 any=true"  "$BROKEN_OUT" any   true

# ── 浅克隆(fetch-depth=1)也必须能算出范围 ─────────────────────────────────
# CI 就是浅克隆:三点 diff(A...B)要 merge-base,孤岛仓库算不出来 → 会退化成全量。
# 这里用 depth=1 克隆本测试仓库,验证"纯文档仍然判成 apple=false"。
SHALLOW="$WORK-shallow"
# 让源仓库允许按 SHA 取对象 —— GitHub 默认允许(CI 就是这么补 base 的),
# 本地 file:// 远端默认关着,不打开的话脚本只能退化成全量。
git -C "$WORK" config uploadpack.allowReachableSHA1InWant true
git clone -q --depth=1 "file://$WORK" "$SHALLOW" 2>/dev/null
if [ -d "$SHALLOW/.git" ]; then
  # 克隆的 HEAD 是 DOCS2,PR 的 base 是 SCRIPT → diff 里只有 Docs/b.md。
  SHALLOW_OUT="$(env CI_SCOPE_REPO="$SHALLOW" BASE_SHA="$SCRIPT" GITHUB_EVENT_NAME=pull_request "$SCOPE" 2>/dev/null)"
  expect "浅克隆 + pull_request 仍判 apple=false" "$SHALLOW_OUT" apple false
  rm -rf "$SHALLOW"
else
  fail "无法创建浅克隆,浅克隆场景未验证"
fi

# ── 输出可直接写进 GITHUB_OUTPUT ───────────────────────────────────────────
OUTFILE="$WORK/github-output"
env CI_SCOPE_REPO="$WORK" CI_DIFF_RANGE="$DOCS_RANGE" GITHUB_OUTPUT="$OUTFILE" "$SCOPE" >/dev/null 2>&1
if grep -q '^apple=false$' "$OUTFILE"; then
  pass "GITHUB_OUTPUT 写入格式正确"
else
  fail "GITHUB_OUTPUT 没有写入 key=value"
fi

echo
if [ "$FAILED" -eq 0 ]; then
  echo "ci-changed-scope: 全部通过"
else
  echo "ci-changed-scope: $FAILED 项失败" >&2
  exit 1
fi
