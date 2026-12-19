#!/bin/bash
# build-orchard.sh — 用 OrchardLinux 源码 + 原包内核 config 构建 Image / dtb
# 产物:
#   $BUILD/arch/arm64/boot/Image
#   $BUILD/arch/arm64/boot/dts/apple/s8003-n66m.dtb
# 说明见 README.md
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/项目/android}
ORCHARD=${ORCHARD:-$WORK/orchard-linux}
BUILD=${BUILD:-$WORK/kb-orchard}
COMMIT=${ORCHARD_COMMIT:-451f0f574b73716312d37b30b52db4a36a7381c0}
CLANG=${CLANG:-$HOME/项目/android/lineage-24/prebuilts/clang/host/linux-x86/clang-r547379/bin}
export PATH="$CLANG:$PATH" LLVM=1 ARCH=arm64

if [ ! -d "$ORCHARD" ]; then
  echo "== 下载 OrchardLinux @ $COMMIT"
  curl -L -o "$WORK/orchard-linux.tar.gz" \
    "https://codeload.github.com/OrchardLinux/linux/tar.gz/$COMMIT"
  mkdir -p "$ORCHARD"
  tar xzf "$WORK/orchard-linux.tar.gz" -C "$ORCHARD" --strip-components=1
fi

if [ ! -d "$ORCHARD/fs/apfs" ]; then
  echo "== 加入 APFS（linux-apfs-rw，取自 HoolockLinux 树）"
  tar xzf "$DIR/fs-apfs.tar.gz" -C "$ORCHARD/fs"
  grep -q 'fs/apfs/Kconfig' "$ORCHARD/fs/Kconfig" || echo 'source "fs/apfs/Kconfig"' >> "$ORCHARD/fs/Kconfig"
  grep -q 'apfs/' "$ORCHARD/fs/Makefile" || echo 'obj-$(CONFIG_APFS_FS)		+= apfs/' >> "$ORCHARD/fs/Makefile"
fi

mkdir -p "$BUILD"
cp "$DIR/orchard-orig.config" "$BUILD/.config"
cd "$ORCHARD"
# 只改三处：initramfs 路径、LOCALVERSION（vermagic=7.3.0-rc1+）、APFS
scripts/config --file "$BUILD/.config" --set-str INITRAMFS_SOURCE "$DIR/ramdisk-gpu.cpio"
scripts/config --file "$BUILD/.config" --set-str LOCALVERSION "+"
scripts/config --file "$BUILD/.config" --enable APFS_FS
make O="$BUILD" olddefconfig
grep -E '^CONFIG_(INITRAMFS_SOURCE|LOCALVERSION|APFS_FS)=' "$BUILD/.config"
make O="$BUILD" -j"$(nproc)" Image
make O="$BUILD" -j"$(nproc)" dtbs
echo
echo "Image : $BUILD/arch/arm64/boot/Image"
echo "dtb   : $BUILD/arch/arm64/boot/dts/apple/s8003-n66m.dtb"
echo "打包 blob: ./pack-blob.sh"
