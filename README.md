# snowcastle-android

iPhone 6s Plus / iPhone 6s 运行 LineageOS 24（Android 17）的移植项目。

- 设备：iPhone 6s Plus（N66m）/ iPhone 6s（N71）
- SoC：Apple A9（S8003 / S8000）
- 型号：iPhone8,2 / iPhone8,1
- 设备树代号：snowcastle（LineageOS 使用，不是 Apple 型号）
- 内核：**OrchardLinux 7.3.0-rc1+**（HoolockLinux 衍生，与原始包同源），16K 页
- 系统：自编译 system / vendor / vendor_dlkm


## 发布

### v1.2.1（2026-12-26）— 16 GiB 持久化 /data + 音频/Wi-Fi/蓝牙/相机冷启动固化

- **16 GiB 原生持久化 `/data`**：`APFSContainerResize` + `gdisk`（4K 扇区）在 iOS 内部 NAND 划出 `nvme0n1p2`（64 MiB `metadata`）+ `nvme0n1p3`（15.9 GiB `userdata`）；启动参数 `androidboot.mount_userdata=std_parts`；iOS APFS 容器保持只读（43.6 GiB，仍可正常启动）。操作步骤与风险见 [docs/PERSISTENCE.md](docs/PERSISTENCE.md)
- **音频冷启动**：postboot 重置 `firmware_class.path=/vendor/firmware` 后再载音频链（修复 v1.2.0 音频无声）；Audio HAL 加 stereo→mono 下混，Android 播放器/mpv 可外放
- **Wi-Fi / 蓝牙冷启动**：`snowcastle_boot.sh` 预载 `rfkill`+`cfg80211`；postboot 以 `drivers_autoprobe=0` 顺序载入 `brcmfmac` 链再 `bind`（不再 `unbind`，修复整机卡死）；`wlan0`/`hci0` 开机即用
- **相机固化**：`t8010_isp` 等 6 个模块 + `isp-s8000.bin` 进 vendor，postboot 自动加载 + `chmod 666 /dev/video*`；与音频/Wi-Fi/蓝牙同机共存
- **SnowCam 2.0**：竖屏 720×1280、定时/九宫格/音量键快门、保存到 `/sdcard/DCIM/SnowCam/`
- **Tux 启动 logo**（`fbcon=nodefer`）、`nbd.nbds_max=0`
- **下载（GitHub Releases）**：[m1n1-boot-n66m-orchard-persist.bin](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.1/m1n1-boot-n66m-orchard-persist.bin) · [vendor.img](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.1/vendor.img) · [vendor_dlkm.img](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.1/vendor_dlkm.img) · [SnowCam-2.0.apk](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.1/SnowCam-2.0.apk) · [RELEASE_NOTES-v1.2.1.md](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.1/RELEASE_NOTES-v1.2.1.md)
- `system.img` 沿用 v1.1.0（`fbd86752…`）；`vendor.img` = `5f9b8fed…`；`vendor_dlkm.img` = 相机版 `01a478b7…`；blob = `e65c4d69…`（= `v121-persist-log4-blob.bin`）
- 文档：[docs/PERSISTENCE.md](docs/PERSISTENCE.md)（分区与回滚）、[docs/FILMING.md](docs/FILMING.md)（实机拍摄/验收流程）
- 已知限制：`/data/postboot.done` 在持久化后跨重启保留，**第 2 次启动起 postboot 会跳过**（音频/Wi-Fi/相机模块不自动加载）→ 重启前 `rm -f /data/postboot.done`；Camera2 HAL、前置相机、GPU 自启仍未完成。详见 [KNOWN_ISSUES.md](KNOWN_ISSUES.md)

### v1.2.0（2026-12-16）— 相机 bring-up + Orchard 内核

