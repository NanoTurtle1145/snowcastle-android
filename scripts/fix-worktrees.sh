#!/bin/bash
# fix-worktrees.sh — 修复 repo sync 中断导致的空 working tree（stale lock / 空 index）
set -u
SRC="$HOME/项目/android/lineage-24"
export https_proxy="http://127.0.0.1:7890" http_proxy="http://127.0.0.1:7890"
export no_proxy="mirrors.ustc.edu.cn"
cd "$SRC" || exit 1
echo "== 清理 stale index.lock"
find .repo/projects -name "index.lock" -size 0 -print -delete 2>/dev/null | head -20
echo "== 扫描空 working tree"
BROKEN=$(repo forall -j8 -c 'if [ "$(git ls-tree HEAD 2>/dev/null | wc -l)" -gt 0 ] && [ "$(git ls-files 2>/dev/null | wc -l)" -eq 0 ]; then echo "$REPO_PATH"; fi' 2>/dev/null)
[ -z "$BROKEN" ] && { echo "== 没有损坏仓库"; exit 0; }
echo "$BROKEN" | sed 's/^/   需修复: /'
for p in $BROKEN; do
  R=$(git -C "$p" remote 2>/dev/null | head -1)
  echo "== 修复 $p (remote=$R)"
  git -C "$p" fetch "$R" --no-filter -q 2>/dev/null
  git -C "$p" checkout HEAD -- . 2>/dev/null
  echo "   files: $(git -C "$p" ls-files 2>/dev/null | wc -l)"
done
