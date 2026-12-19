# 已知问题（v1.2.0 + Orchard 内核）

> 更新：2026-12-19。对应 v1.2.0 资产：v1.1.0 三件套镜像（`system.img` `fbd86752…` / `vendor.img` `c5fa4c26…` / 相机版 `vendor_dlkm.img` `01a478b7…`）+ `m1n1-boot-n66m-orchard.bin`（`d659410c…`，25,529,512 B）+ `camera-kit-20261216.zip`。
> 按严重程度排序；「新」表示 Orchard 内核上 2026-12-19 实测发现。

## 0. 当前实测可用

- 启动：Orchard 内核 `7.3.0-rc1+`、NVMe/APFS、显示/背光、adb
- GPU：`setup-android.sh` → SurfaceFlinger `Mesa zink Vulkan 1.2 (PowerVR Apple A9)`，Mesa 27.0.0-devel
- 触摸：`setup_touch.sh` 重绑 `spi2.0` 后 `event0/event1` 可用
- 后置相机：`/dev/video0` V4L2 NV12 + SnowCam（12-16 验证；需 `camera-kit/run-camera.sh`）
- 电池/充电（SN2400 + bq27540，healthd 读数正常）、按键、手电（sysfs `white:flash`）

## 1. 【阻断·新】加载 Wi-Fi 模块后整机卡死（Orchard 内核）

**现象**：在 v1.2.0（Orchard 内核）上运行 `enable-wifi-bt.sh`，执行到「加载 Wi-Fi 模块 + `echo 0000:02:00.0 > unbind; bind`」后 adb/USB 立即消失、设备黑屏无响应、不再重新枚举（host `journalctl -k` 只有 `USB disconnect`，之后无新设备），需强制重启。

**对照**：

- 原包 blob（原包内核 + 原 dtb + 原包 vendor_dlkm）开机自动加载 Wi-Fi/蓝牙，Android 设置里可连 Wi-Fi、蓝牙正常（用户实测）
- v1.1.0 + 原包内核时 `enable-wifi-bt.sh` 也能用（wlan0/hci0 出现）
- 不是「新内核没编 Wi-Fi/蓝牙」：当前 Orchard build 的 `.config` 有 `CONFIG_APPLE_T8010_WLAN=y`、`CONFIG_BRCMFMAC=m` + `CONFIG_BRCMFMAC_PCIE=y`、`CONFIG_PCIE_APPLE=y`/`CONFIG_PCIE_APPLE_H9P=y`、`CONFIG_PCI_PWRCTRL_APPLE_WIFI=y`、`CONFIG_BT=m`/`CONFIG_BT_HCIBCM4377=m`/`CONFIG_BT_HCIUART_BCM=y`；dtb 也含 `wifi@0,0`（`apple,wlan-uart`）与 `wlan-platform-control@20a0c8000/20a0d0000`（`apple,t8010-wlan-uart-provider`）

**怀疑原因**（待定位）：

1. Orchard 内核/DT 下 PCIe port 1（Wi-Fi）上电/枚举时序——历史 PITFALLS §22：Hoolock 内核时 `port 1` 电源超时、Wi-Fi 不枚举；Orchard 树虽有 `apple-t8010-wlan`/`PCI_PWRCTRL_APPLE_WIFI`，但本 build 是否正常需看启动 dmesg
2. `enable-wifi-bt.sh` 里的 `unbind/bind 0000:02:00.0`（原包内核时代的 workaround，可能不适用/触发异常）
3. 模块与内核不完全同源（`vendor_dlkm` 曾出现 `struct module size mismatch`，见 §9）
4. `firmware_class.path` 被触摸脚本改成 `/data/local/tmp/fw`，`brcm/` 固件找不到（一般只会 probe 失败，不像卡死主因）

**排查步骤**：

- 重启进 Android 后，**先不要**跑 `enable-wifi-bt.sh`；取 `dmesg | grep -iE "pcie|wifi|wlan|t8010|brcm|port"`，看 port 1 是否上电/枚举、有无 `endpoint power control never ready`
- 对比原包 blob 启动日志（原包可 Wi-Fi/BT）
- 逐个 insmod 定位：先 `rfkill libarc4 cfg80211 mac80211 brcmutil brcmfmac`（去掉 unbind/bind），观察 `wlan0`/`dmesg`；再单独加载蓝牙链（`bluetooth btbcm hci_uart hci_bcm4377`），找出卡死点
- 临时方案：用原包 blob（`m1n1-boot-n66m-audio2.bin` 等）+ v1.1.0 镜像可 Wi-Fi/蓝牙，但没有相机 ISP 驱动

