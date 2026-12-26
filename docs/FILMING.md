# Snowcastle 实机拍摄手册：从 iOS 到 Android 17

2026-12-23 · iPhone 6s Plus（N66m / S8003）· LineageOS 24 · OrchardLinux · v1.2.1 持久化测试环境

适用于已经装好系统镜像、配好持久化分区的演示机，不是首次安装教程。所有命令在电脑终端运行，逐段执行。手机画面用外部相机连续拍摄，电脑同步录制终端。遮挡序列号、IMEI、ECID、网络名称和通知。

**拍摄顺序：** iOS 关于本机 → 引导 → Android 桌面 → 软件与硬件渲染对比 → Wi-Fi、蓝牙 → SnowCam → 视频外放 → 数据校验。

## 1. 开拍前：在 Android 中准备

确认只连接一台 ADB 设备，机型为 `snowcastle`，挂载模式为 `std_parts`，ADB 为 root。确认 GPU、视频、应用及校验文件均在。

```bash
adb devices
adb shell '
getprop ro.product.device
getprop ro.boot.mount_userdata
id
df -h /data
ls -lh /data/local/tmp/enable_gpu.sh /data/local/tmp/gpu/*.so
ls -lh /sdcard/Movies/badapple_shadow.mp4
pm path com.snowcastle.snowcam
pm path is.xyz.mpv
cd /data/local/tmp/persist-test && sha256sum -c checksum.txt
'
```

**记录本次重启前的启动 ID 和文件校验值。** 原有的 `boot_id.txt` 来自之前的测试，不一定是本次开拍前的 ID。以下两行在同一个终端执行，保留这个终端到最后。

```bash
before_boot=$(adb shell cat /proc/sys/kernel/random/boot_id)
before_sha=$(adb shell sha256sum /data/local/tmp/persist-test/test.bin)
printf '%s\n' "$before_boot" "$before_sha"
```

**仅在准备回到 iOS 时执行。** 当前版本会把初始化完成标志留在持久化分区，重启前要清除它，否则下一次启动可能跳过音频、无线和相机初始化。此操作不删除照片或测试数据。

```bash
adb shell 'test "$(getprop ro.product.device)" = snowcastle && test "$(id -u)" = 0 && rm -f /data/postboot.done && sync' && adb reboot
```

## 2. 开始录制：iOS → Android

1. 展示手机正反面和 Home 键，解锁 iOS，滑动桌面，进入「设置 → 通用 → 关于本机」展示版本。
2. 沿用演示机已验证的引导流程。镜头依次记录 palera1n、PongoOS、启动镜像传输、bootm、Tux 企鹅、LineageOS 动画和锁屏。
3. 本次持久化启动镜像：`/home/nt/项目/android/v121-persist-log4-blob.bin`（v1.2.1 release 中的 `m1n1-boot-n66m-orchard-persist.bin` 与它字节相同，sha256 `e65c4d69…`）。不要换成临时数据版，不需要重刷系统或重新分区。
4. 等待片段可以加速并注明倍速。进入桌面后留出约 15 秒让外设完成初始化。

## 3. 展示 Android 与外设

```bash
adb wait-for-device
adb shell 'until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 1; done'
sleep 15
adb shell '
echo "========== Project Snowcastle =========="
echo "Android : $(getprop ro.build.version.release)"
echo "Lineage : $(getprop ro.lineage.version)"
echo "Kernel  : $(uname -r)"
echo "Arch    : $(uname -m)"
echo "Page    : $(getconf PAGE_SIZE)"
echo "Data    : $(getprop ro.boot.mount_userdata)"
df -h /data
cat /proc/asound/cards
ip link show wlan0 | head -1
ls /sys/class/bluetooth/
ls -l /dev/video*
ls /dev/input/event*
dmesg | grep "snowcastle_postboot:"
'
```

预期：`std_parts`、Speaker、Headphones、wlan0、hci0 和 video0。节点出现只代表驱动注册，实际功能以下面的演示为准。

