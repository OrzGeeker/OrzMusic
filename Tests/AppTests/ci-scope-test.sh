#!/usr/bin/env bash
#
# ci-changed-scope.sh 的行为测试。
#
# 这个脚本决定「CI 跳过哪些重活」,判错两个方向都有代价:
#   - 误判成"什么都没变" → 该跑的没跑,坏提交可能合进 main;
#   - 误判成"全都变了"   → 只是慢,不影响正确性。
# 所以测试重点是**前者**:文档-only 必须是 false,任何代码/资源改动必须是 true。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCOPE="$ROOT/script/ci-changed-scope.sh"
FAILED=0

pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILED=$((FAILED + 1)); }

# run_scope <range> [extra env...] -> 打印 key=value
run_scope() {
  local range="$1"; shift
  env CI_DIFF_RANGE="$range" "$@" "$SCOPE" 2>/dev/null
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

# ---- 纯文档 ---------------------------------------------------------------
DOCS_OUT="$(run_scope "c794446~1..c794446")"
expect "纯文档 PR 不触发 apple"    "$DOCS_OUT" apple   false
expect "纯文档 PR 不触发 android"  "$DOCS_OUT" android false
expect "纯文档 PR 不触发 server"   "$DOCS_OUT" server  false
expect "纯文档 PR any=false"       "$DOCS_OUT" any     false

# ---- 客户端 + 服务端 -------------------------------------------------------
APPLE_OUT="$(run_scope "3f81376~1..3f81376")"
expect "客户端 PR 触发 apple"      "$APPLE_OUT" apple true
expect "客户端 PR 不触发 android"  "$APPLE_OUT" android false
expect "改服务端路由也跑浏览器测试" "$APPLE_OUT" web true

# ---- 强制全量 -------------------------------------------------------------
FULL_OUT="$(run_scope "HEAD~1..HEAD" env FORCE_FULL=true)"
for key in apple android server web scripts sdk any; do
  expect "FORCE_FULL 强制 $key" "$FULL_OUT" "$key" true
done

# ---- 区间不可用（浅克隆缺 base 等）必须退化成全量 --------------------------
BROKEN_OUT="$(run_scope "no-such-ref..HEAD")"
expect "区间无效时退化为全量" "$BROKEN_OUT" apple true
expect "区间无效时 any=true" "$BROKEN_OUT" any true

# ---- 输出可直接写进 GITHUB_OUTPUT -----------------------------------------
OUTFILE="$(mktemp)"
env CI_DIFF_RANGE="c794446~1..c794446" GITHUB_OUTPUT="$OUTFILE" "$SCOPE" >/dev/null 2>&1
if grep -q '^apple=false$' "$OUTFILE"; then
  pass "GITHUB_OUTPUT 写入格式正确"
else
  fail "GITHUB_OUTPUT 没有写入 key=value"
fi
rm -f "$OUTFILE"

echo
if [ "$FAILED" -eq 0 ]; then
  echo "ci-changed-scope: 全部通过"
else
  echo "ci-changed-scope: $FAILED 项失败" >&2
  exit 1
fi
