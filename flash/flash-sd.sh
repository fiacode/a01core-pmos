#!/bin/sh
# Instala postmarketOS en el A01 Core con el rootfs en la microSD.
#
# Uso:  sh flash/flash-sd.sh <carpeta-de-imagenes> <carpeta-con-backup>
#
# Que hace, en orden:
#   1. El rootfs (rootfs-sd.img) se copia al almacenamiento interno del telefono
#   2. Se desmonta la microSD y se escribe el rootfs sobre TODA la tarjeta
#      (el kernel la monta como root=/dev/mmcblk1, sin tabla de particiones)
#   3. Se flashea la particion BOOT con el kernel de pmOS (fastboot)
#   4. Se reinicia
#
# El USERDATA interno NO se toca: apps, ajustes y fotos siguen en el telefono.
# Vuelta atras: sh flash/flash-fastboot.sh <imagenes> <backup> --revert
set -eu

IMGDIR="${1:?falta la carpeta de imagenes}"
BACKUP="${2:?falta la carpeta con el backup}"
ADB="${ADB:-adb}"
FASTBOOT="${FASTBOOT:-fastboot}"

ROOTFS="$IMGDIR/rootfs-sd.img"
BOOT="$IMGDIR/boot.img"
[ -f "$ROOTFS" ] || { echo "no encuentro rootfs-sd.img en $IMGDIR"; exit 1; }
[ -f "$BOOT" ] || { echo "no encuentro boot.img en $IMGDIR"; exit 1; }

echo "== rootfs en la tarjeta =="
echo "imagen: $(du -h "$ROOTFS" | cut -f1)"

# 1. La imagen va al almacenamiento interno (la tarjeta esta montada como vfat)
echo "-- copiando al telefono (unos minutos) --"
"$ADB" push "$ROOTFS" /data/local/tmp/rootfs-sd.img

# 2. Desmontar la tarjeta y escribir el rootfs
echo "-- escribiendo el rootfs en la microSD --"
"$ADB" shell "su -c 'umount /storage/58B3-5E4F 2>/dev/null; umount /mnt/media_rw/58B3-5E4F 2>/dev/null; sync; dd if=/data/local/tmp/rootfs-sd.img of=/dev/mmcblk1 bs=4M conv=fsync'" 2>&1 | tail -3
"$ADB" shell "su -c 'rm -f /data/local/tmp/rootfs-sd.img'"

# 3. Kernel de pmOS en la particion BOOT
echo "-- flasheando el kernel (fastboot) --"
"$ADB" reboot bootloader
sleep 8
"$FASTBOOT" devices
"$FASTBOOT" flash boot "$BOOT"

# 4. vbmeta parcheado (para que el bootloader acepte la imagen)
cp "$BACKUP/vbmeta.img" "$IMGDIR/vbmeta-patched.img"
PYTHON="$(command -v python3 || command -v py)"
if [ -n "$PYTHON" ]; then
    "$PYTHON" "$(dirname "$0")/patch-vbmeta.py" "$IMGDIR/vbmeta-patched.img" || true
fi
"$FASTBOOT" flash vbmeta "$IMGDIR/vbmeta-patched.img" || echo "aviso: no se pudo escribir vbmeta"

echo "-- reiniciando --"
"$FASTBOOT" reboot
echo "Listo: pmOS deberia arrancar con el rootfs en la microSD."
echo "Si no arranca: sh flash/flash-fastboot.sh <imagenes> <backup> --revert"
