#!/bin/bash
# push-built.sh — 把 out/target/product/snowcastle 编出来的镜像推到 iPhone APFS 卷
# 用法: ./push-built.sh [--volume-root /private/preboot/android] [--dry-run]
set -u
SRC="${ANDROID_SRC:-$HOME/项目/android/lineage-24}"
PKG="$HOME/项目/Work/a17/6sPlus_Android17"
STAGE=$(mktemp -d /tmp/snowcastle-push.XXXXXX)
VOL=""
DRY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --volume-root) VOL="$2"; shift 2 ;;
    --dry-run) DRY="--dry-run"; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "未知参数 $1"; exit 2 ;;
  esac
done
PROD="$SRC/out/target/product/snowcastle"
[ -d "$PROD" ] || { echo "找不到 $PROD，先构建"; exit 1; }
mkdir -p "$STAGE/preboot/android"
for f in system.img vendor.img vendor_dlkm.img; do
  [ -f "$PROD/$f" ] || { echo "缺少 $PROD/$f"; exit 1; }
  ln -sf "$PROD/$f" "$STAGE/preboot/android/$f"
done
cp "$PKG/preboot/active" "$STAGE/preboot/active"
echo "== 暂存目录: $STAGE"
ls -l "$STAGE/preboot/android"
ARGS=(--package "$STAGE")
[ -n "$VOL" ] && ARGS+=(--volume-root "$VOL")
[ -n "$DRY" ] && ARGS+=("$DRY")
"$HOME/项目/Work/a17/tools/boot/push-android-ssh.sh" "${ARGS[@]}"
RC=$?
rm -rf "$STAGE"
exit $RC
