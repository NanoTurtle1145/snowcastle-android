#!/system/bin/sh
# setup_touch.sh - load the touch controller firmware and rebind the SPI device.
# Expects: /data/local/tmp/fw/apple/n66-fwstart.z2fw
set -e

FW=/data/local/tmp/fw
if [ ! -f "$FW/apple/n66-fwstart.z2fw" ]; then
    echo "missing $FW/apple/n66-fwstart.z2fw" >&2
    exit 1
fi

echo "[1/3] point firmware loader at $FW"
echo -n "$FW" > /sys/module/firmware_class/parameters/path
echo "      path=$(cat /sys/module/firmware_class/parameters/path)"

echo "[2/3] unbind/bind spi2.0"
echo spi2.0 > /sys/bus/spi/drivers/apple-z2/unbind 2>/dev/null || true
sleep 1
echo spi2.0 > /sys/bus/spi/drivers/apple-z2/bind 2>/dev/null || {
    echo "bind failed: check that the touchscreen node is spi2.0" >&2
    exit 1
}
sleep 2

echo "[3/4] restore firmware loader path to /vendor/firmware"
echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path

echo "[4/4] verify"
echo "input: $(ls /dev/input/ | tr '\n' ' ')"
dmesg | grep -i 'apple-z2 spi2.0' | tail -3
