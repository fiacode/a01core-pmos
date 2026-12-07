#!/bin/sh
# Vuelve a meter el contenido de boot DENTRO del rootfs de pmOS (/boot) y
# escribe el kernel con pmos.stowaway=y, para que el initramfs use
# /sysroot/boot como particion de boot (sin UUID ni particion extra).
set -eu
ADB="${ADB:-adb}"
W="${WORKDIR:-$PWD}"
M=/mnt/pmos

echo "=== 1) montar el rootfs de pmOS ==="
"$ADB" shell "mkdir -p $M; mountpoint -q $M || mount /dev/block/by-name/userdata $M; ls $M/boot 2>&1 | head -5" 2>&1 | tr -d '\r'

echo
echo "=== 2) meter el contenido de boot en $M/boot ==="
cd "$W/out/bootpart"
"$ADB" push ./initramfs-extra "$M/boot/initramfs-extra" 2>&1 | tail -1
"$ADB" push ./vmlinuz "$M/boot/vmlinuz" 2>&1 | tail -1
"$ADB" push ./mt6739.dtb "$M/boot/mt6739.dtb" 2>&1 | tail -1
"$ADB" shell "ls -la $M/boot/ | head -8" 2>&1 | tr -d '\r'

echo
echo "=== 3) kernel variante D (pmos.stowaway=y) en BOOT ==="
cd "$W/out"
"$ADB" push ./boot-D.img /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=150 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo
echo "=== 3b) rastro del arranque fallido (pstore) ==="
"$ADB" shell "ls -la /cache/pstore/ 2>&1 | head -8; for f in /cache/pstore/*; do echo \"--- \$f ---\"; tail -40 \$f 2>/dev/null; done" 2>&1 | tr -d '\r'

echo
echo "=== 4) desmontar y reiniciar ==="
"$ADB" shell "sync; umount $M" 2>&1 | tr -d '\r'
"$ADB" reboot 2>&1 | head -1
