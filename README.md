# snowcastle-android

iPhone 6s Plus / iPhone 6s 运行 LineageOS 24（Android 17）的移植项目。

- 设备：iPhone 6s Plus（N66m）/ iPhone 6s（N71）
- SoC：Apple A9（S8003 / S8000）
- 型号：iPhone8,2 / iPhone8,1
- 设备树代号：snowcastle（LineageOS 使用，不是 Apple 型号）
- 内核：**OrchardLinux 7.3.0-rc1+**（HoolockLinux 衍生，与原始包同源），16K 页
- 系统：自编译 system / vendor / vendor_dlkm


## 发布

### v1.1.0（2026-12-13）

- **音频链路开机自动**：`vendor/mods` 内置 39 个音频相关模块，`snowcastle_postboot.sh` 开机按序加载并设置 Speaker Volume
- **设备详情页**：设置 → 关于手机 → 设备详情（hero 卡 + 系统/硬件/移植三组卡片）
- **完整 system.img**（2026-12-13 构建）
- **iPhone 6s（N71 / S8000）支持**：`m1n1-boot-n71-6s.bin`（n71 设备树）、`vendor-6s.img`（N71 触摸固件 + albarossa Wi-Fi 固件）、`FOR-TESTER-*.md` 测试说明
- 工具：`boot-kit-linux.zip`（WSL/Linux 启动链）、`pongo_send_windows.py`（Windows 发送 blob）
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
| `patches/` | 让 LineageOS 24 在 snowcastle 上编译通过的源码补丁 |
| `scripts/` | 构建、监控、推送、启动脚本 |
| `screenshots/` | 效果截图 |

## 效果

| 关于本机（M3E） | 详情页 |
|---|---|
| ![](screenshots/about-m3e-final.png) | ![](screenshots/about-scroll2.png) |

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

内核改用 [OrchardLinux](https://github.com/OrchardLinux/linux) 源码树（HoolockLinux 的衍生分支，与原始包的 `Image.73gpu` 同源，含完整 A9 驱动：PCIe H9P / DART / NVMe ANS / ISP / SIO 音频 / DRM），配**原包内核的 config**（从 `Image.73gpu` 的 IKCONFIG 提取）编译：

- 只改两处：`CONFIG_INITRAMFS_SOURCE` → 从原包内核提取的 `ramdisk-gpu.cpio`；`CONFIG_LOCALVERSION="+"`（uname/vermagic = `7.3.0-rc1+`，与原包内核一致）
- `fs/apfs` 不在 Orchard 树上，取自 linux-apfs-rw 并接到 `fs/Kconfig`、`fs/Makefile`

```bash
# 1. 原包 config + 两处修改
scripts/config --file .config --set-str INITRAMFS_SOURCE "$PWD/ramdisk-gpu.cpio"
scripts/config --file .config --set-str LOCALVERSION "+"
make olddefconfig && make -j8 Image
# 2. blob = m1n1 + bootargs + dtb + Image
```

配置与原包 config 相比仅剩 7 个工具链特性符号差异（clang 版本不同）；后续「一点一点加」相机等新驱动。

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
