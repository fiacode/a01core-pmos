#!/bin/sh
# Inspecciona el rootfs de pmOS desde TWRP: logs, estado del primer arranque,
# adb_keys y el init de pmOS. Todo lectura.
set -eu
ADB="${ADB:-adb}"
M=/mnt/pmos

echo "=== 1) montar el rootfs de pmOS ==="
"$ADB" shell "mkdir -p $M; mountpoint -q $M || mount /dev/block/by-name/userdata $M" 2>&1 | tr -d '\r'

echo
echo "=== 2) logs del arranque ==="
"$ADB" shell "ls -la $M/var/log/ 2>&1 | head -15" 2>&1 | tr -d '\r'

echo
echo "=== 3) ultimas lineas de apk.log ==="
"$ADB" shell "tail -8 $M/var/log/apk.log 2>&1" 2>&1 | tr -d '\r'

echo
echo "=== 4) adb_keys (clave de la PC) ==="
"$ADB" shell "cat $M/etc/adb_keys 2>&1 | cut -c1-50" 2>&1 | tr -d '\r'

echo
echo "=== 5) init de pmOS: donde vive el asistente de primer arranque ==="
"$ADB" shell "ls $M/usr/lib/systemd/system/ 2>/dev/null | grep -i -E 'pmos|postmarketos' ; ls $M/usr/lib/postmarketos-init 2>/dev/null; ls $M/etc/init.d/ | grep -i -E 'pmos|postmarketos'" 2>&1 | tr -d '\r'

echo
echo "=== 6) marcador de primer arranque ==="
"$ADB" shell "ls -la $M/var/lib/postmarketos 2>&1 | head -8; ls $M/etc/ | head -30" 2>&1 | tr -d '\r'

echo
echo "=== 7) estado del display: fbdev, DRM, X ==="
"$ADB" shell "ls -la /dev/fb* /dev/dri 2>&1 | head -10; echo '--- dmesg guardado? ---'; ls -la $M/var/log/dmesg* 2>&1 | head -3" 2>&1 | tr -d '\r'

echo
echo "=== 8) timezone ya configurado? ==="
"$ADB" shell "cat $M/etc/timezone 2>&1; ls $M/usr/share/zoneinfo 2>&1 | head -3" 2>&1 | tr -d '\r'
