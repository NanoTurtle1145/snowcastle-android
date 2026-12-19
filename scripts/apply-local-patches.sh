#!/bin/bash
# apply-local-patches.sh — 在 repo sync 之后重新应用所有本地修改
set -u
SRC="${ANDROID_SRC:-$HOME/项目/android/lineage-24}"
P="$HOME/项目/android/dev/patches"
die(){ echo "ERROR: $*" >&2; exit 1; }
[ -d "$SRC" ] || die "源码目录不存在: $SRC"
[ -d "$P" ] || die "补丁目录不存在: $P"

apply() { # $1 project, $2 patch
  local proj="$1" patch="$2"
  echo "== 应用 $patch -> $proj"
  if git -C "$SRC/$proj" apply --3way "$P/$patch" 2>/dev/null; then echo "   ok(3way)"
  elif git -C "$SRC/$proj" apply "$P/$patch" 2>/dev/null; then echo "   ok"
  else echo "   跳过/已应用（可能已存在）"; fi
}
apply external/zstd                         0001-external-zstd-visibility.patch
apply build/blueprint                       0002-soong-gomemlimit.patch
apply kernel/apple/HoolockLinux             0003-kernel-HoolockLinux-android.patch
apply kernel/apple/HoolockLinux-modules/linux-apfs-rw 0004-linux-apfs-rw-makefile.patch

echo "== 恢复 device/apple/snowcastle/utilities 覆盖层"
tar xzf "$P/0005-snowcastle-utilities.tar.gz" -C "$SRC/device/apple/snowcastle" || die "解包 utilities 失败"

echo "== 安装 ipsw 预编译二进制（如果缺失）"
IPSW="$SRC/device/apple/snowcastle/prebuilts/ipsw/ipsw"
mkdir -p "$(dirname "$IPSW")"
if [ ! -x "$IPSW" ]; then
  if [ -x "$HOME/项目/android/toolchains/ipsw" ]; then cp "$HOME/项目/android/toolchains/ipsw" "$IPSW"; chmod +x "$IPSW"; echo "   copied"
  else echo "   !! 未找到 ~/项目/android/toolchains/ipsw，请手动放置"; fi
fi

echo "== 检查 plooshfinder 子模块"
if [ ! -f "$SRC/device/apple/snowcastle/utilities/hKernelFWExtractor/plooshfinder/src/plooshfinder.c" ]; then
  echo "   init submodule..."
  git -C "$SRC/device/apple/snowcastle/utilities/hKernelFWExtractor" submodule update --init --recursive 2>&1 | tail -2
fi
echo "== 完成。请重新执行 breakfast/m 前先 source ~/项目/android/dev/env.sh"
