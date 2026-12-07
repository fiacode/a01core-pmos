#!/bin/sh
# Escribe la imagen del rootfs de pmOS en la microSD del A01 Core.
#
# Uso:  sh flash/flash-sd-rootfs.sh <imagen-cruda.img>
#
# Que escribe en el telefono:
#   - la particion microSD completa (/dev/mmcblk1) con la imagen del rootfs
#     (disco GPT con pmOS_boot y pmOS_root dentro)
#   - NO toca USERDATA: apps, ajustes y fotos del telefono quedan intactos
#
# Requiere: el telefono en Android, con root (phhsu) y la tarjeta presente.
# La imagen del rootfs se copia al almacenamiento interno primero (el initfs de
# pmOS la encuentra por UUID, da igual donde este).
set -eu

IMG="${1:?falta la imagen del rootfs}"
ADB="${ADB:-adb}"
CARD="${CARD:-/dev/mmcblk1}"
REMOTE="/data/local/tmp/rootfs-pmos.img"

echo "== comprobando el telefono =="
"$ADB" devices | sed -n '2p'
[ -n "$("$ADB" devices | sed -n '2p')" ] || { echo "no hay telefono en adb"; exit 1; }
"$ADB" shell "su -c 'id'" | tr -d '\r'
"$ADB" shell "su -c 'ls /dev/block/mmcblk1 2>/dev/null || echo sin-tarjeta'" | tr -d '\r'

echo "== copiando la imagen al telefono (puede tardar) =="
"$ADB" push "$IMG" "$REMOTE"

echo "== desmontando la microSD =="
"$ADB" shell "su -c 'umount /storage/58B3-5E4F 2>/dev/null; umount /mnt/media_rw/58B3-5E4F 2>/dev/null; sync; true'" | tr -d '\r'

echo "== escribiendo el rootfs en la tarjeta (1,78 GB) =="
"$ADB" shell "su -c 'dd if=$REMOTE of=$CARD bs=4M conv=fsync 2>&1 | tail -3'" | tr -d '\r'

echo "== limpiando el temporal =="
"$ADB" shell "su -c 'rm -f $REMOTE; sync'" | tr -d '\r'

echo "== listo =="
echo "Ahora hay que flashear el kernel en BOOT (Odin, solo AP) y reiniciar."
