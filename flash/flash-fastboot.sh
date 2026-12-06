#!/bin/sh
# Flashea la imagen de postmarketOS en el A01 Core por fastboot.
#
# Uso:  sh flash/flash-fastboot.sh <carpeta-de-imagenes> <carpeta-con-backup>
#
# <carpeta-de-imagenes>  out/ del build de CI: boot.img y la imagen del rootfs
# <carpeta-con-backup>   a01core-dump/ con boot.img y vbmeta.img de LineageOS
#
# Que escribe en el telefono (y como volver atras):
#   BOOT     -> se reemplaza con el kernel de pmOS.  Se vuelve a atras con
#               flash/flash-fastboot.sh --revert
#   VBMETA   -> se parchea (byte 0x7b = 0x03) para que el bootloader acepte
#               la imagen.  Se vuelve a atras con el vbmeta.img del backup.
#   USERDATA -> se reemplaza con el rootfs de pmOS.  BORRA apps, ajustes y fotos
#               del telefono (todo respaldado en a01core-dump/).
set -eu

IMGDIR="${1:?falta la carpeta de imagenes}"
BACKUP="${2:?falta la carpeta con el backup}"
REVERT="${3:-}"

FASTBOOT="${FASTBOOT:-fastboot}"
BOOT_SIZE_MAX=33554432   # la particion BOOT del telefono: 32 MB

echo "== fastboot: dispositivos =="
"$FASTBOOT" devices
if ! "$FASTBOOT" devices | grep -q .; then
    echo "No hay ningun telefono en fastboot. Conectalo en modo bootloader."
    exit 1
fi

if [ "$REVERT" = "--revert" ]; then
    echo "== vuelta atras a LineageOS =="
    "$FASTBOOT" flash boot "$BACKUP/boot.img"
    "$FASTBOOT" flash vbmeta "$BACKUP/vbmeta.img"
    "$FASTBOOT" reboot
    echo "Listo: el telefono vuelve a LineageOS con el boot.img respaldado."
    exit 0
fi

BOOT="$IMGDIR/boot.img"
ROOTFS="$(ls "$IMGDIR"/*.img 2>/dev/null | grep -v -E "boot\.img$" | head -1)"
[ -f "$BOOT" ] || { echo "no encuentro boot.img en $IMGDIR"; exit 1; }
[ -n "$ROOTFS" ] || { echo "no encuentro la imagen del rootfs en $IMGDIR"; exit 1; }

BOOT_BYTES=$(wc -c < "$BOOT")
echo "boot.img  : $BOOT_BYTES bytes"
if [ "$BOOT_BYTES" -gt "$BOOT_SIZE_MAX" ]; then
    echo "ATENCION: boot.img no entra en la particion BOOT de 32 MB."
    echo "Hay que rehacer el build con una UI mas liviana (UI=none)."
    exit 1
fi

# vbmeta parcheado: byte 0x7b = 0x03 (flags 3, sin verificacion)
cp "$BACKUP/vbmeta.img" "$IMGDIR/vbmeta-patched.img"
python3 - "$IMGDIR/vbmeta-patched.img" <<'PY'
import sys
p = sys.argv[1]
with open(p, "r+b") as f:
    f.seek(0x7B)
    old = f.read(1)[0]
    f.seek(0x7B)
    f.write(bytes([0x03]))
print(f"vbmeta: byte 0x7b {old:#04x} -> 0x03")
PY

echo "== flash boot =="
"$FASTBOOT" flash boot "$BOOT"

echo "== flash vbmeta =="
"$FASTBOOT" flash vbmeta "$IMGDIR/vbmeta-patched.img" || echo "aviso: no se pudo escribir vbmeta (puede no hacer falta)"

echo "== flash userdata (borra los datos del telefono) =="
"$FASTBOOT" flash userdata "$ROOTFS" || {
    echo "El fastboot de este MTK no acepta userdata."
    echo "Para esta particion hace falta Odin/UMS (odin4 u Odin en Windows)."
    exit 3
}

echo "== reinicio =="
"$FASTBOOT" reboot
echo "Listo. Para volver atras: sh flash/flash-fastboot.sh <imagenes> <backup> --revert"
