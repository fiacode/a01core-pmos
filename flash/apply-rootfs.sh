#!/bin/sh
# Aplica el rootfs de pmOS (recreado sin 64bit/metadata_csum) en USERDATA y
# escribe el kernel con pmos.stowaway=y en BOOT.
#
# Uso:  sh flash/apply-rootfs.sh <imagen-rootfs.img>
#
# El initramfs de pmOS usa el e2fsck de busybox (el unico que trae) para
# checkear el filesystem: con los features 64bit/metadata_csum no lo entiende y
# aborta el arranque con "Filesystem needs manual repair (fsck)", aunque el
# filesystem este impecable. Por eso el rootfs se recrea sin esos features.
set -eu
ADB="${ADB:-adb}"
IMG="${1:?falta la imagen del rootfs}"
BOOT_IMG="${BOOT_IMG:?falta el boot.img}"
DST=/dev/block/by-name/userdata
CHUNK_MB=100

echo "=== 1) desmontar USERDATA (TWRP lo monta como /data) ==="
"$ADB" shell "umount /sdcard 2>/dev/null; umount /data 2>/dev/null; sync; mount | grep mmcblk0p47 || echo '(desmontado)'" 2>&1 | tr -d '\r'

TOTAL=$(( ($(stat -c%s "$IMG") + 1048575) / 1048576 ))
echo "=== 2) escribir $TOTAL MB en USERDATA, en tramos de $CHUNK_MB MB ==="
OFF=0
while [ "$OFF" -lt "$TOTAL" ]; do
    C=$CHUNK_MB
    R=$((TOTAL - OFF))
    [ "$R" -lt "$C" ] && C=$R
    printf "  tramo %5d MB: " "$OFF"
    OUT=$("$ADB" shell "dd if=/dev/block/mmcblk0p45/zero 2>/dev/null; dd if=$IMG of=$DST bs=1M count=$C seek=$OFF conv=notrunc 2>&1 | tail -1" 2>&1 | tr -d '\r')
    echo "$OUT"
    case "$OUT" in
        *"No space"*|*error*|*denied*) echo "FALLO en $OFF"; exit 1;;
    esac
    OFF=$((OFF + C))
done

echo "=== 3) verificar el superblock (magic ext4 en 1024+56, UUID en 1024+104) ==="
"$ADB" shell "dd if=$DST bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1; dd if=$DST bs=1 skip=1128 count=16 2>/dev/null | od -An -tx1; dd if=$DST bs=1 skip=1144 count=16 2>/dev/null | od -An -c | head -1" 2>&1 | tr -d '\r'

echo "=== 4) kernel (pmos.stowaway=y) en BOOT ==="
cd "$(dirname "$BOOT_IMG")"
"$ADB" push ./"$(basename "$BOOT_IMG")" /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=150 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo "=== 5) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
