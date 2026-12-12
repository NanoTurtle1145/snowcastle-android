#!/bin/bash
# setup-android.sh — 部署 Android 运行环境（GPU / 触摸 / 应用）
# 用法: ./setup-android.sh [serial]
set -u

ADB=${ADB:-adb}
DIR="$(cd "$(dirname "$0")" && pwd)"
S="${1:-}"

if [ -z "$S" ]; then
  S=$($ADB devices 2>/dev/null | awk '$2=="device" && $1 !~ /_adb-tls/ {print $1; exit}')
fi
[ -n "$S" ] || { echo "没有 adb 设备，先启动 Android"; exit 1; }
echo "== 设备: $S"
$ADB -s "$S" root >/dev/null 2>&1 || true
sleep 2

# ---------- GPU ----------
if [ -d "$DIR/gpu" ] && [ "$(ls -A "$DIR/gpu" 2>/dev/null)" ]; then
  echo
  echo "== 1/4 部署 GPU（Mesa zink + PowerVR）"
  $ADB -s "$S" shell 'mkdir -p /data/local/tmp/gpu' >/dev/null 2>&1
  $ADB -s "$S" push "$DIR/gpu/." /data/local/tmp/gpu/ 2>&1 | tail -1
  $ADB -s "$S" push "$DIR/enable_gpu.sh" /data/local/tmp/ 2>&1 | tail -1
  $ADB -s "$S" shell 'chmod +x /data/local/tmp/enable_gpu.sh; sh /data/local/tmp/enable_gpu.sh' 2>&1 | tail -6
  $ADB -s "$S" shell 'stop surfaceflinger; sleep 2; start surfaceflinger; sleep 4' >/dev/null 2>&1
  sleep 2
  $ADB -s "$S" shell 'dumpsys SurfaceFlinger 2>/dev/null | grep -m1 "GLES:"'
else
  echo "== 跳过 GPU（scripts/gpu 为空）"
fi

# ---------- 触摸 ----------
if [ -f "$DIR/setup_touch.sh" ] && [ -f "$DIR/n66-fwstart.z2fw" ]; then
  echo
  echo "== 2/4 部署触摸（apple-z2）"
  $ADB -s "$S" shell 'mkdir -p /data/local/tmp/fw/apple' >/dev/null 2>&1
  $ADB -s "$S" push "$DIR/n66-fwstart.z2fw" /data/local/tmp/fw/apple/ 2>&1 | tail -1
  $ADB -s "$S" push "$DIR/setup_touch.sh" /data/local/tmp/ 2>&1 | tail -1
  $ADB -s "$S" shell 'chmod +x /data/local/tmp/setup_touch.sh; sh /data/local/tmp/setup_touch.sh' 2>&1 | tail -6
else
  echo "== 跳过触摸（缺 setup_touch.sh 或固件）"
fi

# ---------- 应用 ----------
echo
echo "== 3/4 安装应用"
[ -f "$DIR/Settings.apk" ] && $ADB -s "$S" install -r -d "$DIR/Settings.apk" 2>&1 | tail -1
[ -f "$DIR/about-md3e.apk" ] && $ADB -s "$S" install -r "$DIR/about-md3e.apk" 2>&1 | tail -1
[ -f "$DIR/Settings.apk" ] || echo "（没找到 Settings.apk，跳过）"
[ -f "$DIR/about-md3e.apk" ] || echo "（没找到 about-md3e.apk，跳过）"

# ---------- 状态 ----------
echo
echo "== 4/4 状态"
$ADB -s "$S" shell '
echo "内核: $(uname -r)"
echo "系统: $(getprop ro.lineage.version)"
echo "模块: $(lsmod 2>/dev/null | tail -n +2 | wc -l) 个已加载"
echo "触摸: $(ls /dev/input/event* 2>/dev/null | wc -l) 个 input 设备"
ip addr show wlan0 >/dev/null 2>&1 && echo "Wi-Fi: wlan0 存在" || echo "Wi-Fi: 无 wlan0"
'
echo
echo "完成。打开设置 → 关于本机 查看定制条目。"
