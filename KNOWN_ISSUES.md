# Android 已知问题（v1.2.1 + Orchard 内核）

本文适用于 Android 17。OpenHarmony 的双机验证与图形支持情况见[移植记录](docs/OPENHARMONY.md)。

> 更新：2026-12-26。
> v1.2.1 验证组合：`system.img` `fbd86752…`（沿用 v1.1.0）+ `vendor.img` `5f9b8fed…` + `vendor_dlkm.img` `01a478b7…`（相机版）+ `m1n1-boot-n66m-orchard-persist.bin`（`e65c4d69…`，= `v121-persist-log4-blob.bin`，25,529,545 B）+ `SnowCam-2.0.apk`。
> 2026-12-20 起在 Orchard 内核（`7.3.0-rc1+`，16 KiB 页）上完成：**16 GiB 持久化 /data**、音频双声卡 + Audio HAL 外放、Wi-Fi/蓝牙冷启动、后置相机四者共存；12-21 完成持久化 + mpv 带声播放 + SnowCam 2.0 实测。分区步骤见 [docs/PERSISTENCE.md](docs/PERSISTENCE.md)。

## 0. 当前实测可用

- 启动：Orchard 内核 `7.3.0-rc1+`、NVMe/APFS、显示/背光、adb；blob 带 `fbcon=nodefer`（启动 Tux 企鹅）
- **16 GiB 原生持久化 `/data` + `/metadata`**：`nvme0n1p2`（64 MiB metadata）+ `nvme0n1p3`（15.9 GiB userdata），ext4；iOS APFS 容器 `ro` 挂载（43.6 GiB，仍可正常启动）
- GPU：`enable_gpu.sh` → SurfaceFlinger `Mesa zink Vulkan 1.2 (PowerVR Apple A9)`，Mesa 27.0.0-devel（仍为手动启用）
- 触摸：`snowcastle_boot.sh` 在 `post-fs-data` 自动重绑 `spi2.0` → `event0/event1` 冷启动可用
- 音频：`/proc/asound/cards` 双声卡（`0 Speaker` 单声道 / `1 Headphones` 立体声）；postboot 载入 22 个音频模块 + `Speaker Volume=204` + `ctl.restart audioserver`；**Audio HAL 已做 stereo→mono 下混**，Android 播放器/mpv 外放正常（12-20 实测）
- Wi-Fi / 蓝牙：冷启动自动加载（`snowcastle_boot.sh` 预载 `rfkill`+`cfg80211`；postboot 用 `drivers_autoprobe=0` 顺序载入 `brcmfmac` 链再 `bind`，不再 `unbind`）；`wlan0` / `hci0` 注册，可扫描连接、蓝牙可用（12-20/21 实测）
- 后置相机：`/dev/video0` V4L2 NV12 1280×720 + SnowCam 2.0（竖屏 720×1280、定时、九宫格、音量键快门、保存到 `/sdcard/DCIM/SnowCam/`）；模块与 `isp-s8000.bin` 已固化进 vendor，postboot 自动加载 + `chmod 666 /dev/video*`
- 视频：mpv-android `vo=gpu` + `ao=audiotrack` 带声播放 Bad Apple（12-21 实测）；PongoOS 可加载 `badapple.mod` 6574 帧
- 电池/充电（SN2400 + bq27540，healthd 读数正常）、按键、手电（sysfs `white:flash`）、adb

## 1. 持久化 `/data` 后 `postboot` 只跑一次（重要，v1.2.1 已知限制）

`snowcastle_postboot.sh` 以 `/data/postboot.done` 做幂等标记。`/data` 变成持久化分区后，这个标记会跨重启保留：

- **第 1 次启动**：postboot 正常执行（音频 / Wi-Fi / 蓝牙 / 相机模块加载）。
- **第 2 次及以后启动**：`/data/postboot.done` 已存在 → 脚本直接 `exit 0` → **不会加载音频/Wi-Fi/蓝牙/相机模块**（`/proc/asound/cards` 空、`wlan0`/`hci0`/`/dev/video*` 不出现；其余系统正常）。

**临时办法**（重启 Android 前或开机后）：

```bash
# 重启前清除标记（推荐）
adb shell 'rm -f /data/postboot.done && sync'
# 或开机后手动补跑（先删标记再启动服务；注意不要在模块已加载时重复触发）
adb shell 'rm -f /data/postboot.done; setprop ctl.start vendor.snowcastle_postboot'
```

`docs/FILMING.md` 的拍摄流程里已包含"重启前 `rm -f /data/postboot.done`"这一步。**根治**（计划 v1.2.2）：把标记改到 tmpfs（如 `/dev/.postboot.done`）或直接去掉该 guard（服务是 `oneshot`，每个 boot 只会由 `sys.boot_completed=1` 触发一次）。

