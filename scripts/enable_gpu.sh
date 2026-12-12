#!/system/bin/sh
# enable_gpu.sh - install Mesa EGL/GLES onto the PowerVR GPU and start SurfaceFlinger.
# Expects: /data/local/tmp/gpu/{libEGL.so,libGLESv2.so,libgallium_dri.so,libvulkan_powervr.so}
set -e

GPU=/data/local/tmp/gpu
APEXDIR=/apex/org.lineageos.device.graphics.vulkan/lib64

for f in libEGL.so libGLESv2.so libgallium_dri.so libvulkan_powervr.so; do
    if [ ! -f "$GPU/$f" ]; then
        echo "missing $GPU/$f" >&2
        exit 1
    fi
done

echo "[1/6] overlayfs on /system/lib64"
mkdir -p /mnt/sysreal
mountpoint -q /mnt/sysreal || mount --bind /system /mnt/sysreal
if ! grep -q sysovl /proc/mounts; then
    umount -l /system/lib64 2>/dev/null || true
    rm -rf /data/sysovl
    mkdir -p /data/sysovl/upper /data/sysovl/work
    mount -t overlay overlay \
        -o lowerdir=/mnt/sysreal/lib64,upperdir=/data/sysovl/upper,workdir=/data/sysovl/work \
        /system/lib64
fi

echo "[2/6] install Mesa into the EGL driver slots"
cp "$GPU/libEGL.so"          /system/lib64/libEGL_angle.so
cp "$GPU/libGLESv2.so"       /system/lib64/libGLESv2_angle.so
cp "$GPU/libgallium_dri.so"  /system/lib64/libgallium_dri.so
chmod 644 /system/lib64/libEGL_angle.so /system/lib64/libGLESv2_angle.so /system/lib64/libgallium_dri.so

echo "[3/6] APEX lib64 overlay (+libz.so required by the ICD)"
umount "$APEXDIR" 2>/dev/null || true
rm -rf /data/apexovl
mkdir -p /data/apexovl/upper /data/apexovl/work
mount -t overlay overlay \
    -o lowerdir=$APEXDIR,upperdir=/data/apexovl/upper,workdir=/data/apexovl/work \
    $APEXDIR
cp /system/lib64/libz.so /data/apexovl/upper/libz.so
chmod 644 /data/apexovl/upper/libz.so

echo "[4/6] install PowerVR Vulkan ICD"
umount $APEXDIR/hw/vulkan.pastel.so 2>/dev/null || true
mount --bind "$GPU/libvulkan_powervr.so" $APEXDIR/hw/vulkan.pastel.so

echo "[5/6] drop page cache"
sync
echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true

echo "[6/6] start SurfaceFlinger"
start surfaceflinger 2>/dev/null || setprop ctl.restart surfaceflinger
sleep 10

echo "---"
echo "note: if SurfaceFlinger was already running, restart it manually:"
echo "      stop surfaceflinger; sleep 1; start surfaceflinger"
dumpsys SurfaceFlinger 2>/dev/null | grep -E '^GLES:' | cut -c1-160
cat /sys/class/drm/card0/device/power/runtime_status
