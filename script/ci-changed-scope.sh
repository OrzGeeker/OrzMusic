#!/usr/bin/env bash
#
# 判断这次改动影响了哪些子系统 —— CI 用它把「不相关的重活」跳过。
#
# 为什么需要这个:仓库里的三个 workflow(OrzMusic / Apple client / Android client)
# 都**不能**设 `paths:` 过滤 —— required status check 与 paths 同时存在时,
# 未触达路径的 PR 永远等不到该 check 上报,会一直卡在 "Expected" 无法合并。
# 所以 job 必须照常上报,但可以在 job 内部提前收工:
# 文档-only 的 PR 从 10 分钟变成十几秒。
#
# 用法(GitHub Actions 里由 workflow 直接调用):
#   script/ci-changed-scope.sh                 # 自动判定 range
#   FORCE_FULL=true script/ci-changed-scope.sh # 定时/手动全量
#
# 输出(同时写进 $GITHUB_OUTPUT,本地调试时只打到 stdout):
#   apple=true|false      客户端(Apple)
#   android=true|false    客户端(Android)
#   server=true|false     服务端 Swift 代码与测试
#   web=true|false        前端资源、服务端路由、浏览器测试
#   scripts=true|false    部署/发布脚本、Makefile、CI 自身
#   sdk=true|false        OrzAudioCore 锁文件与安装脚本
#   any=true|false        是否有任何代码/资源改动(纯文档 PR 为 false)
#
# 判定口径是"宁可多跑":拿不准的一律算 true。漏跑比多跑贵得多。
set -euo pipefail

# CI_SCOPE_REPO 只给测试用:让 ci-scope-test.sh 在一个临时 git 仓库里跑,
# 不依赖当前仓库的历史(CI 是浅克隆,引用真实 commit 会失败)。
REPO_ROOT="${CI_SCOPE_REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$REPO_ROOT"

# ---- 1. 算出要比较的 commit 区间 -------------------------------------------
range="${CI_DIFF_RANGE:-}"

if [ -z "$range" ]; then
  case "${GITHUB_EVENT_NAME:-}" in
    pull_request)
      # base.sha 是 PR 的基点;浅克隆时需要显式 fetch。
      if [ -n "${BASE_SHA:-}" ] && ! git cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null; then
        git fetch --no-tags --depth=1 origin "$BASE_SHA" >/dev/null 2>&1 || true
      fi
      # 用两点(两个 tree 直接比),不用三点(A...B)。
      # 三点要算 merge-base,而 CI 是浅克隆(fetch-depth=1):base 与 head 都是孤岛,
      # merge-base 失败 → 整段退化成全量(2026-12-03 实测:文档 PR 跑了全套)。
      # 两点只比两棵树,浅克隆也能算;base 前进时最多多算几个文件(偏保守,安全方向)。
      range="${BASE_SHA:-HEAD~1}..HEAD"
      ;;
    push)
      if [ -n "${BEFORE_SHA:-}" ] && [ "${BEFORE_SHA}" != "0000000000000000000000000000000000000000" ] \
         && git cat-file -e "${BEFORE_SHA}^{commit}" 2>/dev/null; then
        range="${BEFORE_SHA}..HEAD"
      else
        range="HEAD~1..HEAD"
      fi
      ;;
    *)
      # schedule / workflow_dispatch:交给 FORCE_FULL 决定,这里给个安全默认。
      range="HEAD~1..HEAD"
      ;;
  esac
fi

# 区间算不出来(浅克隆缺 base、首个提交、force push 后的孤儿 commit)时
# 按"全都变了"处理 —— 宁可多跑,不能误判成"什么都没变"。
if ! changed="$(git diff --name-only --diff-filter=ACMR "$range" 2>/dev/null)"; then
  FORCE_FULL=true
  changed=""
fi

if [ "${FORCE_FULL:-false}" = "true" ]; then
  # 全量模式不靠文件清单推:临时仓库/空仓库也可能被要求全量,
  # 直接给所有开关 true(语义就是"什么都跑")。
  echo "ci-scope: FORCE_FULL,按全量处理" >&2
  {
    for key in apple android server web scripts sdk; do echo "${key}=true"; done
    echo "any=true"
  } | tee -a "${GITHUB_OUTPUT:-/dev/null}"
  exit 0
fi

# ---- 2. 路径 -> 子系统 -----------------------------------------------------
# 用 grep -E 匹配,所以这里是正则而不是 glob。
matches() {
  printf '%s\n' "$changed" | grep -Eq "$1"
}

flag() {  # flag <name> <regex...>
  local name="$1"; shift
  local hit=false
  for pattern in "$@"; do
    if matches "$pattern"; then hit=true; break; fi
  done
  echo "${name}=${hit}"
}

results="$(
  {
    flag apple \
      '^clients/apple/' \
      '^\.github/workflows/apple\.yml$'
    flag android \
      '^clients/android/' \
      '^script/update-audio-core-android\.sh$' \
      '^\.github/workflows/android\.yml$'
    flag server \
      '^Sources/' \
      '^Tests/AppTests/.*\.swift$' \
      '^Package\.(swift|resolved)$' \
      '^audio-core-sdk\.lock\.json$' \
      '^\.github/workflows/orzmusic\.yml$'
    flag web \
      '^Resources/Public/' \
      '^Resources/Views/' \
      '^Sources/App/Controllers/' \
      '^Tests/Browser/'
    flag scripts \
      '^script/' \
      '^Makefile$' \
      '^\.github/workflows/' \
      '^Tests/AppTests/.*\.sh$' \
      '^docker-compose.*\.ya?ml$' \
      '^Dockerfile$'
    flag sdk \
      '^audio-core-sdk\.lock\.json$' \
      '^script/update-audio-core-.*\.sh$' \
      '^clients/apple/scripts/update-orz-audio-core-stream\.sh$'
  }
)"

# ---- 3. "是否有任何非文档改动" ---------------------------------------------
# 纯文档改动(md / 图片 / docs 目录)不该触发任何重活。
if [ "${FORCE_FULL:-false}" = "true" ]; then
  any=true
elif [ -z "$changed" ]; then
  any=false
elif printf '%s\n' "$changed" | grep -Evq '\.(md|MD|txt|png|jpg|jpeg|gif|svg|ico|icns|pdf)$|^Docs/|^docs/|^LICENSE$|^VERSION$|^THIRD_PARTY_NOTICES\.md$'; then
  any=true
else
  any=false
fi

results="${results}
any=${any}"

printf '%s\n' "$results"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  printf '%s\n' "$results" >> "$GITHUB_OUTPUT"
fi
