#!/bin/sh
# Crea la particion de boot de pmOS (UUID 1956cf2b-7afc-41d9-9331-8f826ea4776f)
# en /cache y escribe el kernel parcheado en BOOT.
#
# Por que: el initramfs de pmOS necesita DOS filesystems, el root (pmos_root_uuid)
# y el de boot (pmos_boot_uuid). Si el de boot no aparece, wait_partition() espera
# 30 s y hace fail_halt_boot -> pantalla negra. /cache es una particion
# descartable y el init la encuentra igual por UUID.
#
# OJO: adb push necesita rutas locales tipo Windows o relativas; con
# MSYS_NO_PATHCONV=1 (para no romper las rutas remotas /cache/...) hay que
# empujar con rutas relativas, por eso los cd.
set -eu
ADB="${ADB:-adb}"
W="${WORKDIR:-$PWD}"
CACHE=/dev/block/by-name/cache
BOOT_UUID=1956cf2b-7afc-41d9-9331-8f826ea4776f

echo "=== 1) formatear /cache con el UUID de pmOS_boot ==="
"$ADB" shell "umount /cache 2>/dev/null; /system/bin/mke2fs -t ext4 -F -U $BOOT_UUID -L pmOS_boot $CACHE 2>&1 | tail -1; mount -t ext4 $CACHE /cache && echo MONTADO" 2>&1 | tr -d '\r'

echo
echo "=== 2) contenido de boot (vmlinuz, initramfs-extra, dtb) ==="
cd "$W/out/bootpart"
"$ADB" push ./initramfs-extra /cache/initramfs-extra 2>&1 | tail -1
"$ADB" push ./vmlinuz /cache/vmlinuz 2>&1 | tail -1
cd "$W/out/bootpart/dtbs"
"$ADB" push ./mt6739.dtb /cache/mt6739.dtb 2>&1 | tail -1
"$ADB" shell "ls -la /cache/ | head -8" 2>&1 | tr -d '\r'

echo
echo "=== 3) kernel (variante B: root=/dev/mmcblk0p47, sin console=tty0) ==="
cd "$W/out"
"$ADB" push ./boot-B.img /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=120 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo
echo "=== 4) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
