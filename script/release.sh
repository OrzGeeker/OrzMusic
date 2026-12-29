#!/usr/bin/env bash
#
# 服务端发版 —— 从 Conventional Commits 推导版本号、写 VERSION + CHANGELOG、准备发版 PR、打 v* tag
#
# 为什么单独一条 tag 线
#   服务端用 vX.Y.Z，Android 用 android-vX.Y.Z，Apple 用 apple-vX.Y.Z；三条线互不阻塞。
#   客户端各自的发版脚本在 clients/*/scripts/*-release.sh，这里只负责服务端。
#
# main 是受保护的（必须走 PR），所以发版分两步：
#   1) 准备：写 VERSION + CHANGELOG，提交到 release/v<x.y.z> 分支并推送
#      → 开 PR，等门禁绿了合并（squash merge）
#   2) 打 tag：合并后回到 main 拉一次，再执行 --tag
#      → 推 v<x.y.z>，release.yml 构建多架构镜像并建 GitHub Release
#
# 段位怎么推（skip 客户端 scope 的提交：feat(apple)/feat(android) 走各自的 tag 线）
#   feat: …                    → MINOR（0.x 阶段同）
#   fix: … / perf: …           → PATCH
#   feat!: … / BREAKING CHANGE → 0.x 阶段按 MINOR，≥1.0 走 MAJOR
#   docs/chore/refactor/test/ci/build → 不发版
#
# 用法
#   script/release.sh                           # 准备发版分支（推导段位）
#   script/release.sh --version 0.3.0           # 指定版本
#   script/release.sh --as minor                # 强制段位
#   script/release.sh --dry-run                 # 只显示会做什么
#   script/release.sh --check                   # 只做校验
#   script/release.sh --tag                     # 合并后在 main 上打 tag 并推送
#   script/release.sh --tag --version 0.3.0     # 顺带校验版本一致
#   script/release.sh --yes                     # 不交互确认
#
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VF="$REPO/VERSION"
CLE="$REPO/CHANGELOG.md"

DRY=0; CHECK=0; YES=0; AS=""; WANT=""; DO_TAG=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --check)   CHECK=1 ;;
    --yes|-y)  YES=1 ;;
    --tag)     DO_TAG=1 ;;
    --as)      shift; AS="${1:-}" ;;
    --version) shift; WANT="${1:-}" ;;
    -h|--help) sed -n '3,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
  shift
done

die(){ echo "!! $*" >&2; exit 1; }
ok(){  printf '  ✅ %s\n' "$1"; }
is_semver(){ printf '%s' "$1" | grep -qE '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; }
read_version(){ tr -d ' \r\n' < "$VF" 2>/dev/null; }
preflight(){
  [ "$(git -C "$REPO" rev-parse --abbrev-ref HEAD)" = main ] || die "发版必须在 main 上"
  [ -z "$(git -C "$REPO" status --porcelain)" ] || die "工作区不干净"
}

CUR="$(read_version)"
is_semver "$CUR" || die "VERSION 不是 SemVer: '$CUR'"

if [ "$DO_TAG" = 1 ]; then
  preflight
  [ -z "$WANT" ] || [ "$WANT" = "$CUR" ] || die "--version $WANT != VERSION $CUR"
  TAG="v$CUR"
  git -C "$REPO" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag 已存在: $TAG"
  echo "将打 tag $TAG → $(git -C "$REPO" rev-parse --short HEAD)"
  [ "$DRY" = 1 ] && exit 0
  [ "$CHECK" = 1 ] && exit 0
  if [ "$YES" != 1 ]; then
    printf '  确认打 tag %s? [y/N] ' "$TAG"
    read -r ans </dev/tty 2>/dev/null || ans=""
    case "$ans" in [yY]*) ;; *) echo "已取消"; exit 0 ;; esac
  fi
  git -C "$REPO" tag -a "$TAG" -m "$CUR

