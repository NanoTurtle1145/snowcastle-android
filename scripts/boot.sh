#!/bin/bash
# boot.sh — 用 checkm8 链路启动设备（需要物理 DFU；sudo 由 a17ctl 内部调用，终端里输密码）
# 用法: ./boot.sh [blob路径]   默认 m1n1-boot-n66m-audio2.bin
set -u
BLOB="${1:-$HOME/项目/Work/a17/6sPlus_Android17/tools/boot/m1n1-boot-n66m-audio2.bin}"
CTL="$HOME/项目/Work/a17/6sPlus_Android17/tools/boot/a17ctl.sh"
[ -x "$CTL" ] || chmod +x "$CTL"
echo "== blob: $BLOB"
exec "$CTL" boot --blob "$BLOB"
