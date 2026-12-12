# snowcastle-android

iPhone 6s Plus 运行 LineageOS 24（Android 17）的移植项目。

- 设备：iPhone 6s Plus
- SoC：Apple A9（TSMC S8003）
- 型号：iPhone8,2
- 设备树代号：snowcastle（LineageOS 使用，不是 Apple 型号）
- 内核：HoolockLinux 7.3.0-rc1+，16K 页
- 系统：自编译 system / vendor / vendor_dlkm


## 发布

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
