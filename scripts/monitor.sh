#!/bin/bash
# monitor.sh — 查看当前构建状态 / 资源 / 最近日志
LATEST="$HOME/项目/android/build-latest.log"
echo "=== 时间: $(date '+%F %T') ==="
PIDF="$HOME/项目/android/.build.pid"
if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; then
  echo "构建: RUNNING (pid $(cat "$PIDF"), $(ps -o etime= -p "$(cat "$PIDF")" 2>/dev/null | tr -d ' '))"
else
  echo "构建: 未运行"
fi
echo "--- 阶段 ---"
[ -f "$LATEST" ] && { grep -oE "\[[0-9]+% [0-9]+/[0-9]+\]" "$LATEST" | tail -1; grep -E "FAILED|^error:" "$LATEST" | tail -3; tail -2 "$LATEST" | cut -c1-140; } || echo "(无日志)"
echo "--- 资源 ---"
free -h | head -2
awk '/SwapFree/{printf "swap free: %d MB\n", $2/1024}' /proc/meminfo
df -h / | tail -1
du -xsh "$HOME/项目/android/lineage-24/out" 2>/dev/null
echo "--- 内核/编译进度 ---"
ps -eo pid,pcpu,rss,etime,cmd --sort=-pcpu | awk '/soong_build|kati|ckati|siso|clang|cc1|ld.lld/ && !/awk/ {print $1, $2"%", int($3/1024)"MB", $4}' | head -6
