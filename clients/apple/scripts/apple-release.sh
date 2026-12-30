#!/usr/bin/env bash
# OrzMusic Apple 客户端发版：独立 apple-v* tag，不碰 server 的 v* / android-v*。
#
# 用法:
#   bash scripts/apple-release.sh                  # 从 clients/apple 提交推导段位
#   bash scripts/apple-release.sh --version 0.5.0  # 指定版本
#   bash scripts/apple-release.sh --dry-run
#   bash scripts/apple-release.sh --tag            # main 合并后打 tag
set -uo pipefail
source "$(dirname "$0")/_common.sh"

DRY=0; CHECK=0; YES=0; DO_TAG=0; AS=""; WANT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --check) CHECK=1 ;;
    --yes|-y) YES=1 ;;
    --tag) DO_TAG=1 ;;
    --as) shift; AS="${1:-}" ;;
    --version) shift; WANT="${1:-}" ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "未知参数: $1" ;;
  esac
  shift
done

is_semver() { printf '%s' "$1" | grep -qE '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; }
read_version() { sed -n 's/^version[[:space:]]*=[[:space:]]*//p' "$APPLE_DIR/version.properties" | tr -d '[:space:]' | head -1; }
preflight() {
  [ "$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD)" = main ] || die "发版必须在 main 上"
  [ -z "$(git -C "$REPO_ROOT" status --porcelain)" ] || die "工作区不干净"
}
CUR="$(read_version)"
is_semver "$CUR" || die "version.properties 的 version 不是 SemVer: '$CUR'"

if [ "$DO_TAG" = 1 ]; then
  preflight
  [ -z "$WANT" ] || [ "$WANT" = "$CUR" ] || die "--version $WANT != $CUR"
  TAG="apple-v$CUR"
  git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag 已存在: $TAG"
  echo "将打 tag $TAG → $(git -C "$REPO_ROOT" rev-parse --short HEAD)"
  [ "$DRY" = 1 ] && exit 0
  [ "$CHECK" = 1 ] && exit 0
  if [ "$YES" != 1 ]; then
    printf '  确认打 tag %s? [y/N] ' "$TAG"
    read -r ans </dev/tty 2>/dev/null || ans=""
    case "$ans" in [yY]*) ;; *) echo "已取消"; exit 0 ;; esac
  fi
  git -C "$REPO_ROOT" tag -a "$TAG" -m "$CUR

OrzMusic Apple 客户端。
版本来源: clients/apple/version.properties"
  git -C "$REPO_ROOT" push origin "refs/tags/$TAG"
  ok "已推送 $TAG"
  exit 0
fi

preflight
LAST="$(git -C "$REPO_ROOT" describe --tags --match 'apple-v*' --abbrev=0 2>/dev/null || true)"
RANGE="${LAST:+$LAST..}HEAD"
LOG=()
while IFS= read -r line; do LOG+=("$line"); done < <(git -C "$REPO_ROOT" log --no-merges --format='%h %s' "$RANGE" -- clients/apple 2>/dev/null)
[ "${#LOG[@]}" -gt 0 ] || { echo "clients/apple 没有新提交，不发版。"; exit 0; }

has_feat=0; has_fix=0; has_break=0
for l in "${LOG[@]}"; do
  s="${l#* }"
  case "$s" in "Merge "*|"Revert "*|release:*) continue ;; esac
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
  case "$BUMP" in major) NEW="$((MA+1)).0.0" ;; minor) NEW="$MA.$((MI+1)).0" ;; patch) NEW="$MA.$MI.$((PA+1))" ;; *) die "--as 只接受 major/minor/patch" ;; esac
fi
is_semver "$NEW" || die "新版本不是 SemVer: $NEW"
[ "$NEW" != "$CUR" ] || die "版本没有变化"
TAG="apple-v$NEW"; BRANCH="release/apple-$NEW"
git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null && die "tag 已存在: $TAG"
echo "版本 $CUR → $NEW; 分支 $BRANCH; 提交 ${#LOG[@]} 条"
[ "$CHECK" = 1 ] && exit 0
[ "$DRY" = 1 ] && exit 0
if [ "$YES" != 1 ]; then
  printf '  确认准备 %s 的发版提交? [y/N] ' "$NEW"
  read -r ans </dev/tty 2>/dev/null || ans=""
  case "$ans" in [yY]*) ;; *) echo "已取消"; exit 0 ;; esac
fi
git -C "$REPO_ROOT" checkout -q -b "$BRANCH" || die "建分支失败: $BRANCH"

TODAY="$(date +%F)"
sed -i '' "s/^version=.*/version=$NEW/" "$APPLE_DIR/version.properties"
# macOS 的 /bin/bash 3.2 + `set -u` 会把 `${NEW}。` 里的全角句号当成变量名的一部分
# （`NEW?: unbound variable`），所以这里一律用 `${NEW}`。
ENTRY="## [${NEW}] - ${TODAY}

- Apple 客户端 ${NEW}。
"
python3 - "$APPLE_DIR/CHANGELOG.md" "$ENTRY" <<'PY'
import sys
path, entry = sys.argv[1:3]
old = open(path, encoding='utf-8').read()
i = old.find('\n## [')
out = (old.rstrip() + '\n\n' + entry) if i < 0 else (old[:i + 1] + entry + '\n' + old[i + 1:])
open(path, 'w', encoding='utf-8').write(out)
PY
git -C "$REPO_ROOT" add clients/apple/version.properties clients/apple/CHANGELOG.md
git -C "$REPO_ROOT" commit -m "release(apple): prepare $NEW"
ok "已创建发版提交；推送 $BRANCH 并开 PR，合并后在 main 上运行 --tag"
