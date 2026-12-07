#!/bin/sh
# Repara el rootfs de pmOS (USERDATA) con e2fsck y reinicia.
#
# El initramfs de pmOS se negaba a montar la particion con:
#   /dev/mmcblk0p47 needs manual repair (fsck) (/dev/mmcblk0p47)
# o sea: el filesystem ext4 quedo marcado como "needs recovery" (lo Writing
# a mano por dd deja el flag sucio), y el initramfs aborta el arranque.
set -eu
ADB="${ADB:-adb}"

echo "=== 1) e2fsck sobre USERDATA (forzado, corrige y limpia) ==="
"$ADB" shell "/system/bin/e2fsck -fy /dev/block/by-name/userdata 2>&1 | tail -12" 2>&1 | tr -d '\r'

echo
echo "=== 2) verificacion: e2fsck en modo solo chequeo ==="
"$ADB" shell "/system/bin/e2fsck -fn /dev/block/by-name/userdata 2>&1 | tail -6" 2>&1 | tr -d '\r'

echo
echo "=== 3) tambien el filesystem de boot en /cache, por si acaso ==="
"$ADB" shell "/system/bin/e2fsck -fy /dev/block/by-name/cache 2>&1 | tail -4" 2>&1 | tr -d '\r'

echo
echo "=== 4) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
