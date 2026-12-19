#!/bin/bash
# sync.sh — LineageOS 源码同步（USTC AOSP 镜像 + 代理 github），自动重试
set -u
SRC="$HOME/项目/android/lineage-24"
export https_proxy="http://127.0.0.1:7890" http_proxy="http://127.0.0.1:7890"
export no_proxy="mirrors.ustc.edu.cn"
git config --global url."https://mirrors.ustc.edu.cn/aosp/".insteadOf "https://android.googlesource.com/" 2>/dev/null
cd "$SRC" || exit 1
for i in 1 2 3; do
  echo "== repo sync 第 $i 次 $(date '+%F %T')"
  if repo sync -c --no-clone-bundle --no-tags -j4; then echo "== sync 成功"; break; fi
  sleep 60
done
echo "== 检查空 working tree 仓库（必要时运行 fix-worktrees.sh）"