## 2. 【新·已定位根因】音频无声：`firmware_class.path` 被触摸/相机脚本覆盖

**现象**：当前 Orchard 启动，`snowcastle_postboot.sh` 加载了 22 个音频模块，但 `/proc/asound/cards` = `--- no soundcards ---`。dmesg：

```
apple-sio 20ae00000.dma-controller: error -ENOENT: failed to load firmware apple/s8000-smartio.bin
apple-sio 20ae00000.dma-controller: probe with driver apple-sio failed with error -2
```

**根因**：`setup_touch.sh` 与 `run-camera.sh` 都会执行 `echo -n /data/local/tmp/fw > /sys/module/firmware_class/parameters/path`（touch 只放 `n66-fwstart.z2fw`，camera 只放 `isp-s8000.bin`）。`snowcastle_postboot.sh` 在 `sys.boot_completed=1` 才加载音频模块；若此时 path 已被改成 `/data/local/tmp/fw`，`apple-sio` 就找不到 `apple/s8000-smartio.bin` → probe 失败 → 无 `sound-speaker`/`sound-headset` 声卡（`apple-aop` 有 ueventd 兜底所以还能加载）。

**修复**：

- 在 `snowcastle_postboot.sh` 加载模块前先重置：`echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path`（之后 touch/camera 脚本再改回 `/data/local/tmp/fw`）
- 或把 `/vendor/firmware/apple/*.bin` 全部拷进 `/data/local/tmp/fw/apple`（连同 `isp-s8000.bin`），让 path 指向的目录自包含
- 修好后 `cat /proc/asound/cards` 应出现 `Speaker`(card0 单声道) / `Headphones`(card1 立体声)

## 3. `/data` 为 tmpfs（数据不持久化）

- 重启后丢失：GPU 覆盖层（`/data/local/tmp/gpu`）、touch/camera/wifi 的模块与固件（`/data/local/tmp/{cam,fw,origall,firmware}`）、SnowCam 等安装的 App、系统设置
- 每次启动后需重跑：`setup-android.sh`（GPU+触摸）、`enable-wifi-bt.sh`、`camera-kit/run-camera.sh`
- 计划（未做）：相机模块/固件、Wi-Fi/BT 自动加载、GPU 库固化进 vendor；SnowCam 进 system/product；`/data` 持久化（APFS 卷上的 ext4 image，或 APFS rw 挂载）

## 4. 相机（后置可用；系统相机不可用）

- 后置 `/dev/video0`：V4L2 NV12（1280×720/1920×1080/640×480/1376×968）+ SnowCam 预览/拍照可用（12-16 验证）
- **Camera2 HAL 缺失**：系统 Camera2/Gallery2 看不到相机；需要 external camera provider + NV12 支持（见 `docs/CAMERA.md` 计划）
- 前置 `/dev/video1`：probe/STREAMON 成功但 0 帧（待查）
- 手电（`/sys/class/leds/white:flash/brightness` 0..4）开启时抓帧报 `REQBUFS: busy`，需先关手电
- isp 调参文件 `apple/isp-s8000-set-9611_01.bin` / `isp-s8000-set-1421_01.bin` 缺失 → 用默认 tuning（画质受限）
- 相机 kit 为运行时装（`/data`），未进 vendor；`/dev/video*` 权限需 `chmod 666`（`run-camera.sh` 已做）
- 6s（n71）相机未验证（需另编 `s8000-n71.dtb`，platform-id 0x88）
- 必须用 Orchard blob：old-dtb 版 → NVMe/APFS I/O error；原包内核无 ISP 节点与 antigua 供电驱动

## 5. 音频上层（声卡修好后仍待做）

- Android Audio HAL 未接（legacy primary）；扬声器 cs35l19 仅支持单声道，需 stereo→mono downmix；耳机 cs42l71 立体声
- 需配 `audio_policy_configuration.xml`、音量控件（`Speaker Volume` 204）、麦克风输入、听筒/通话路由（依赖基带）
- 目前只能用 `tinyplay2`/`tinymix2` 直连验证

## 6. 传感器 / 自动旋转 / 自动亮度

