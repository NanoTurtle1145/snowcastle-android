#!/bin/bash
# enable-wifi-bt.sh — 加载随附内核模块，启用 Wi-Fi、蓝牙、触摸（音频部分见 KNOWN_ISSUES）
# 用法: ./enable-wifi-bt.sh [serial]
# 依赖: modules/ 与 firmware/ 目录（release 包内自带）
set -u
ADB=${ADB:-adb}
DIR="$(cd "$(dirname "$0")" && pwd)"
S="${1:-}"
if [ -z "$S" ]; then
  S=$($ADB devices 2>/dev/null | awk '$2=="device" && $1 !~ /_adb-tls/ && $1 !~ /^adb-/ {print $1; exit}')
fi
[ -n "$S" ] || { echo "没有 adb 设备"; exit 1; }
echo "== 设备: $S"
$ADB -s "$S" root >/dev/null 2>&1 || true
sleep 2

echo "== 1/5 推送内核模块与固件"
$ADB -s "$S" shell 'mkdir -p /data/local/tmp/origall /data/local/tmp/firmware' >/dev/null 2>&1
$ADB -s "$S" push "$DIR/modules/." /data/local/tmp/origall/ 2>&1 | tail -1
$ADB -s "$S" push "$DIR/firmware/." /data/local/tmp/firmware/ 2>&1 | tail -1

echo "== 2/5 挂载固件目录"
$ADB -s "$S" shell 'mount --bind /data/local/tmp/firmware /vendor/firmware 2>/dev/null; echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path; ls /vendor/firmware/brcm/*.hcd 2>/dev/null | head -2'

echo "== 3/5 加载 Wi-Fi 模块"
$ADB -s "$S" shell '
cd /data/local/tmp/origall
echo 0 > /sys/bus/pci/drivers_autoprobe 2>/dev/null
for m in rfkill libarc4 cfg80211 mac80211 brcmutil brcmfmac brcmfmac-wcc brcmfmac-bca brcmfmac-cyw; do
  [ -f "$m.ko" ] && insmod "$m.ko" 2>/dev/null
done
echo 1 > /sys/bus/pci/drivers_autoprobe 2>/dev/null
if [ -d /sys/bus/pci/devices/0000:02:00.0 ] && [ ! -e /sys/bus/pci/devices/0000:02:00.0/driver ]; then
  echo "PCI bind 0000:02:00.0..."
  echo 0000:02:00.0 > /sys/bus/pci/drivers/brcmfmac/bind 2>/dev/null
fi
sleep 2
setprop ctl.restart wificond 2>/dev/null
'

echo "== 4/5 加载蓝牙与触摸模块"
$ADB -s "$S" shell '
cd /data/local/tmp/origall
for m in bluetooth btbcm hci_uart hci_bcm4377 bnep rfcomm hidp apple_hidspi_ts; do
  [ -f "$m.ko" ] && insmod "$m.ko" 2>/dev/null
done
'

echo "== 5/5 状态"
$ADB -s "$S" shell '
ip link 2>/dev/null | grep -q wlan0 && echo "Wi-Fi: wlan0 存在" || echo "Wi-Fi: 无 wlan0"
ls /sys/class/bluetooth/ 2>/dev/null | grep -q hci && echo "蓝牙: hci0 存在" || echo "蓝牙: 无 hci"
cat /proc/asound/cards 2>/dev/null | grep -q card && echo "音频: 声卡存在" || echo "音频: 无声卡（详见 KNOWN_ISSUES）"
ls /dev/input/event* 2>/dev/null | wc -l | xargs echo "触摸: input 设备数"
'
echo "完成。重启后需重新执行本脚本（/data 为 tmpfs）。"
