# SnowCam

SnowCam 2.0 直连后置 V4L2 相机（`/dev/video0`）。原始 1280×720 NV12 帧顺时针旋转 90°，预览和保存均为 720×1280 竖屏。

- 点白色快门或按音量键拍照。右下角切换关闭、3 秒、10 秒定时，倒计时期间再按快门取消。
- 右上角开关九宫格，左下角查看最近一张照片，轻触照片返回取景。网格不写入照片。

- 包名：`com.snowcastle.snowcam`
- 纯 Java Activity + JNI（`libsnowcam.so`，arm64）：V4L2 NV12 → RGBA → `ANativeWindow`；拍照时把最新帧拷进 `Bitmap` 再 `compress(JPEG)`
- 输出：通过 MediaStore 写入 `/sdcard/DCIM/SnowCam/SnowCam_yyyyMMdd_HHmmss_SSS.jpg`，完成后发布到系统图片库。不会迁移 1.0 的私有照片。
- 不依赖 Camera2 / Camera HAL / 系统权限；但需要设备节点可读写（`chmod 666 /dev/video0`）与相机模块/固件已加载

## 构建（无需 Gradle）

```bash
./build.sh
# 产出 SnowCam.apk（aapt2 → javac → d8 → zipalign → apksigner，debug 签名）
```

依赖：`~/Android/Sdk`（platforms/android-36、build-tools/37.0.0）、NDK r29。覆盖安装时用 `SNOWCAM_KEYSTORE` 指向原有的 SnowCam 调试签名文件。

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
- 设备固定为竖屏取景，不随手机横置自动旋转。