- **后置相机出图**：mainline `t8010_isp` 驱动（Orchard 树）+ `apple/isp-s8000.bin` 固件 → `/dev/video0` 1280×720 NV12 抓帧成功
- **Orchard 内核重建**：`m1n1-boot-n66m-orchard.bin`（OrchardLinux 源码 + 原包 config + APFS + Orchard 树编的 `s8003-n66m.dtb`）；`uname -r` = `7.3.0-rc1+`
- **SnowCam**：极简 V4L2 相机 App（全屏预览，轻触存 JPEG），源码 `snowcam/`，APK 随 release
- **camera-kit**：模块（6 个 .ko）+ 固件 + SnowCam + camtest + `run-camera.sh` 一键部署
- **下载（GitHub Releases）**：[m1n1-boot-n66m-orchard.bin](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/m1n1-boot-n66m-orchard.bin) · [camera-kit-20261216.zip](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/camera-kit-20261216.zip) · [SnowCam.apk](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/SnowCam.apk) · [RELEASE_NOTES-v1.2.0.md](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/RELEASE_NOTES-v1.2.0.md) · [boot-kit-linux.zip](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/boot-kit-linux.zip) · [push-images-wsl.sh](https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/push-images-wsl.sh)
- 镜像沿用 v1.1.0 的 system / vendor / vendor_dlkm；相机固化到 vendor 的计划见 [docs/CAMERA.md](docs/CAMERA.md)
- 已知：前置 `/dev/video1` 无帧；Camera2 HAL 未做；torch 与抓帧互斥

### v1.1.0（2026-12-13）

- **音频链路开机自动**：`vendor/mods` 内置 39 个音频相关模块，`snowcastle_postboot.sh` 开机按序加载并设置 Speaker Volume
- **设备详情页**：设置 → 关于手机 → 设备详情（hero 卡 + 系统/硬件/移植三组卡片）
- **完整 system.img**（2026-12-13 构建）
- **iPhone 6s（N71 / S8000）支持**：`m1n1-boot-n71-6s.bin`（n71 设备树）、`vendor-6s.img`（N71 触摸固件 + albarossa Wi-Fi 固件）、`FOR-TESTER-*.md` 测试说明
- 工具：`boot-kit-linux.zip`（WSL/Linux 启动链，含 palera1n/Pongo.bin/pongoterm/pongo_send.py；v1.2.0 已上传）、`pongo_term_windows.py`（Windows 原生 PongoOS 终端，不用 WSL，见 [docs/WINDOWS-BOOT.md](docs/WINDOWS-BOOT.md)）、`pongo_send_windows.py`
- `m1n1-boot-n66.bin`（6s Plus 三星版）

已知问题见 [KNOWN_ISSUES.md](KNOWN_ISSUES.md)。

### v1.0.0（2026-12-12）

第一版可启动构建。

- `snowcastle-images-20261212.tar.gz`：system.img、vendor.img、vendor_dlkm.img
- `Settings.apk`：带「移植者 / GitHub / 系统定制」条目的系统设置
- `about-md3e.apk`：Material 3 Expressive 关于本机
- `scripts-20261212.tar.gz`：部署与启动脚本

已知问题见 [KNOWN_ISSUES.md](KNOWN_ISSUES.md)。

## 目录

| 目录 | 内容 |
|---|---|
| `about-md3e/` | Material 3 Expressive 风格「关于本机」独立 App |
| `snowcam/` | 极简 V4L2 相机 App（SnowCam）源码与构建脚本 |
| `kernel/` | OrchardLinux 内核 + 原包 config 的复现材料与构建脚本 |
| `docs/` | Pages 站点、[相机 bring-up / vendor 固化计划](docs/CAMERA.md)、[Windows 原生启动（不用 WSL）](docs/WINDOWS-BOOT.md)、[持久化 /data 分区](docs/PERSISTENCE.md)、[实机拍摄手册](docs/FILMING.md) |
| `abi/` | 研究实验：在 XNU 宿主上解释执行 AArch64 Linux ELF 的 ABI 运行器（非产品路径） |
| `patches/` | 让 LineageOS 24 在 snowcastle 上编译通过的源码补丁 |
| `scripts/` | 构建、监控、推送、启动脚本（含 Windows 原生 `pongo_term_windows.py`） |
| `screenshots/` | 效果截图 |

## 效果

| 关于本机（M3E） | 详情页 |
|---|---|
| ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/about-m3e-final.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/about-scroll2.png) |

2026-12-16 实拍（Android 17 / Orchard 内核 / GPU 已加载）：

| 桌面 | 关于手机 | 设备详情 |
|---|---|---|
| ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-home.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-about.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-details1.png) |

| 设备详情（硬件/移植） | 应用抽屉（含 SnowCam） | 关于手机（Build） |
|---|---|---|
| ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-details2.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-apps.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/shot-about2.png) |

