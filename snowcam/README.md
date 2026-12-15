# SnowCam

直连 V4L2 的极简相机 App：全屏 1280×720 预览（`/dev/video0` 后置），轻触画面保存 JPEG。

- 包名：`com.snowcastle.snowcam`
- 纯 Java Activity + JNI（`libsnowcam.so`，arm64）：V4L2 NV12 → RGBA → `ANativeWindow`；拍照时把最新帧拷进 `Bitmap` 再 `compress(JPEG)`
- 输出：`/sdcard/Android/data/com.snowcastle.snowcam/files/photos/SnowCam_YYYYMMDD_HHMMSS.jpg`
- 不依赖 Camera2 / Camera HAL / 系统权限；但需要设备节点可读写（`chmod 666 /dev/video0`）与相机模块/固件已加载

## 构建（无需 Gradle）

```bash
./build.sh
# 产出 SnowCam.apk（aapt2 → javac → d8 → zipalign → apksigner，debug 签名）
```

依赖：`~/Android/Sdk`（platforms/android-36、build-tools/37.0.0）、NDK r29。

## 安装 / 运行

见仓库 `docs/CAMERA.md` 与相机套件里的 `run-camera.sh`：

```bash
adb root
adb shell 'chmod 666 /dev/video0'
adb install -r SnowCam.apk
adb shell am start -n com.snowcastle.snowcam/.MainActivity
```

## 注意

- 需要先按 `docs/CAMERA.md` 刷入 Orchard 内核 blob，并加载 `t8010_isp.ko` 等模块、放入 `isp-s8000.bin` 固件。
- 前置摄像头当前无帧（`/dev/video1` 能 probe 但收不到帧）。
- 预览为传感器原始方向（1280×720 横屏）；如需竖屏方向可后续加旋转。
