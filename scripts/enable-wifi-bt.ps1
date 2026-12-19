# enable-wifi-bt.ps1 — Windows 版：启用 Wi-Fi / 蓝牙 / 触摸
# 用法: powershell -ExecutionPolicy Bypass -File enable-wifi-bt.ps1 [-Serial <serial>]
param([string]$Serial = "")
$ErrorActionPreference = "Stop"
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Adb = if ($env:ADB) { $env:ADB } else { "adb" }

if (-not $Serial) {
    foreach ($line in (& $Adb devices) 2>$null) {
        if ($line -match "^(\S+)\s+device$" -and $Matches[1] -notmatch "_adb-tls" -and $Matches[1] -notmatch "^adb-") { $Serial = $Matches[1]; break }
    }
}
if (-not $Serial) { Write-Host "没有 adb 设备"; exit 1 }
Write-Host "== 设备: $Serial"
& $Adb -s $Serial root | Out-Null
Start-Sleep -Seconds 2

Write-Host "== 1/5 推送模块与固件"
& $Adb -s $Serial shell "mkdir -p /data/local/tmp/origall /data/local/tmp/firmware" | Out-Null
& $Adb -s $Serial push "$Dir\modules\." "/data/local/tmp/origall/"
& $Adb -s $Serial push "$Dir\firmware\." "/data/local/tmp/firmware/"

Write-Host "== 2/5 挂载固件"
& $Adb -s $Serial shell "mount --bind /data/local/tmp/firmware /vendor/firmware 2>/dev/null; echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path"

Write-Host "== 3/5 加载 Wi-Fi"
& $Adb -s $Serial shell "cd /data/local/tmp/origall; echo 0 > /sys/bus/pci/drivers_autoprobe 2>/dev/null; for m in rfkill libarc4 cfg80211 mac80211 brcmutil brcmfmac brcmfmac-wcc brcmfmac-bca brcmfmac-cyw; do [ -f `$m.ko ] && insmod `$m.ko 2>/dev/null; done; echo 1 > /sys/bus/pci/drivers_autoprobe 2>/dev/null; if [ -d /sys/bus/pci/devices/0000:02:00.0 ] && [ ! -e /sys/bus/pci/devices/0000:02:00.0/driver ]; then echo 0000:02:00.0 > /sys/bus/pci/drivers/brcmfmac/bind 2>/dev/null; fi; sleep 2; setprop ctl.restart wificond 2>/dev/null"

Write-Host "== 4/5 加载蓝牙与触摸"
& $Adb -s $Serial shell "cd /data/local/tmp/origall; for m in bluetooth btbcm hci_uart hci_bcm4377 bnep rfcomm hidp apple_hidspi_ts; do [ -f `$m.ko ] && insmod `$m.ko 2>/dev/null; done"

Write-Host "== 5/5 状态"
& $Adb -s $Serial shell "ip link | grep -q wlan0 && echo 'Wi-Fi: wlan0 存在' || echo 'Wi-Fi: 无 wlan0'; ls /sys/class/bluetooth/ | grep -q hci && echo '蓝牙: hci0 存在' || echo '蓝牙: 无 hci'; cat /proc/asound/cards | grep -q card && echo '音频: 声卡存在' || echo '音频: 无声卡'"