**仅当四类外设同时缺失时：** 先用 `adb shell 'ls -l /data/postboot.done; dmesg | grep snowcastle_postboot'` 检查。如果旧标志仍在且服务立即退出，可恢复一次，再复查。不要在外设正常时重复加载。

```bash
adb shell 'mv /data/postboot.done /data/postboot.done.bak.$(date +%s) && setprop ctl.start vendor.snowcastle_postboot'
sleep 15
```

## 4. 重点镜头：SwiftShader → PowerVR Apple A9

先展示渲染器，再滑动桌面、下拉快捷设置、切换应用。启用后用相同动作对比。

```bash
adb shell 'dumpsys SurfaceFlinger | grep -m1 GLES:'
```

**看到 SwiftShader 才执行下一段。已经是 Mesa / zink / PowerVR 就跳过。** 本次启用只对当前启动有效。图形服务重启时可能短暂黑屏或出现开机动画，等待锁屏或桌面恢复。

```bash
adb shell '
sh /data/local/tmp/enable_gpu.sh || exit 1
stop surfaceflinger
sleep 2
start surfaceflinger
sleep 15
dumpsys SurfaceFlinger | grep -m1 GLES:
'
```

以最后一次输出为准，脚本中途仍可能显示 SwiftShader。实机参考：

```text
GLES: Mesa, zink Vulkan 1.2(PowerVR Apple A9 (IMAGINATION_OPEN_SOURCE_MESA)), OpenGL ES 3.1 Mesa 27.0.0-devel
```

## 5. 功能展示

每个镜头完成后再执行下一条命令，也可以直接在手机上操作。

**关于本机**：展示 Android 17、LineageOS 24 和定制设备详情页。

```bash
adb shell am start -a android.settings.DEVICE_INFO_SETTINGS
```

**Wi-Fi**：扫描、连接并打开网页。拍摄前隐藏私人热点信息。

```bash
adb shell am start -a android.settings.WIFI_SETTINGS
```

**蓝牙**：展示开关和设备扫描。没有实际配对时不要标注配对成功。

```bash
adb shell am start -a android.settings.BLUETOOTH_SETTINGS
```

**SnowCam 2.0**：关闭手电，竖持手机，对准有文字的物体。打开九宫格，按音量键拍照，点左下角回看，轻触返回。展示照片方向与公共目录。

```bash
adb shell am start -n com.snowcastle.snowcam/.MainActivity
```

拍完再运行：

```bash
adb shell ls -lh /sdcard/DCIM/SnowCam/
```

**mpv 播放与外放**：全屏播放，调整音量、拖动进度条，再切换多任务。若命令未打开视频，从 mpv 内选择 Movies 下的同名文件。这里展示 GPU 渲染和音频输出，不代表硬件视频解码。

```bash
adb shell am start -a android.intent.action.VIEW \
  -d file:///sdcard/Movies/badapple_shadow.mp4 \
  -t video/mp4 -p is.xyz.mpv
```

## 6. 收尾：证明重启前后文件一致

回到第 1 节的同一终端：

```bash
after_boot=$(adb shell cat /proc/sys/kernel/random/boot_id)
after_sha=$(adb shell sha256sum /data/local/tmp/persist-test/test.bin)
printf 'Before: %s\nAfter:  %s\n' "$before_boot" "$after_boot"
printf '%s\n' "$before_sha" "$after_sha"
if [ -n "$before_boot" ] && [ -n "$after_boot" ] && [ "$before_boot" != "$after_boot" ] &&
   [ -n "$before_sha" ] && [ "$before_sha" = "$after_sha" ]; then
    adb shell 'cd /data/local/tmp/persist-test && sha256sum -c checksum.txt'
else
    echo "请核对启动 ID、校验值和终端会话，本次暂不判定通过"
fi
```

验收：启动 ID 不同、两次 SHA256 一致、显示 `test.bin: OK`。最后回到设备详情页，定格几秒。若要重拍，回到第 1 节，重新记录基线并在重启前清除标志。
