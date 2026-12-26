#!/bin/bash
# push-images-wsl.sh — 从 WSL/Linux 把镜像推到越狱 iPhone 的 /private/preboot/android
# 前提：iPhone 已越狱并正常开机；Windows 已 usbipd attach 正常模式 iPhone 到 WSL；
#       另开终端在跑 `sudo iproxy 2222 22`；SSH 密码默认 alpine。
#
# 用法:
#   ./push-images-wsl.sh [选项]
#     --dir DIR        镜像所在目录（默认当前目录）
#     --only LIST      只推这些：system,vendor,vendor_dlkm（逗号分隔；默认全部存在项）
#     --host HOST      SSH 主机（默认 127.0.0.1）
#     --port PORT      SSH 端口（默认 2222）
#     --user USER      SSH 用户（默认 mobile）
#     --dest DIR       手机目标目录（默认 /private/preboot/android）
#     --vendor-file F  指定 vendor 镜像文件名（默认自动找 vendor.img / vendor-6s.img）
#     --no-verify      跳过远端 sha256 校验
#     --dry-run        只打印计划
#     -y|--yes         不询问确认
#
# 行为：先 scp 到 <dest>/<name>.new（不覆盖旧文件），校验通过后 rm 旧文件 + mv 重命名 + sync。
#       这样避免 APFS 原地覆盖大文件导致的损坏（必须 rm 后新写）。
set -u
DIR="."
ONLY=""
HOST="127.0.0.1"; PORT="2222"; USER="mobile"
DEST="/private/preboot/android"
VENDOR_FILE=""
VERIFY=1; DRY=0; YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR="$2"; shift 2 ;;
    --only) ONLY="$2"; shift 2 ;;
    --host) HOST="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --user) USER="$2"; shift 2 ;;
    --dest) DEST="$2"; shift 2 ;;
    --vendor-file) VENDOR_FILE="$2"; shift 2 ;;
    --no-verify) VERIFY=0; shift ;;
    --dry-run) DRY=1; shift ;;
    -y|--yes) YES=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done
say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()  { printf '\033[1;32m  OK\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

DIR="$(cd "$DIR" && pwd)" || die "目录不存在"
[ -f "$DIR/system.img" ] || true

# 组装文件列表：逻辑名 -> 本地文件 -> 目标名
declare -a LOCALS=() REMOTES=()
want() { [ -z "$ONLY" ] && return 0; echo ",$ONLY," | grep -q ",$1,"; }
if want system; then
  [ -f "$DIR/system.img" ] && { LOCALS+=("$DIR/system.img"); REMOTES+=("system.img"); } || echo "  (跳过 system.img：不存在)"
fi
if want vendor; then
  if [ -n "$VENDOR_FILE" ]; then VF="$VENDOR_FILE"; else
    if [ -f "$DIR/vendor.img" ]; then VF="vendor.img"; elif [ -f "$DIR/vendor-6s.img" ]; then VF="vendor-6s.img"; else VF=""; fi
  fi
  if [ -n "$VF" ] && [ -f "$DIR/$VF" ]; then LOCALS+=("$DIR/$VF"); REMOTES+=("vendor.img");
  else echo "  (跳过 vendor：找不到 vendor.img / vendor-6s.img)"; fi
fi
if want vendor_dlkm; then
  [ -f "$DIR/vendor_dlkm.img" ] && { LOCALS+=("$DIR/vendor_dlkm.img"); REMOTES+=("vendor_dlkm.img"); } || echo "  (跳过 vendor_dlkm.img：不存在)"
fi

[ ${#LOCALS[@]} -gt 0 ] || die "没有可推送的镜像（在 $DIR 里找 system.img / vendor*.img / vendor_dlkm.img）"
SSH_OPTS=(-p "$PORT" -o StrictHostKeyChecking=accept-new -o ControlMaster=auto -o "ControlPath=/tmp/a17-push-%r@%h:%p" -o ControlPersist=300 -o ConnectTimeout=10)
say "目标: $USER@$HOST:$PORT  ==>  $DEST"
for i in "${!LOCALS[@]}"; do printf '    %s  ->  %s\n' "$(basename "${LOCALS[$i]}")" "${REMOTES[$i]}"; done
if [ "$DRY" = 1 ]; then say "dry-run，结束"; exit 0; fi
if [ "$YES" != 1 ]; then printf '继续推送？[y/N] '; read -r a; case "$a" in y|Y) ;; *) echo 已取消; exit 1 ;; esac; fi

# 连通性（同时首次输入密码；之后 scp/ssh 复用 ControlMaster）
say "连接手机 SSH（密码默认 alpine）..."
ssh "${SSH_OPTS[@]}" "$USER@$HOST" 'echo connected' || die "SSH 连不上：确认 iPhone 正常开机、已 usbipd attach 到 WSL、且另开终端在跑 sudo iproxy $PORT 22（没装 iproxy 就 sudo apt install -y libusbmuxd-tools usbmuxd）"

say "检查手机空间"
# generic_init 在 only_android_dir 模式下要求 firmware 子目录存在。
ssh "${SSH_OPTS[@]}" "$USER@$HOST" "df -h /tmp /private/preboot 2>/dev/null || df -h /tmp; mkdir -p '$DEST/firmware' && test -d '$DEST/firmware'" || die "无法创建或确认 $DEST/firmware，请检查 SSH 用户的目录权限"

RC=0
for i in "${!LOCALS[@]}"; do
  L="${LOCALS[$i]}"; R="${REMOTES[$i]}"
  echo "---- $R ($(du -h "$L" | awk '{print $1}'))"
  # 1) 传到临时的 .new（不破坏旧文件）
  scp "${SSH_OPTS[@]}" "$L" "$USER@$HOST:$DEST/$R.new" || { echo "scp 失败: $R"; RC=1; break; }
  # 2) 校验，再 rm 旧 + mv 替换 + sync
  if [ "$VERIFY" = 1 ]; then
    H=$(sha256sum "$L" | awk '{print $1}')
    T=$(ssh "${SSH_OPTS[@]}" "$USER@$HOST" "sha256sum '$DEST/$R.new'" | awk '{print $1}')
    if [ "$H" != "$T" ]; then echo "sha256 不一致: local=$H remote=$T"; RC=1; break; fi
    ok "sha256 一致: ${H:0:16}..."
  fi
  ssh "${SSH_OPTS[@]}" "$USER@$HOST" "rm -f '$DEST/$R' && mv '$DEST/$R.new' '$DEST/$R' && sync" || { echo "替换失败: $R"; RC=1; break; }
  ok "$R 已更新"
done
ssh "${SSH_OPTS[@]}" -O exit "$USER@$HOST" 2>/dev/null || true
if [ $RC = 0 ]; then
  ok "全部完成；可 usbipd detach，然后 DFU → palera1n → pongoterm → /send <blob> → bootm"
else
  die "有失败项；旧镜像未动（.new 文件可手动删）"
fi
