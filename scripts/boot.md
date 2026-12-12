# 启动流程

## 前提

- 设备为 iPhone 6s Plus（iPhone8,2 / N66m），iOS 版本支持 checkm8
- 主机已安装 `palera1n`、`pongoterm`、`adb`
- 镜像已放入 iOS 的 `/private/preboot/android/`（`system.img`、`vendor.img`、`vendor_dlkm.img`）

## 步骤

### 1. 进入 DFU

1. 长按电源键和 Home 键 10 秒，屏幕变黑后松手
2. 保持按住 Home 键，松开电源键，继续按 10 秒
3. 电脑确认：

```bash
lsusb | grep 05ac     # 应显示 05ac:1227（DFU）
```

### 2. 加载 pongoOS

```bash
sudo palera1n -l -p -k Pongo.bin
```

确认设备进入 pongoOS：

```bash
lsusb | grep 05ac     # 应显示 05ac:4141
```

### 3. 发送启动 blob

```bash
sudo pongoterm
# 进入 pongoOS shell 后：
/send /path/to/m1n1-boot-n66m-audio2.bin
bootm
```

`bootm` 后 pongoterm 可能报 `USB error: LIBUSB_ERROR_IO`，这是 pongoOS 跳转时的正常断开，可以忽略。

### 4. 等待 Android

```bash
adb wait-for-device
adb shell getprop sys.boot_completed   # 等到输出 1
```

### 5. 部署运行环境

```bash
./setup-android.sh
# 或 Windows
powershell -ExecutionPolicy Bypass -File setup-android.ps1
```

## Windows 说明

Windows 无法直接使用 Linux 版 `palera1n` 和 `pongoterm`：

- 从 checkra1n / palera1n 官方获取 Windows 版二进制
- 或使用 WSL 运行 Linux 版
- `adb` 与 `setup-android.ps1` 在 Windows 下可直接运行
