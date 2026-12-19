#!/bin/bash
# pack-blob.sh — m1n1 + bootargs + dtb + Image → boot blob
# 用法: ./pack-blob.sh [dtb] [image] [out]
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD=${BUILD:-$HOME/项目/android/kb-orchard}
DTB=${1:-$BUILD/arch/arm64/boot/dts/apple/s8003-n66m.dtb}
IMAGE=${2:-$BUILD/arch/arm64/boot/Image}
OUT=${3:-$DIR/m1n1-boot-n66m-orchard.bin}
cat "$DIR/orchard-m1n1.bin" "$DIR/bootargs.bin" "$DTB" "$IMAGE" > "$OUT"
ls -l "$OUT"
sha256sum "$OUT"
