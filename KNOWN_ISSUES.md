# 第一版已知问题

本版本是 LineageOS 24 在 iPhone 6s Plus 上的第一个可启动构建。系统可以启动并使用大部分界面，但以下功能受限。

## 1. 触摸和音频失效（重要）

**现象**：

- 触摸屏无响应
- 音频无声

**原因**：

`vendor_dlkm.img` 里的内核模块是用本项目内核源码编译的，与设备上运行的原始内核（原包 `Image.73gpu`）的 `struct module` 布局不一致。内核拒绝加载：

```
module apfs: .gnu.linkonce.this_module section size must match the
kernel's built struct module size at run time
insmod: failed to load ...: Exec format error
```

**临时解决**：

换回原包自带的 `vendor_dlkm.img`（512 MiB ext4），触摸和音频模块即可加载：

```sh
# iOS 侧（root）
cd /private/preboot/android
cp -a vendor_dlkm.img vendor_dlkm.img.new-build
cp -a vendor_dlkm.img.prev vendor_dlkm.img   # 若之前备份过
```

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

## 3. Wi-Fi 不可用

设备树没有 vendor Wi-Fi HAL（`android.hardware.wifi.IWifi`），`wlan0` 不会出现。需要补 AOSP reference HAL 并启用 `brcmfmac`。

## 4. 数据不持久化

`androidboot.mount_userdata=tmpfs`，所有应用数据、设置、安装在重启后清空。

## 5. 首次启动较慢

首次启动需要初始化系统服务，约 1 到 3 分钟。之后启动会快一些。
