#!/bin/bash
# build.sh — snowcastle 构建脚本（长期开发用）
# 默认: systemimage + vendorimage + vendor_dlkmimage + bootimage? 这里默认 systemimage
# 用法:
#   ./build.sh                    # 默认 systemimage，日志自动存档（详细日志见 out/verbose.log.gz）
#   ./build.sh systemimage vendorimage vendor_dlkmimage
#   ./build.sh --jobs 8 --no-verbose systemimage
#   ./build.sh --clean systemimage
#   ./build.sh --watch systemimage   # 构建结束后自动跑 monitor 汇总
set -u
HOME_ANDROID="$HOME/项目/android"
DEV_DIR="$HOME_ANDROID/dev"
SRC="$HOME_ANDROID/lineage-24"
JOBS=$(nproc)
VERBOSE=1
CLEAN=0
WATCH=0
TARGETS=()
while [ $# -gt 0 ]; do
  case "$1" in
    -j|--jobs) JOBS="$2"; shift 2 ;;
    --no-verbose) VERBOSE=0; shift ;;
    --verbose|-v) VERBOSE=1; shift ;;
    --clean) CLEAN=1; shift ;;
    --watch) WATCH=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) TARGETS+=("$1"); shift ;;
  esac
done
[ ${#TARGETS[@]} -gt 0 ] || TARGETS=(systemimage)
source "$DEV_DIR/env.sh" || { echo "env.sh 失败"; exit 1; }
cd "$SRC" || exit 1

STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$HOME_ANDROID/build-$STAMP.log"
LATEST="$HOME_ANDROID/build-latest.log"
ln -sfn "$LOG" "$LATEST"

if [ "$CLEAN" = "1" ]; then
  echo "== 清理 out/ …"
  rm -rf out/target/product/snowcastle 2>/dev/null
fi

ARGS=(m "${TARGETS[@]}" -j"$JOBS")
# 注意: 新版 soong 不再支持 showcommands 参数；详细日志总是写到 out/verbose.log.gz
echo "== 构建: ${ARGS[*]}"
echo "== 日志: $LOG"
"${ARGS[@]}" > "$LOG" 2>&1 &
BUILD_PID=$!
echo "$BUILD_PID" > "$HOME_ANDROID/.build.pid"

# 内存/swap 守护：低于阈值主动停构建，防止 OOM 误杀用户程序
(
  while kill -0 "$BUILD_PID" 2>/dev/null; do
    A=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
    S=$(awk '/SwapFree/{print int($2/1024)}' /proc/meminfo)
    if [ "$A" -lt 120 ] || [ "$S" -lt 2048 ]; then
      echo "$(date +%H:%M:%S) [guard] MemAvailable=${A}MB SwapFree=${S}MB，停止构建" >> "$HOME_ANDROID/build-guard.log"
      kill -TERM "$BUILD_PID" 2>/dev/null
      sleep 5
      pkill -TERM -f "soong_ui|soong_build --top|prebuilts/siso" 2>/dev/null
      break
    fi
    sleep 5
  done
) &
GUARD_PID=$!
trap 'kill "$GUARD_PID" 2>/dev/null' EXIT

echo "== 已后台启动，跟踪命令: tail -f $LATEST"
wait "$BUILD_PID"; RC=$?
kill "$GUARD_PID" 2>/dev/null
echo "== 构建结束，退出码 $RC"
if [ "$RC" -eq 0 ]; then
  echo "== 产物:"
  ls -lh "$SRC"/out/target/product/snowcastle/*.img 2>/dev/null | sed 's/^/   /'
  echo "== 成功：$LOG"
else
  echo "== 失败，最后 30 行:"
  tail -30 "$LOG"
  echo "== 完整日志: $LOG"
fi
[ "$WATCH" = "1" ] && "$DEV_DIR/monitor.sh"
exit "$RC"