- AOP 加速/陀螺/气压 + 光感驱动与 DT 节点在（原配置 `APPLE_AOP_ACCEL/GYRO/PRESSURE=m`），但当前未加载、无 Android Sensor HAL → 自动旋转/自动亮度/计步不可用

## 7. USB

- adb 可用；MTP/文件传输未配置（只能 adb 传文件）
- USB Host（Lightning 相机套件）未验证：Orchard 记「should work but no driver binds」（D2255 PMU accessory 供电 / SN2400 accessory 策略）

## 8. HEVC/VXD 硬解

- VXD 驱动与 `vxd-deva.bin` 在；无 Codec2/V4L2 codec2 HAL 接入 → Android 不用硬解

## 9. `vendor_dlkm` 与模块版本不一致

- 手机当前 `vendor_dlkm.img` 是相机版（`vendor_dlkm-camera.img`，sha `01a478b7…`，72 模块，含 `t8010_isp`），与 v1.1.0 release 的 `cf2d535d…`（378 模块）不同
- 启动日志：ueventd 自动加载 `/vendor/lib/modules/soundcore.ko`（来自 dlkm）失败：
  `module soundcore: .gnu.linkonce.this_module section size must match the kernel's built struct module size at run time` → `Exec format error`
- 当前实际生效：音频/相机/触摸等模块来自 `/vendor/mods`（v1.1.0）与 `/data`；dlkm 处于混合状态
- 建议：为 Orchard 内核统一重编一份 dlkm（vermagic/struct module 完全一致），清理旧模块

## 10. 基带 / 指纹 / 振动 / NFC / GPS

- 基带（Cellular/SIM/通话/短信/数据）：❌ MHI 卡在 Sahara/MHI READY（Orchard 官方 missing；orchard#788）；Android 还需 RIL/IMS
- Touch ID：❌ 不可行（传感器固件/模板在 Secure Enclave）
- 振动/Taptic：❌ 无驱动，需逆向
- NFC：❌ 无驱动、Apple Pay 专用，不建议
- GPS/GNSS：随基带
- （详细评估见 docs/ 内相关记录）

## 11. 充电 / 电源

- 电池/充电正常（bq27540 + SN2400）；原包 README §5.2：USB 控制器未做 BC1.2/DCP 检测，输入上限 500 mA，重载净放电（Orchard 内核待复测）
- CPU 限频 1200 MHz 需手动脚本（不持久）
- 息屏黑屏 bug（`fb0/blank=4` powerdown）：`adb shell 'echo 0 > /sys/class/graphics/fb0/blank'`；建议 `settings put system screen_off_timeout 1800000`

## 12. 启动 / 刷机注意事项

- 镜像写在 iOS `/private/preboot/android/`；**APFS 必须先 `rm -f` 再写**（原地覆盖大文件会让 Linux 读不出来）；SSH：`mobile@127.0.0.1:2222`（密码 `alpine`，或 `~/.ssh/a17_ed25519`）
- DFU → PongoOS 需 root：`sudo palera1n -l -p -k Pongo.bin`，然后 `sudo pongoterm`（`/send` → `bootm`）或 `sudo python3 pongo_send.py <blob> bootm`（本机 DFU 节点无 ACL，非 root 会卡 `Waiting for devices`）
- **blob 必须是 `m1n1-boot-n66m-orchard.bin`（25,529,512 B，sha256 `d659410c…`）**；`m1n1-boot-n66m-orchard-old-dtb.bin`（25,526,416 B）→ NVMe/APFS I/O error；`audio2`/`camera`/`n71` 版都不对
- `bootm` 后提示 `USB error: LIBUSB_ERROR_IO` 是正常断开；若 40~90 s 内无新 USB 设备，说明内核没起来（核对 blob 后重进 DFU）
- 手机三件套与 v1.2.0 对应哈希：system `fbd86752…` / vendor `c5fa4c26…` / dlkm `01a478b7…`（相机版）
- 首次启动慢（dex2oat 1–3 分钟），低电量可能掉电

## 13. 其它小问题

- GPU zink：`depth/stencil attachment format mismatch` 告警（继续运行）；`R8_UNORM 4× MSAA` 偶发缺帧（不崩溃）
- 设备详情页 GPU 文案已修为 `PowerVR GT7600`
- 触摸/GPU/相机在 Orchard 内核上均需启动后手动脚本（见 §0）
- Wi-Fi/蓝牙在 Android 设置里能否用：原包正常；Orchard 内核上因 §1 卡死尚未验证
