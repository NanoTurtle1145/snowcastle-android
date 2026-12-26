# 相机 bring-up 记录与固化计划

> 2026-12-16，iPhone 6s Plus（TSMC S8003 / n66m）。
> 结论：**后置摄像头已出图**——mainline `t8010_isp` 驱动（OrchardLinux 树）+ `apple/isp-s8000.bin` 固件，V4L2 抓帧正常；`/dev/video0`（后置）、`/dev/video1`（前置，未出帧）。
>
> **2026-12-26 更新（v1.2.1）**：相机 6 个模块与 `isp-s8000.bin` 已固化进 `vendor.img`（`/vendor/mods`、`/vendor/firmware/apple`），由 `snowcastle_postboot.sh` 开机自动加载并 `chmod 666 /dev/video*`；下文第 1–2 节的手工 insmod/固件路径步骤仅作 bring-up 记录与排错参考，正常使用不需要。系统相机仍不可用（Camera2 HAL 未做）。

## 下载（GitHub Releases）

| 文件 | 链接 |
|---|---|
| `m1n1-boot-n66m-orchard.bin` | https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/m1n1-boot-n66m-orchard.bin |
| `camera-kit-20261216.zip` | https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/camera-kit-20261216.zip |
| `SnowCam.apk` | https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/SnowCam.apk |
| `RELEASE_NOTES-v1.2.0.md` | https://github.com/NanoTurtle1145/snowcastle-android/releases/download/v1.2.0/RELEASE_NOTES-v1.2.0.md |

GitHub Release 页面：https://github.com/NanoTurtle1145/snowcastle-android/releases/tag/v1.2.0

## 1. 当前进展

| 项 | 状态 |
|---|---|
| 内核 | OrchardLinux 源码 + 原包 config（7.3.0-rc1+，24,160,768 B），用 Orchard 树编的 `s8003-n66m.dtb`（含 ISP/DART 节点）可启动 Android |
| ISP 驱动 | `t8010_isp.ko`（从 Orchard 树按原包 config 编，带 A9 `apple,s8000-isp` 支持；原包 vendor_dlkm 里的旧版只支持 A10）probe 成功：`rear camera: video0` / `front camera: video1` |
| 固件 | `apple/isp-s8000.bin`（2,543,624 B，从 iOS 提取）；`isp-s8000-set-*.bin` 可选 tuning 缺失 → `default tuning`，能出图 |
| 后置抓帧 | `S_FMT 1280x720 NV12` → `REQBUFS 4` → `STREAMON` → `DQBUF` 正常，实测出图（1280×720、1920×1080、640×480 等） |
| 前置 | `/dev/video1` probe、`STREAMON` 成功但 0 帧（poll 超时，dmesg 无报错）——待查 |
| 应用 | `SnowCam`（本仓库 `snowcam/`）：2.0 竖屏预览与 DCIM 保存；上面的 v1.2.0 下载仍为旧版 |
| Camera2 / 系统相机 | 未做：cameraserver 目前 0 个相机（无 provider/HAL），系统也无相机 App |

当前手动步骤（重启后丢失，因为 `/data` 是 tmpfs）：

1. 刷入 blob `m1n1-boot-n66m-orchard.bin`（orchard m1n1 + 原包 bootargs + Orchard `s8003-n66m.dtb` + Orchard Image）
2. `insmod`：`mc` → `videodev` → `videobuf2-common` → `videobuf2-memops` → `videobuf2-v4l2` → `t8010_isp`
3. 固件 `isp-s8000.bin` 放到 `/data/local/tmp/fw/apple/`，`echo -n /data/local/tmp/fw > /sys/module/firmware_class/parameters/path`
4. `chmod 666 /dev/video0`，`adb install SnowCam.apk`

## 2. 固化到 vendor 的计划

目标：**重启后零手动步骤**——Android 启动完，模块/固件/权限自动就绪，SnowCam 在应用列表里可直接用。

### 2.1 模块 → `/vendor/mods/`

把 Orchard 树编出的 6 个 `.ko` 放进 `/vendor/mods/`（与现有 39 个音频模块同目录、同一加载机制）：

```
mc.ko  videodev.ko  videobuf2-common.ko  videobuf2-memops.ko  videobuf2-v4l2.ko  t8010_isp.ko
```

- vermagic `7.3.0-rc1+`，与 Orchard 内核同源（原包 config 基线）
- 不放 `vendor_dlkm`：v1.1.0 的 dlkm 是 HoolockLinux 树混编模块（`struct module` 布局不匹配已有前科）；`vendor/mods` 是被验证过的机制
- 依赖的内核侧（regulator/antigua cam rails、DART、PCIe、NVMe）在原包 config 中均为 built-in，无需额外模块

### 2.2 固件 → `/vendor/firmware/apple/isp-s8000.bin`

- bootargs 已有 `firmware_class.path=/vendor/firmware/`，驱动 `request_firmware("apple/isp-s8000.bin")` 直接命中
- 可选：`isp-s8000-set-9611_01.bin`（后置）/ `isp-s8000-set-1421_01.bin`（前置）tuning setfile 从 iOS 提取后放同目录（缺省 default tuning 也能出图）

### 2.3 启动脚本 → `snowcastle_postboot.sh`

现有 `vendor.snowcastle_postboot`（`sys.boot_completed=1`）里在音频模块之后追加（保持依赖顺序）：

