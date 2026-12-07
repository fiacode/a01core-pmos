#!/bin/sh
# Aplica un artefacto de CI ya descargado: rootfs en USERDATA + kernel en BOOT.
#
# Uso:  sh flash/apply-local.sh <zip-descargado>
#
# Escribe en el telefono:
#   USERDATA <- rootfs-plain.img (ext4 sin 64bit/metadata_csum, UUID 646ccd52...)
#   BOOT     <- boot.img (initramfs de pmOS)
#
# Los trozos van por /cache (125 MB, particion descartable): la microSD es de
# capacidad falsa y la tmpfs de TWRP no aguanta; y USERDATA no sirve de staging
# porque es justo la particion destino.
set -eu
W="${WORKDIR:-$PWD}"
ZIP="${1:?falta el zip}"
OUT="$W/out/ci"
ADB="${ADB:-adb}"
DST=/dev/block/by-name/userdata
CHUNK_MB=100

rm -rf "$OUT"; mkdir -p "$OUT"
unzip -o -q "$ZIP" -d "$OUT"
BOOT="$OUT/boot.img"
ROOTFS="$OUT/rootfs-plain.img"
[ -f "$BOOT" ] || { echo "falta boot.img"; exit 1; }
[ -f "$ROOTFS" ] || { echo "falta rootfs-plain.img"; exit 1; }
ls -la "$OUT"

echo "=== 1) desmontar USERDATA (TWRP la monta como /sdcard) ==="
"$ADB" shell "umount /sdcard 2>/dev/null; umount /data 2>/dev/null; sync; mount | grep mmcblk0p47 || echo '(desmontada)'" 2>&1 | tr -d '\r'

echo "=== 2) comprobar que /cache tiene sitio ==="
"$ADB" shell "df -h /cache | tail -1" 2>&1 | tr -d '\r'

TOTAL=$(( ($(stat -c%s "$ROOTFS") + 1048575) / 1048576 ))
echo "=== 3) rootfs: $TOTAL MB en tramos de $CHUNK_MB MB (vía /cache) ==="
OFF=0
while [ "$OFF" -lt "$TOTAL" ]; do
    C=$CHUNK_MB
    R=$((TOTAL - OFF))
    [ "$R" -lt "$C" ] && C=$R
    # extraer el tramo del zip local y subirlo a /cache
    dd if="$ROOTFS" of=/tmp/piece bs=1048576 skip=$OFF count=$C 2>/dev/null
    "$ADB" push /tmp/piece /cache/piece >/dev/null 2>&1
    printf "  tramo %5d MB: " "$OFF"
    OUT2=$("$ADB" shell "dd if=/cache/piece of=$DST bs=1M count=$C seek=$OFF conv=notrunc 2>&1 | tail -1" 2>&1 | tr -d '\r')
    echo "$OUT2"
    case "$OUT2" in
        *"No space"*|*error*|*denied*) echo "FALLO en $OFF"; exit 1;;
    esac
    "$ADB" shell "rm -f /cache/piece" >/dev/null 2>&1
    rm -f /tmp/piece
    OFF=$((OFF + C))
done

echo "=== 4) superblock del USERDATA (UUID 646ccd52... esperado) ==="
"$ADB" shell "dd if=$DST bs=1 skip=1128 count=16 2>/dev/null | od -An -tx1; echo -n 's_state: '; dd if=$DST bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1" 2>&1 | tr -d '\r'

echo "=== 5) kernel en BOOT ==="
cd "$OUT"
"$ADB" push ./boot.img /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=150 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo "=== 6) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
