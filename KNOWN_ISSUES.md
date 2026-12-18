# 第一版已知问题

本版本是 LineageOS 24 在 iPhone 6s Plus 上的第一个可启动构建。系统可以启动并使用大部分界面，但以下功能受限。

## 1. 触摸和音频失效（重要）

**现象**：

- 触摸屏无响应
- 音频（Android 播放器）无声

**原因**：

`vendor_dlkm.img` 里的内核模块是用本项目内核源码编译的，与设备上运行的内核的 `struct module` 布局不一致。内核拒绝加载：

```
module apfs: .gnu.linkonce.this_module section size must match the
kernel's built struct module size at run time
insmod: failed to load ...: Exec format error
```

**临时解决**：

使用随附的预编译模块包（`scripts/modules/`，已用本设备内核验证），通过 `enable-wifi-bt.sh` 或 `enable-wifi-bt.ps1` 加载。

**根治**：

需要用本项目编译的 Linux 内核镜像替换 boot blob 里的内核，使内核与模块同源。

## 2. GPU 库重启丢失

`/data` 挂载为 tmpfs，重启后 `/data/local/tmp/gpu` 被清空，SurfaceFlinger 退回 SwiftShader（界面可用但动画/模糊效果异常）。

每次启动后运行：

```bash
./scripts/setup-android.sh
# 或 Windows: powershell -ExecutionPolicy Bypass -File scripts\setup-android.ps1
```

脚本会重新部署 Mesa zink + PowerVR 驱动。

## 3. Wi-Fi 与蓝牙需要手动启用

内核模块可以加载（使用随附模块包），但需要手动运行：

```bash
./scripts/enable-wifi-bt.sh
# Windows: powershell -ExecutionPolicy Bypass -File scripts\enable-wifi-bt.ps1
```

脚本会加载 Wi-Fi（`wlan0`）与蓝牙（`hci0`）驱动、挂载固件。重启后需要重新执行。

## 3.1 Wi-Fi / 蓝牙的开机自动加载（已定位，非 HAL 问题）

Wi-Fi 与蓝牙的驱动、固件都是好的，Android 里的设置也能正常使用（原包和早期镜像开机自动加载后即可连接 Wi-Fi、使用蓝牙）。

`v1.1.0` 需要手动跑 `enable-wifi-bt.sh` 的原因只是**开机链里没加载 Wi-Fi/蓝牙模块**：`snowcastle_postboot.sh` 只加载音频模块，`modules.load.normal` 只剩 9 行；早期镜像的 `modules.load.normal` 有 42 行（含 brcmfmac/蓝牙），开机即自动加载。

修复：把 `enable-wifi-bt.sh` 里的 insmod 链加进 `snowcastle_postboot.sh`（或恢复 `modules.load.normal` 自动加载），即可重启后直接可用。原包镜像里也没有独立的 `android.hardware.wifi` HAL 服务，说明这套栈不需要额外 vendor HAL，之前“缺 HAL”的判断不成立。

## 4. 数据不持久化

`androidboot.mount_userdata=tmpfs`，所有应用数据、设置、安装在重启后清空。

## 5. 首次启动较慢

首次启动需要初始化系统服务，约 1 到 3 分钟。之后启动会快一些。

## 9. 音频现状（2026-12-12 实测）

iPhone 6s Plus 有三路音频输出，当前状态：

| 输出 | 硬件 | 状态 |
|---|---|---|
| 扬声器（cs35l19） | card 0，单声道 48000Hz S16_LE | 可用（tinyplay 直连） |
| 耳机（cs42l71） | card 1，立体声 8000-48000Hz | 可用（tinyplay 直连） |
| 听筒（cs42l71 Receiver） | card 1 的 Receiver 输出 | 未路由（DAPM 路径未连接） |

Android 播放器（Auxio 等）还无法外放：HAL 的 `AugmentCapabilities` 把所有输出设备的最大声道数强制提升到 2，但 alsa-lib 的 plug 层只能转换格式和采样率，不能改变声道数。结果是 HAL 用立体声打开单声道的扬声器 PCM，报 `set_channels(2): Invalid argument`。

### 手动播放音乐（扬声器）

```sh
# 转成单声道 WAV（扬声器只支持单声道）
ffmpeg -i song.mp3 -ar 48000 -ac 1 /tmp/song.wav
adb push /tmp/song.wav /data/local/tmp/
# 音量最大
adb shell 'tinymix2 -D 0 set "Speaker Volume" 204'
# 播放到扬声器
adb shell 'tinyplay2 /data/local/tmp/song.wav -D 0 -d 0'
```

### 手动播放音乐（耳机）

```sh
# 耳机支持立体声，直接用原文件
adb shell 'tinyplay2 /data/local/tmp/song.wav -D 1 -d 0'
```

### 声卡顺序

Android 的 HAL 把 Speaker 端点映射到 card 0。如果开机后 Speaker 不是 card 0，需要调整（先停 audioserver 再重绑，否则会卡死内核）：

```sh
adb shell 'stop audioserver; sleep 2
echo sound-headset > /sys/bus/platform/drivers/asoc-simple-card/unbind
echo sound-speaker > /sys/bus/platform/drivers/asoc-simple-card/unbind
sleep 1
echo sound-speaker > /sys/bus/platform/drivers/asoc-simple-card/bind
sleep 1
echo sound-headset > /sys/bus/platform/drivers/asoc-simple-card/bind
start audioserver'
```

### 排查命令

```sh
# 每条 PCM 支持的格式/采样率/声道
adb shell 'tinypcminfo2 -D 0 -d 0'
# 声卡列表
adb shell 'cat /proc/asound/cards'
# 混音控件
adb shell 'tinymix2 -D 0 controls'
```

## 10. 相机现状（2026-12-16）

后置摄像头已出图，但**系统相机 App 还看不到相机**：

- 需要刷入 Orchard 内核 blob（`m1n1-boot-n66m-orchard.bin`）——原包内核的 dtb 没有 ISP 节点、缺 antigua 相机供电驱动
- 相机模块（`mc`/`videodev`/`videobuf2-*`/`t8010_isp`）与固件 `apple/isp-s8000.bin` 目前要手动加载（`camera-kit` 的 `run-camera.sh`）；`/data` 是 tmpfs，重启后需重跑
- 只带了一个直连 V4L2 的小 App（SnowCam）；AOSP Camera2 HAL / external camera provider 尚未做
- 前置摄像头（`/dev/video1`）能 probe、STREAMON，但收不到帧
- torch 开启时与抓帧冲突（REQBUFS busy）
- 固化到 vendor 的计划见 `docs/CAMERA.md`