```sh
for m in mc videodev videobuf2-common videobuf2-memops videobuf2-v4l2 t8010_isp; do
  insmod /vendor/mods/$m.ko
done
```

`t8010_isp.ko` insmod 即 probe（`/dev/video0/1` 出现）。若加载太早导致固件/供电未就绪，可在脚本里加重试。

### 2.4 设备节点权限

- 默认 `/dev/video*` 为 `0660 media camera`；Camera2 provider 以 `cameraserver`（group camera）运行 → 0660 足够
- SnowCam 是普通应用 uid → 需要 0666：
  - 推荐：`/vendor/etc/ueventd.rc`（或 `ueventd.snowcastle.rc`）加 `/dev/video*   0666   media   camera`
  - 临时：postboot 脚本里 `chmod 666 /dev/video0 /dev/video1`

### 2.5 SnowCam 固化

- 方案 A（推荐）：device tree 加 prebuilt，`PRODUCT_COPY_FILES` 到 `/system/product/app/SnowCam/SnowCam.apk`，重编 system.img（或先用 prebuilt 模块直接进 product）
- 方案 B（不动 system）：APK 放 `/vendor/...`，postboot 里 `pm install`（需等 PackageManager 就绪，可重试）——重启自恢复，但不如系统 App 干净

### 2.6 内核 blob（boot 侧，不在 vendor）

- 必须用 Orchard blob：m1n1 + 原包 bootargs + **Orchard 树编的 dtb** + Orchard Image
  - 旧 dtb（`apple,s8000-pcie`、无 `phy-ip`）配新内核 → NVMe I/O error、APFS 挂不上
  - 旧 dtb 无 ISP/DART 节点 → 相机不 probe
- 6s（n71）：用同一 Orchard 源码/配置编 `s8000-n71.dtb`（platform-id 0x88）再打包 blob；模块/固件相同

### 2.7 重建 vendor.img 的流程

1. 改 `device/apple/snowcastle/`：`configs/scripts/snowcastle_postboot.sh`（加 insmod）、`prebuilts/firmware/apple/isp-s8000.bin`、`prebuilts/mods/` 或直接放进 `out/target/product/snowcastle/vendor/` staging
2. 手工更新 staging（`out/target/product/snowcastle/vendor/`）：加 `mods/*.ko`、`firmware/apple/isp-s8000.bin`、改 `bin/snowcastle_postboot.sh`、`etc/ueventd*.rc`
3. 同步 `obj/PACKAGING/vendor_intermediates/file_list.txt`（新增条目）与 `vendor_image_info.txt`（erofs blocksize 16384、lz4hc,9、vendor_selinux_fc）
4. `build_image` 重建 `vendor.img`（v1.1.0 同参数），推送 iOS preboot → 重启验证

### 2.8 验证清单

1. 重启后：`ls -l /dev/video0`（存在、权限正确）、`lsmod | grep t8010_isp`、`dmesg | grep -E "t8010-isp|rear camera"`
2. `cat /sys/module/firmware_class/parameters/path` 应为 `/vendor/firmware/`（bootarg 默认）
3. 打开 SnowCam 2.0：确认竖屏方向，按快门保存 JPEG → `/sdcard/DCIM/SnowCam/`，检查相册及缩略图。
4. 无电脑介入（纯重启）复验
5. 回滚：保留 v1.1.0 `vendor.img` 备份

## 3. 第二阶段：Camera2 / 系统相机 App

- 启用 AOSP/Lineage 的 external camera provider：`TARGET_EXTERNAL_CAMERA_PROVIDER_HAL := default-aidl`（`device/mainline/common/optional/external-camera-provider-hal_default-aidl`）→ 打包 `android.hardware.camera.provider-V1-external-service`（AIDL，rc 里 `user cameraserver group camera`）、vintf manifest、`/vendor/etc/external_camera_config.xml`（`/dev/video0` 后置）、`android.hardware.camera.external.xml`
- **需改 ExternalCamera HAL 支持 NV12**（`hardware/interfaces/camera/device/default/ExternalCameraDevice.cpp` / `ExternalCameraDeviceSession.cpp` / `ExternalCameraUtils.cpp`）：现仅支持 MJPEG/Z16；我们的 ISP 出 NV12/YUYV；libjpeg-turbo 已在树里（加 JPEG 编码；相机 App 的 BLOB 流需要）
- 相机 App：`packages/apps/Camera2` + `Gallery2` 加进 `PRODUCT_PACKAGES`（先可用原包 `Camera2.apk` `adb install` 验证 external camera 是否可见）
- 前置摄像头排查：`/dev/video1` STREAMON 后 0 帧——查 front shutdown GPIO 极性/前置供电/setfile
- torch 与抓帧互斥（驱动行为），相机 App 需避免同时使用
- 可选：从 iOS 提取 tuning setfile 放进 `/vendor/firmware/apple/`

## 4. 风险与注意

- `t8010_isp.ko` 新版（A9 支持）依赖 Orchard 内核里 built-in 的 antigua cam 供电驱动；**原包 `Image.73gpu` 没有**——6s Plus 必须用 Orchard 内核 blob；6s 也需换 Orchard 内核
- `/data` 是 tmpfs：App 数据/GPU overlay 等重启丢失；相机固化只解决系统侧
- 模块与内核必须同源：将来换内核时重编这 6 个 `.ko`
