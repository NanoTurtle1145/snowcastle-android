#!/bin/bash
# env.sh — snowcastle (Android 17 / LineageOS 24) 开发环境（source 使用）
# 用法: source ~/项目/android/dev/env.sh
export ANDROID_SRC="${ANDROID_SRC:-$HOME/项目/android/lineage-24}"
export ANDROID_TOOLCHAIN="${ANDROID_TOOLCHAIN:-$HOME/项目/android/toolchains/LLVM-23.1.7-Linux-X64}"
export https_proxy="${https_proxy:-http://127.0.0.1:7890}"
export http_proxy="${http_proxy:-http://127.0.0.1:7890}"
export no_proxy="${no_proxy:-mirrors.ustc.edu.cn}"

# 台积电 N66m 专用
export SNOWCASTLE_PARTITION_SCHEME=apfs
# 关闭 soong 动作沙箱：内核外部模块（linux-apfs-rw）需要写源码目录
export SOONG_ACTION_SANDBOXING=false
export TARGET_INITIAL_BRINGUP=false
export TARGET_KERNEL_CLANG_PATH="$ANDROID_TOOLCHAIN"
export TARGET_KERNEL_LIBCLANG_PATH="$ANDROID_TOOLCHAIN/lib"

# soong(Go) 内存控制（15G 机器：避免 OOM，又不过度 GC）
export GOMEMLIMIT="${GOMEMLIMIT:-10000MiB}"
export GOGC="${GOGC:-50}"

cd "$ANDROID_SRC" || return 1
source build/envsetup.sh
breakfast snowcastle