## 2. 已修复（v1.2.0 的问题，保留记录）

### 2.1 加载 Wi-Fi 模块后整机卡死

- 根因：Orchard 内核/DT 下 PCIe port 1（`0000:02:00.0`，`14e4:43a3`）本身正常；旧 `enable-wifi-bt.sh` 在 `brcmfmac.ko` 加载后**无条件 `unbind 0000:02:00.0`**，在 Orchard H9P PCIe 上触发总线挂死；同时缺 `brcmfmac-wcc`（无 `/sbin/modprobe` 自动拉起）与 `wificond`/`nl80211` 时序问题。
- 修复：boot 阶段预载 `rfkill`+`cfg80211`；postboot 用 `drivers_autoprobe=0` → 按序 `insmod`（`brcmfmac`、`brcmfmac-wcc`、…）→ `drivers_autoprobe=1` → 必要时 `bind`（**绝不 `unbind`**）；`cmd wifi set-wifi-enabled enabled`；`wificond` 由 framework 重试接管。详见 `enable-wifi-bt.sh` 与 `snowcastle_postboot.sh`。

### 2.2 音频无声（`firmware_class.path` 被覆盖）

- 根因：`setup_touch.sh` / `run-camera.sh` 把 `firmware_class.path` 指向 `/data/local/tmp/fw` 且不恢复；postboot 加载 `apple-sio` 时找不到 `apple/s8000-smartio.bin` → 声卡不注册。
- 修复：postboot 载模块前先 `echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path`；touch/camera 脚本结束时恢复 `/vendor/firmware`；`isp-s8000.bin` 与相机模块进 vendor。

## 3. 相机（后置可用；系统相机不可用）

- 后置 `/dev/video0`：V4L2 NV12（1280×720 / 1920×1080 / 640×480 / 1376×968）+ SnowCam 2.0 预览/拍照；模块与固件已固化，开机自动加载
- **Camera2 HAL 缺失**：系统 Camera2/Gallery2 看不到相机（cameraserver 0 个相机）；需要 external camera provider + NV12 支持（见 `docs/CAMERA.md` 计划）
- 前置 `/dev/video1`：probe/STREAMON 成功但 0 帧（待查，dmesg 无报错）
- 手电（`/sys/class/leds/white:flash/brightness` 0..4）开启时抓帧报 `REQBUFS: busy`，需先关手电
- isp 调参文件 `apple/isp-s8000-set-9611_01.bin` / `isp-s8000-set-1421_01.bin` 缺失 → 默认 tuning（画质受限）
- 6s（n71）相机未验证（需另编 `s8000-n71.dtb`，platform-id 0x88）
- 必须用 Orchard blob：old-dtb 版 → NVMe/APFS I/O error；原包内核无 ISP 节点与 antigua 供电驱动

## 4. GPU 仍需手动启用

- `enable_gpu.sh`（`/data/local/tmp/gpu/` + 叠加层）仍需在开机后手动执行一次；`/data` 持久化后**库文件/脚本不再丢**（不用每次重推），但 overlay mount 是运行时的，重启后 SurfaceFlinger 仍先跑 SwiftShader
- **不要**从 init 自动做 overlay：早期尝试与 linker/service 启动竞态，曾导致 SurfaceFlinger 无法链接/SF+zygote 崩溃循环（`snowcastle_postboot.sh` 里明确不碰图形）
- 计划：把 Mesa/PowerVR 库直接固化进 vendor（`device.mk` 已有方案，未验证）或做安全的切换脚本

## 5. 其余缺口

