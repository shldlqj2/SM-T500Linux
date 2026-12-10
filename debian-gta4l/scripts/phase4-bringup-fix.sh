#!/bin/sh
set -eu

echo "=== 1. Persist Himax/FocalTech touch module auto-load ==="
cat << 'EOF' > /etc/modules-load.d/gta4l-touch.conf
himax-hx83102e-spi
focaltech-ft8201-spi
EOF

echo "=== 2. Switch USB rescue gadget default to CDC NCM (Windows 11 inbox) ==="
printf 'GTA4L_USB_PROTOCOL=ncm\n' > /etc/default/gta4l-usb-gadget

echo "=== 3. Check gta4l-resize-rootfs journal & expand /dev/mmcblk0p80 ==="
journalctl -u gta4l-resize-rootfs --no-pager || true
/usr/sbin/resize2fs /dev/mmcblk0p80
touch /var/lib/gta4l-rootfs-resized
df -h /

echo "=== 4. Verify Himax touch udev properties (calibration matrix) ==="
udevadm info /dev/input/event4 | grep -iE 'NAME|CALIBRATION|TOUCHSCREEN|INPUT' || true

echo "=== 5. Check s2idle sleep & battery & backlight ==="
cat /sys/power/mem_sleep
cat /sys/class/power_supply/qcom-qg-battery/capacity /sys/class/power_supply/qcom-qg-battery/status
cat /sys/class/backlight/5e94000.dsi.0/brightness /sys/class/backlight/5e94000.dsi.0/max_brightness

echo "=== 6. Check Adreno 610 OpenGL/EGL (Freedreno) ==="
eglinfo -B 2>&1 | grep -iE 'vendor|renderer|version|freedreno|adreno|gbm|drm' | head -n 25 || true

echo "=== 7. Check ALSA UCM2 & sound card ==="
alsaucm -c Samsung-Galaxy-Tab-A7 list _verbs 2>&1 || alsaucm -c hw:0 list _verbs 2>&1 || true

echo "PHASE4_FIX_AND_VERIFY_OK"
