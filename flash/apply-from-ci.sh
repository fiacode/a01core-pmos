#!/bin/sh
# Descarga el artefacto de la ultima corrida exitosa y aplica rootfs + kernel.
#
# Uso:  sh flash/apply-from-ci.sh [run-id]
#
# Escribe en el telefono:
#   USERDATA <- rootfs-plain.img (ext4 sin 64bit/metadata_csum, UUID 646ccd52...)
#   BOOT     <- boot.img (initramfs con PID de USB estandar + pmos.stowaway=y)
#
# El rootfs se manda en trozos de 100 MB via /cache (la particion staging;
# la microSD es de capacidad falsa y no sirve, y la tmpfs de TWRP no aguanta).
set -eu
REPO="${REPO:-fiacode/a01core-pmos}"
W="${WORKDIR:-$PWD}"
RUN="${1:-}"
OUT="$W/out"

if [ -z "$RUN" ]; then
    RUN="$(gh run list -R "$REPO" --workflow build.yml --limit 8 --json databaseId,conclusion --jq '.[] | select(.conclusion=="success") | .databaseId' | head -1)"
fi
[ -n "$RUN" ] || { echo "no hay corridas exitosas"; exit 1; }
echo "== corrida $RUN =="

ART_ID="$(gh api "repos/$REPO/actions/runs/$RUN/artifacts" --jq '.artifacts[] | select(.name=="images") | .id' | head -1)"
[ -n "$ART_ID" ] || { echo "la corrida no tiene el artefacto 'images'"; exit 1; }

ZIP="$OUT/ci-$RUN.zip"
mkdir -p "$OUT"
echo "== descargando el artefacto (8 conexiones, reanudable) =="
sh "$W/flash/fetch-parallel.sh" "$ART_ID" "$ZIP" 8

echo "== descomprimiendo =="
rm -rf "$OUT/ci"; mkdir -p "$OUT/ci"
unzip -o -q "$ZIP" -d "$OUT/ci"
ls -la "$OUT/ci"

BOOT="$OUT/ci/boot.img"
ROOTFS="$OUT/ci/rootfs-plain.img"
[ -f "$BOOT" ] || { echo "falta boot.img"; exit 1; }
[ -f "$ROOTFS" ] || { echo "falta rootfs-plain.img"; exit 1; }

echo "== aplicando al telefono =="
ADB="${ADB:-adb}"
DST=/dev/block/by-name/userdata
CHUNK_MB=100

"$ADB" shell "umount /sdcard 2>/dev/null; umount /data 2>/dev/null; sync; mkdir -p /mnt/data; mount -t ext4 $DST /mnt/data && echo 'USERDATA montado' " 2>&1 | tr -d '\r'

TOTAL=$(( ($(stat -c%s "$ROOTFS") + 1048575) / 1048576 ))
echo "== rootfs: $TOTAL MB en tramos de $CHUNK_MB MB =="
dd if="$ROOTFS" of=/data/piece bs=1048576 count=$CHUNK_MB 2>/dev/null || true
OFF=0
while [ "$OFF" -lt "$TOTAL" ]; do
    C=$CHUNK_MB
    R=$((TOTAL - OFF))
    [ "$R" -lt "$C" ] && C=$R
    printf "  tramo %5d MB: " "$OFF"
    "$ADB" shell "dd if=/data/piece of=$DST bs=1M count=$C seek=$OFF conv=notrunc 2>&1 | tail -1" 2>&1 | tr -d '\r'
    OFF=$((OFF + C))
done
"$ADB" shell "rm -f /data/piece; sync" 2>&1 | tr -d '\r'

echo "== superblock (UUID 646ccd52... = el que espera el cmdline) =="
"$ADB" shell "dd if=$DST bs=1 skip=1128 count=16 2>/dev/null | od -An -tx1; dd if=$DST bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1" 2>&1 | tr -d '\r'

echo "== kernel en BOOT =="
cd "$OUT/ci"
"$ADB" push ./boot.img /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=150 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo "== reiniciar =="
"$ADB" reboot 2>&1 | head -1
