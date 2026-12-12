# snowcastle-android

在 **iPhone 6s Plus**（Apple A9，TSMC S8003，型号 iPhone8,2 / N66m）上运行 **LineageOS 24（Android 17）** 的移植改动与配套工具。

> `snowcastle` 是 LineageOS 设备树里给这台设备的移植代号（`device/apple/snowcastle`），不是 Apple 的官方型号。

本仓库收录三类内容：

| 目录 | 说明 |
|---|---|
| `about-md3e/` | 一个 Material 3 Expressive 风格的「关于本机」独立 App（Compose + material3 1.5.0-alpha25），带 GitHub 链接、形状 morph 动画、ButtonGroup、FloatingToolbar |
| `patches/` | 让 LineageOS 24 在 snowcastle 上编译通过的源码补丁（device tree、Settings、内核 config、soong 等） |
| `scripts/` | 构建 / 监控 / 推送 / 启动的辅助脚本 |
| `screenshots/` | 效果截图 |

## 效果

| 关于本机（M3E） | 详情页 |
|---|---|
| ![](screenshots/about-m3e-final.png) | ![](screenshots/about-scroll2.png) |

## patches 说明

| 文件 | 作用 |
|---|---|
| `0001-device-snowcastle.patch` | device tree 补丁：`hKernelFWExtractor`/`plooshfinder` Soong 模块、`makez2fw` 源码整理、ipsw prebuilt 的 16K 页对齐修复 |
| `0002-settings-about-github.patch` | 系统设置「关于本机」增加「移植者 / GitHub / 系统定制」条目 |
| `0003-external-zstd-visibility.patch` | `libzstd` 对 vendor 可见（generic_init 依赖） |
| `0004-soong-gomemlimit.patch` | Soong 构建限制内存（15 GB 主机防 OOM） |
| `0005-linux-apfs-rw-build.patch` | APFS 内核模块的 genver/Makefile 修复 |
| `0006-kernel-localversion-empty.patch` | 内核 `CONFIG_LOCALVERSION` 置空，使模块 vermagic 与设备内核匹配 |
| `1001-kernel-HoolockLinux-android.patch` | HoolockLinux 内核的 Android 补丁 |
| `1002-linux-apfs-rw-makefile.patch` | linux-apfs-rw Makefile 修复 |

## about-md3e 编译

```bash
cd about-md3e
./gradlew :app:assembleDebug
# 产物：app/build/outputs/apk/debug/app-debug.apk
```

依赖：AGP 9.3.1、Kotlin 2.4.10、Compose BOM 2026.06.01、material3 1.5.0-alpha25。

## scripts 说明

| 脚本 | 作用 |
|---|---|
| `a17tool` | 总控命令（status/build/push/boot/adb/audio/...） |
| `build.sh` | 构建（默认 `m systemimage`，带内存守护） |
| `boot.sh` | DFU → palera1n → pongoOS → bootm 启动链 |
| `push-built.sh` | 通过 iOS SSH 推送镜像到 `/private/preboot/android` |
| `env.sh` | 构建环境（工具链、代理、分区方案） |

## 设备状态

- 内核：HoolockLinux 7.3.0-rc1+（16K 页）
- 系统：LineageOS 24.0（Android 17），自编译 system/vendor/vendor_dlkm
- GPU：Mesa zink + PowerVR（A9）
- 触摸：apple-z2
- 已知待办：Wi-Fi HAL 缺失、内核模块 vermagic 匹配修复中