## 相机

后置摄像头已通过 mainline ISP 出图（2026-12-16）：OrchardLinux 内核（原包 config 基线）+ Orchard 树编的 dtb（含 ISP/DART 节点）+ `t8010_isp.ko` + `apple/isp-s8000.bin` → `/dev/video0`。配套小 App **SnowCam**（`snowcam/`）可全屏预览并点按存 JPEG。

| SnowCam 预览 | V4L2 抓帧 |
|---|---|
| ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/snowcam-preview.png) | ![](https://cdn.cn-sy1.rains3.com/snowcastle/img/snowcam-photo.jpg) |

完整记录、限制与 **固化到 vendor 的计划** 见 [docs/CAMERA.md](docs/CAMERA.md)。

## 补丁

| 文件 | 作用 |
|---|---|
| `0001-device-snowcastle.patch` | device tree：hKernelFWExtractor/plooshfinder Soong 模块、makez2fw 源码整理、ipsw prebuilt 16K 页对齐 |
| `0002-settings-about-github.patch` | 系统设置「关于本机」增加移植者、GitHub、系统定制条目 |
| `0003-external-zstd-visibility.patch` | libzstd 对 vendor 可见（generic_init 依赖） |
| `0004-soong-gomemlimit.patch` | Soong 构建限制内存（15 GB 主机防 OOM） |
| `0005-linux-apfs-rw-build.patch` | APFS 内核模块 genver/Makefile 修复 |
| `0006-kernel-localversion-empty.patch` | 内核 CONFIG_LOCALVERSION 置空，使模块 vermagic 与设备内核匹配 |
| `1001-kernel-HoolockLinux-android.patch` | HoolockLinux 内核 Android 补丁 |
| `1002-linux-apfs-rw-makefile.patch` | linux-apfs-rw Makefile 修复 |

## 内核构建

内核用 [OrchardLinux](https://github.com/OrchardLinux/linux) 源码树（HoolockLinux 的衍生分支，与原始包的 `Image.73gpu` 同源，含完整 A9 驱动：PCIe H9P / DART / NVMe ANS / ISP / SIO 音频 / DRM），配**原包内核的 config** 编译。复现材料与脚本在 [`kernel/`](kernel/)：

- `kernel/orchard-orig.config`（原包 IKCONFIG，5,833 符号）、`kernel/ramdisk-gpu.cpio`（内建 initramfs）、`kernel/fs-apfs.tar.gz`（Orchard 树缺 APFS）、`kernel/orchard-m1n1.bin`、`kernel/bootargs.bin`
- `kernel/build-orchard.sh`：下载 Orchard 源码 → 加 APFS → 改 `INITRAMFS_SOURCE`、`LOCALVERSION="+"`、`APFS_FS=y` → `make Image` + `dtbs`
- `kernel/pack-blob.sh`：`m1n1 + bootargs + dtb + Image` → `m1n1-boot-n66m-orchard.bin`
- **dtb 必须用 Orchard 树编的**（`apple,s8003-pcie` + `phy-ip`，含 ISP/DART 节点）；旧 dtb 配新内核会 NVMe I/O error

配置与原包 config 相比仅剩 7 个工具链特性符号差异（clang 版本不同）。

## 编译 about-md3e

```bash
cd about-md3e
./gradlew :app:assembleDebug
```

依赖：AGP 9.3.1、Kotlin 2.4.10、Compose BOM 2026.06.01、material3 1.5.0-alpha25。

## 脚本

| 脚本 | 作用 |
|---|---|
| `a17tool` | 总控命令 |
| `build.sh` | 构建（默认 m systemimage，带内存守护） |
| `boot.sh` | DFU、palera1n、pongoOS、bootm 启动链 |
| `push-built.sh` | 通过 iOS SSH 推送镜像到 /private/preboot/android |
| `env.sh` | 构建环境（工具链、代理、分区方案） |
| `setup-android.sh` | 部署 GPU / 触摸 / 应用（Linux） |
| `setup-android.ps1` | 部署 GPU / 触摸 / 应用（Windows） |
| `enable-wifi-bt.sh` | 启用 Wi-Fi / 蓝牙 / 触摸模块（Linux） |
| `enable-wifi-bt.ps1` | 启用 Wi-Fi / 蓝牙 / 触摸模块（Windows） |