OrzMusic 服务端。
版本来源: VERSION"
  git -C "$REPO" push origin "refs/tags/$TAG"
  ok "已推送 $TAG"
  exit 0
fi

preflight
LAST="$(git -C "$REPO" describe --tags --match 'v[0-9]*' --abbrev=0 2>/dev/null || true)"
RANGE="${LAST:+$LAST..}HEAD"
LOG=()
while IFS= read -r line; do LOG+=("$line"); done < <(
  git -C "$REPO" log --no-merges --format='%h %s' "$RANGE" 2>/dev/null
)
[ "${#LOG[@]}" -gt 0 ] || { echo "服务端（非 clients/）没有新提交，不发版。"; exit 0; }

has_feat=0; has_fix=0; has_break=0
for l in "${LOG[@]}"; do
  s="${l#* }"
  case "$s" in "Merge "*|"Revert "*|release:*) continue ;; esac
  # 客户端 scope 的提交归 apple-v* / android-v* 两条 tag 线，不驱动服务端版本
  case "$s" in *"(apple"*|*"(android"*) continue ;; esac
  case "$s" in
    *!:*) has_break=1 ;;
    feat|feat\(*|feat:*) has_feat=1 ;;
    fix|fix\(*|fix:*|perf|perf\(*|perf:*) has_fix=1 ;;
  esac
done
if [ -n "$WANT" ]; then NEW="$WANT"; BUMP="手动"
elif [ -n "$AS" ]; then BUMP="$AS"
elif [ "$has_break" = 1 ] || [ "$has_feat" = 1 ]; then BUMP="minor"
elif [ "$has_fix" = 1 ]; then BUMP="patch"
else echo "没有 feat/fix/不兼容变更，不发版。"; exit 0; fi
if [ -z "${NEW:-}" ]; then
  IFS=. read -r MA MI PA <<< "$CUR"
  case "$BUMP" in
    major) [ "$MA" -eq 0 ] && NEW="0.$((MI+1)).0" || NEW="$((MA+1)).0.0" ;;
    minor) NEW="$MA.$((MI+1)).0" ;;
    patch) NEW="$MA.$MI.$((PA+1))" ;;
    *) die "--as 只接受 major/minor/patch" ;;
  esac
fi
is_semver "$NEW" || die "新版本不是 SemVer: $NEW"
[ "$NEW" != "$CUR" ] || die "版本没有变化"
TAG="v$NEW"; BRANCH="release/v$NEW"
git -C "$REPO" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag 已存在: $TAG"
echo "版本 $CUR → $NEW; 分支 $BRANCH; 提交 ${#LOG[@]} 条"
[ "$CHECK" = 1 ] && exit 0
[ "$DRY" = 1 ] && exit 0
if [ "$YES" != 1 ]; then
  printf '  确认准备 %s 的发版提交? [y/N] ' "$NEW"
  read -r ans </dev/tty 2>/dev/null || ans=""
  case "$ans" in [yY]*) ;; *) echo "已取消"; exit 0 ;; esac
fi
git -C "$REPO" checkout -q -b "$BRANCH" || die "建分支失败: $BRANCH"

TODAY="$(date +%F)"
printf '%s\n' "$NEW" > "$VF"
ENTRY="## [${NEW}] — ${TODAY}

### 变更

- 见下方各 PR / commit。

"
python3 - "$CLE" "$ENTRY" <<'PY'
import sys
path, entry = sys.argv[1:3]
old = open(path, encoding='utf-8').read()
head = '# Changelog\n\n'
assert old.startswith(head), 'CHANGELOG 应以 "# Changelog" 开头'
open(path, 'w', encoding='utf-8').write(head + entry + old[len(head):])
PY
git -C "$REPO" add VERSION CHANGELOG.md
git -C "$REPO" commit -m "chore(server): 准备 $NEW 发版"
ok "已创建发版提交；推送 $BRANCH 并开 PR，合并后在 main 上运行 --tag"
