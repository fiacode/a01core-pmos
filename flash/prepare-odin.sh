#!/bin/sh
# Prepara los archivos AP y UMS para flashear el A01 Core con Odin (Windows).
#
# Uso:  sh flash/prepare-odin.sh <carpeta-de-imagenes> <carpeta-con-vbmeta>
#
# <carpeta-de-imagenes>  lo que descarga el CI (out/): boot.img y la imagen del rootfs
# <carpeta-con-vbmeta>  el backup del teléfono (a01core-dump) con vbmeta.img
#
# Sale:  ap.tar   (vbmeta.img + boot.img)   -> se flashea como AP
#        ums.tar  (userdata.img)             -> se flashea como UMS
set -eu

IMGDIR="${1:?falta la carpeta de imagenes}"
VBMETA_DIR="${2:?falta la carpeta con vbmeta.img}"
OUT="$IMGDIR/odin"
mkdir -p "$OUT"

BOOT="$IMGDIR/boot.img"
ROOTFS="$(ls "$IMGDIR"/*.img 2>/dev/null | grep -v -E "boot\.img$" | head -1)"
[ -f "$BOOT" ] || { echo "no encuentro boot.img en $IMGDIR"; exit 1; }
[ -n "$ROOTFS" ] || { echo "no encuentro la imagen del rootfs en $IMGDIR"; exit 1; }

echo "boot.img  : $(du -h "$BOOT" | cut -f1)"
echo "rootfs    : $(basename "$ROOTFS") $(du -h "$ROOTFS" | cut -f1)"

# 1. vbmeta parcheado: byte 0x7b = 0x03 (flags 3, desactiva la verificación)
cp "$VBMETA_DIR/vbmeta.img" "$OUT/vbmeta.img"
PYTHON="$(command -v python3 || command -v py)"; "$PYTHON" - "$OUT/vbmeta.img" <<'PY'
import sys
p = sys.argv[1]
with open(p, "r+b") as f:
    f.seek(0x7B)
    old = f.read(1)[0]
    f.seek(0x7B)
    f.write(bytes([0x03]))
print(f"vbmeta: byte 0x7b {old:#04x} -> 0x03")
PY

# 2. boot.img: pmbootstrap ya le pone SEANDROIDENFORCE (deviceinfo), por si acaso
if ! tail -c 16 "$BOOT" | grep -q SEANDROIDENFORCE; then
    printf 'SEANDROIDENFORCE' >> "$BOOT"
    echo "boot.img: añadido SEANDROIDENFORCE"
else
    echo "boot.img: SEANDROIDENFORCE ya estaba"
fi

# 3. rootfs -> userdata.img en formato raw (Odin no entiende sparse)
PYTHON="$(command -v python3 || command -v py)"; "$PYTHON" "$(dirname "$0")/sparse2raw.py" "$ROOTFS" "$OUT/userdata.img"
echo "userdata  : $(du -h "$OUT/userdata.img" | cut -f1)"

# 4. Los dos tars que espera Odin
tar -cf "$OUT/ap.tar" -C "$OUT" vbmeta.img boot.img
cp "$BOOT" "$OUT/boot.img"
tar -cf "$OUT/ums.tar" -C "$OUT" userdata.img

echo
echo "Listo para Odin:"
ls -la "$OUT"/*.tar
echo
echo "Odin: AP = ap.tar, UMS = ums.tar, y marcar 'Auto Reboot'."
echo "El teléfono tiene que estar en Download Mode (Vol Up + Vol Down + cable USB)."
