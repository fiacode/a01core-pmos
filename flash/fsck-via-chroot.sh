#!/bin/sh
# Repara el rootfs de pmOS con el e2fsck MODERNO que viene dentro del propio
# rootfs (Alpine e2fsprogs >= 1.47, que soporta FEATURE_C12; el de TWRP es
# 1.45.4 y dice "Get a newer version of e2fsck").
#
# Contexto: el initramfs de pmOS corre "e2fsck -p" y, si el codigo de salida es
# >= 4, avisa "Filesystem needs manual repair (fsck)" y se detiene a esperar
# Volume-Up. Con -fy (forzado) se reparan los errores que -p no toca.
set -eu
ADB="${ADB:-adb}"
M=/mnt/pmos

echo "=== 1) desmontar USERDATA (TWRP lo monta como /data) ==="
"$ADB" shell "umount /sdcard 2>/dev/null; umount /data 2>/dev/null; umount $M 2>/dev/null; sync; mount | grep -E 'mmcblk0p47' || echo '(USERDATA desmontado)'" 2>&1 | tr -d '\r'

echo
echo "=== 2) montar el rootfs y entrar con chroot ==="
"$ADB" shell "mkdir -p $M; mount /dev/block/by-name/userdata $M && echo 'rootfs montado'; ls $M/sbin/e2fsck $M/usr/sbin/e2fsck 2>/dev/null" 2>&1 | tr -d '\r'

echo
echo "=== 3) e2fsck -fy (moderno, desde el rootfs de pmOS) ==="
"$ADB" shell "mount --bind /dev $M/dev 2>/dev/null; chroot $M /sbin/e2fsck -fy /dev/block/by-name/userdata 2>&1 | tail -20" 2>&1 | tr -d '\r'

echo
echo "=== 4) verificacion en modo chequeo (-fn) ==="
"$ADB" shell "chroot $M /sbin/e2fsck -fn /dev/block/by-name/userdata 2>&1 | tail -8" 2>&1 | tr -d '\r'

echo
echo "=== 5) estado del superblock (s_state deberia estar limpio) ==="
"$ADB" shell "dd if=/dev/block/by-name/userdata bs=1 skip=1082 count=2 2>/dev/null | od -An -tx1" 2>&1 | tr -d '\r'

echo
echo "=== 6) desmontar y reiniciar ==="
"$ADB" shell "umount $M/dev 2>/dev/null; umount $M 2>/dev/null; sync" 2>&1 | tr -d '\r'
"$ADB" reboot 2>&1 | head -1