| 项 | 现状 |
|---|---|
| 传感器 / 自动旋转 / 自动亮度 | AOP accel/gyro/pressure + 光感驱动在，未加载、无 Sensor HAL |
| USB MTP / 文件传输 | 仅 adb；MTP 未配置 |
| USB Host（Lightning 配件） | 未验证（D2255 accessory 供电 / SN2400 accessory 策略） |
| HEVC / VXD 硬解 | 驱动与 `vxd-deva.bin` 在；无 Codec2 / V4L2-codec2 HAL |
| 音频输入 / 耳机 / 听筒路由 | 扬声器外放已验证；麦克风、耳机、听筒、通话路由未在 Android HAL 层验证（`tinyplay`/`tinymix` 可直连声卡） |
| `vendor_dlkm` 与模块混用 | 手机 `vendor_dlkm.img` 为相机版（`01a478b7…`，72 模块，含 `t8010_isp`）；v1.1.0 release 的 `cf2d535d…`（378 模块）未在 v1.2.1 上复测。启动时 ueventd 从 dlkm 自动加载的个别模块仍可能报 `struct module size mismatch`（`soundcore.ko`），实际生效模块来自 `/vendor/mods`，不影响使用。计划为 Orchard 内核统一重编 dlkm |
| 基带 / SIM / 通话 / 短信 / 数据 | ❌ 进行中：MHI 卡在 Sahara/MHI ready（Orchard 官方 missing；orchard#788）；Android 还需 RIL/IMS/VoLTE |
| GPS / GNSS | 随基带 |
| Touch ID | ❌ 不可行（传感器固件/模板在 Secure Enclave） |
| 振动 / Taptic | ❌ 无驱动，需逆向 |
| NFC | ❌ 无驱动（Apple Pay 专用），不建议 |
| 充电 | 电池/充电正常；USB 控制器未做 BC1.2/DCP 检测 → 输入上限 500 mA，重载可能净放电（Orchard 内核下待复测） |
| 息屏黑屏 | 历史问题：`fb0/blank=4`（powerdown）→ `echo 0 > /sys/class/graphics/fb0/blank`；建议 `screen_off_timeout 1800000` |
| CPU 上限 | `snowcastle_boot.sh` 开机自动设 1200 MHz |
| 声音/音频 HAL 细节 | `AudioOut_D` 单输出；扬声器单声道经 HAL 下混；多应用并发/蓝牙音频未验证 |

## 6. 启动 / 刷机注意

- 镜像写在 iOS `/private/preboot/android/`；**APFS 必须先 `rm -f` 再写**（原地覆盖大文件会让 Linux 读不出来），用 `scripts/push-images-wsl.sh` 或模板命令；iOS 侧 SSH：`mobile@127.0.0.1:2222`（密码 `alpine`，或 `~/.ssh/a17_ed25519`）
- DFU → PongoOS 需 root：`sudo palera1n -l -p -k Pongo.bin`，然后 `sudo pongoterm`（`/send` → `bootm`）或 `sudo python3 pongo_send.py <blob> bootm`（本机 DFU 节点无 ACL，非 root 会卡 `Waiting for devices`）
- **blob 必须对**：
  - 持久化（推荐）：`m1n1-boot-n66m-orchard-persist.bin` = `v121-persist-log4-blob.bin`（25,529,545 B，sha256 `e65c4d69…`，`mount_userdata=std_parts`）
  - 临时数据（无新分区时用）：`v121-blob.bin`（25,529,526 B，`mount_userdata=tmpfs`）
  - v1.2.0 旧 blob：`m1n1-boot-n66m-orchard.bin`（25,529,512 B，`d659410c…`）——**v1.2.1 vendor 配旧 blob 也能跑，但 `/data` 还是 tmpfs**
  - 错误 blob：`m1n1-boot-n66m-orchard-old-dtb.bin`（25,526,416 B，`359d9e48…`）→ NVMe/APFS I/O error；`audio2`/`camera`/`n71` 版都不对
- `bootm` 后 `USB error: LIBUSB_ERROR_IO` 是正常断开；90 秒内无新 USB 设备 = 内核没起来（核对 blob 后重进 DFU）
- **v1.2.1 三件套**：`system.img` 沿用 v1.1.0（`fbd86752…`）；`vendor.img` v1.2.1（`5f9b8fed…`）；`vendor_dlkm.img` 相机版（`01a478b7…`）
- 从 v1.2.0 升级：刷 v1.2.1 `vendor.img` + 换持久化 blob；**要持久化必须先按 `docs/PERSISTENCE.md` 重新分区**（否则 `/data` 仍 tmpfs 或挂不上）。全新安装：`system`/`vendor`/`vendor_dlkm` 三件套 + 分区 + persist blob
- 首次启动慢（dex2oat 1–3 分钟），低电量可能掉电；`/data` 变化后首次启动会重新 dex2oat
- 回 iOS：长按 Home+电源 10 秒；重启 Android 前记得删 `/data/postboot.done`（见 §1）

## 7. 其它小问题

- GPU zink：`depth/stencil attachment format mismatch` 告警（继续运行）；`R8_UNORM 4× MSAA` 偶发缺帧（不崩溃）
- 设备详情页 GPU 文案 `PowerVR GT7600`
- 触摸/相机模块在 `/vendor/mods`（v1.2.1 vendor 已含）；`setup-android.sh` 里的 `setup_touch.sh` 仍可用于手工重绑
- 系统版本串仍是 `24.0-20261212-UNOFFICIAL-snowcastle`（`system.img` 未重编）
- 6s（N71）支持：v1.1.0 的 `m1n1-boot-n71-6s.bin` / `vendor-6s.img` 尚未按 v1.2.1 更新（相机/持久化未在 6s 上验证）
