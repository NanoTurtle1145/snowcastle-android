# setup-android.ps1 — Windows 版部署脚本（GPU / 触摸 / 应用）
# 用法: powershell -ExecutionPolicy Bypass -File setup-android.ps1 [-Serial <serial>]
param([string]$Serial = "")

$ErrorActionPreference = "Stop"
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Adb = if ($env:ADB) { $env:ADB } else { "adb" }

function Run-Adb([string[]]$Args) {
    & $Adb @Args
}

$devices = (& $Adb devices) 2>$null | Select-String "^\S+\s+device$"
if (-not $Serial) {
    foreach ($line in $devices) {
        $name = ($line.ToString() -split "\s+")[0]
        if ($name -notmatch "_adb-tls") { $Serial = $name; break }
    }
}
if (-not $Serial) { Write-Host "没有 adb 设备，先启动 Android"; exit 1 }
Write-Host "== 设备: $Serial"

Run-Adb @("-s", $Serial, "root") | Out-Null
Start-Sleep -Seconds 2

# ---------- GPU ----------
if (Test-Path "$Dir\gpu" -PathType Container) {
    Write-Host "`n== 1/4 部署 GPU"
    Run-Adb @("-s", $Serial, "shell", "mkdir -p /data/local/tmp/gpu") | Out-Null
    Run-Adb @("-s", $Serial, "push", "$Dir\gpu\.", "/data/local/tmp/gpu/")
    Run-Adb @("-s", $Serial, "push", "$Dir\enable_gpu.sh", "/data/local/tmp/")
    Run-Adb @("-s", $Serial, "shell", "chmod +x /data/local/tmp/enable_gpu.sh; sh /data/local/tmp/enable_gpu.sh")
    Run-Adb @("-s", $Serial, "shell", "stop surfaceflinger; sleep 2; start surfaceflinger; sleep 4") | Out-Null
    Start-Sleep -Seconds 2
    Run-Adb @("-s", $Serial, "shell", "dumpsys SurfaceFlinger 2>/dev/null | grep -m1 GLES:")
} else {
    Write-Host "== 跳过 GPU"
}

# ---------- 触摸 ----------
if ((Test-Path "$Dir\setup_touch.sh") -and (Test-Path "$Dir\n66-fwstart.z2fw")) {
    Write-Host "`n== 2/4 部署触摸"
    Run-Adb @("-s", $Serial, "shell", "mkdir -p /data/local/tmp/fw/apple") | Out-Null
    Run-Adb @("-s", $Serial, "push", "$Dir\n66-fwstart.z2fw", "/data/local/tmp/fw/apple/")
    Run-Adb @("-s", $Serial, "push", "$Dir\setup_touch.sh", "/data/local/tmp/")
    Run-Adb @("-s", $Serial, "shell", "chmod +x /data/local/tmp/setup_touch.sh; sh /data/local/tmp/setup_touch.sh")
} else {
    Write-Host "== 跳过触摸"
}

# ---------- 应用 ----------
Write-Host "`n== 3/4 安装应用"
if (Test-Path "$Dir\Settings.apk") { Run-Adb @("-s", $Serial, "install", "-r", "-d", "$Dir\Settings.apk") }
if (Test-Path "$Dir\about-md3e.apk") { Run-Adb @("-s", $Serial, "install", "-r", "$Dir\about-md3e.apk") }

# ---------- 状态 ----------
Write-Host "`n== 4/4 状态"
Run-Adb @("-s", $Serial, "shell", "uname -r; getprop ro.lineage.version; lsmod | tail -n +2 | wc -l; ls /dev/input/event* 2>/dev/null | wc -l")

Write-Host "`n完成。打开设置 -> 关于本机 查看定制条目。"
