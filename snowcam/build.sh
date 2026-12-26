#!/bin/bash
set -e
cd "$(dirname "$0")"
SDK=$HOME/Android/Sdk
BT=$SDK/build-tools/37.0.0
AJ=$SDK/platforms/android-36/android.jar
NDKBIN=$HOME/项目/samsung_root_research/06_工具链/android-ndk-r29/toolchains/llvm/prebuilt/linux-x86_64/bin
CC=$NDKBIN/aarch64-linux-android31-clang
rm -rf build
mkdir -p build/classes build/dex build/lib/arm64-v8a build/pkg/lib/arm64-v8a

echo "[1/7] native"
$CC -shared -fPIC -O2 -o build/lib/arm64-v8a/libsnowcam.so jni/snowcam.c -landroid -llog -ljnigraphics -Wl,-z,max-page-size=16384

echo "[2/7] aapt2 link"
$BT/aapt2 link -o build/base.apk --manifest AndroidManifest.xml -I "$AJ" --min-sdk-version 30 --target-sdk-version 36

echo "[3/7] javac"
javac -source 17 -target 17 -Xlint:-options -classpath "$AJ" -d build/classes src/com/snowcastle/snowcam/MainActivity.java

echo "[4/7] d8"
$BT/d8 --lib "$AJ" --min-api 30 --output build/dex build/classes/com/snowcastle/snowcam/*.class

echo "[5/7] package"
cp build/base.apk build/app-unsigned.apk
cp build/dex/classes.dex build/pkg/classes.dex
cp build/lib/arm64-v8a/libsnowcam.so build/pkg/lib/arm64-v8a/
( cd build/pkg && zip -q -r ../app-unsigned.apk classes.dex lib )
$BT/zipalign -f 4 build/app-unsigned.apk build/app-aligned.apk

echo "[6/7] sign"
SIGNING_KEY=${SNOWCAM_KEYSTORE:-debug.keystore}
if [ "$SIGNING_KEY" = debug.keystore ] && [ ! -f debug.keystore ]; then
  keytool -genkeypair -keystore debug.keystore -alias snowcam -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass android -keypass android -dname "CN=SnowCam,O=Snowcastle,C=CN" >/dev/null 2>&1
fi
$BT/apksigner sign --ks "$SIGNING_KEY" --ks-pass pass:android --key-pass pass:android \
  --out SnowCam.apk build/app-aligned.apk

echo "[7/7] verify"
$BT/apksigner verify --print-certs SnowCam.apk | head -2
ls -lh SnowCam.apk
