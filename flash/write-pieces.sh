#!/bin/sh
# Escribe el rootfs plano de pmOS en la particion USERDATA del A01 Core,
# por trozos, usando /cache como area de staging (125 MB, descartable).
#
# Uso:  sh flash/write-pieces.sh <carpeta-con-los-trozos> [destino]
#
# Por que por trozos y no de una: el initramfs de pmOS busca el rootfs por UUID
# y el kernel no ve particiones anidadas, asi que el rootfs va plano (ext4) en
# la particion. Y el staging va en /cache y no en RAM: la tmpfs de TWRP son
# 479 MB y subir la imagen entera ahi mata al adbd (el telefono entra en loop).
set -eu

PIECES="${1:?falta la carpeta con los trozos}"
DST="${2:-/dev/block/by-name/userdata}"
ADB="${ADB:-adb}"
CHUNK_MB=117

echo "== destino: $DST =="
OFF=0
for f in "$PIECES"/piece*; do
    [ -f "$f" ] || continue
    SIZE=$(stat -c%s "$f")
    printf "trozo %-24s -> offset %4d MB: " "$(basename "$f")" "$OFF"
    "$ADB" push "$f" /cache/piece >/dev/null
    OUT=$("$ADB" shell "dd if=/cache/piece of=$DST bs=1M count=$CHUNK_MB seek=$OFF conv=notrunc conv=fsync 2>&1 | tail -1" | tr -d '\r')
    echo "$OUT"
    case "$OUT" in
        *"No space"*|*error*|*denied*)
            echo "FALLO en el offset $OFF MB"
            exit 1
            ;;
    esac
    "$ADB" shell "rm -f /cache/piece" >/dev/null
    OFF=$((OFF + CHUNK_MB))
done

echo "== verificado: $OFF MB escritos =="
"$ADB" shell "dd if=$DST bs=1M count=1 2>/dev/null | od -An -tx1 | head -2" | tr -d '\r'
"$ADB" shell "dd if=$DST bs=1024 count=1 2>/dev/null | head -c 8" | tr -d '\r'
echo "  (deberia verse 53ef = superblock ext4)"
