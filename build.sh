#!/bin/sh
# Construye la imagen de postmarketOS para el Samsung Galaxy A01 Core / M01 Core.
# Funciona en Linux (GitHub Actions, Codespace, WSL, máquina propia).
#
# Salida: ./out/ con boot.img y la imagen del rootfs, listos para flashear.
set -eu

WORKDIR="${WORKDIR:-$PWD}"
OUT="$WORKDIR/out"
export PATH="$HOME/.local/bin:$PATH"

# La particion BOOT del telefono mide 32 MB: si la imagen no entra, hay que
# probar con una UI mas liviana. UI=none deja solo la initfs con shell.
UI="${UI:-xfce4}"
FILESYSTEM="${FILESYSTEM:-ext4}"
# Timeout de pmbootstrap en segundos: el kernel compila en silencio y el default
# de CI (900 s) lo mata a mitad de camino.
PMB_TIMEOUT="${PMB_TIMEOUT:-5400}"
# SD=1 deja el rootfs en la microSD (root=/dev/mmcblk1p1) en vez de USERDATA,
# asi el almacenamiento interno del telefono queda intacto.
SD="${SD:-0}"
SD_ROOTFS_SIZE="${SD_ROOTFS_SIZE:-3G}"
export UI FILESYSTEM PMB_TIMEOUT SD SD_ROOTFS_SIZE

echo "== pmbootstrap =="
if ! command -v pmbootstrap >/dev/null 2>&1; then
    git clone --depth 1 https://gitlab.nura.eco/nura/pmbootstrap.git "$HOME/pmbootstrap"
    mkdir -p "$HOME/.local/bin"
    ln -sf "$HOME/pmbootstrap/pmbootstrap.py" "$HOME/.local/bin/pmbootstrap"
fi
pmbootstrap --version

echo "== paquetes del port en pmaports =="
yes "" | pmbootstrap init || true
APORTS="$(pmbootstrap config aports)"
mkdir -p "$APORTS/device/testing"
cp -r "$WORKDIR/packages/device-samsung-m013f" "$APORTS/device/testing/"
cp -r "$WORKDIR/packages/linux-samsung-m013f" "$APORTS/device/testing/"
if [ "$SD" = "1" ]; then
    # El cmdline del boot image tiene que apuntar a la particion de la microSD
    cp "$APORTS/device/testing/device-samsung-m013f/deviceinfo-sd" \
       "$APORTS/device/testing/device-samsung-m013f/deviceinfo"
    echo "SD=1: root=/dev/mmcblk1p1, rootfs de $SD_ROOTFS_SIZE en la tarjeta"
fi
pmbootstrap checksum device-samsung-m013f linux-samsung-m013f

echo "== configuracion =="
pmbootstrap config device samsung-m013f
pmbootstrap config user cheip
pmbootstrap config hostname cheip-os
pmbootstrap config timezone America/Asuncion
pmbootstrap config locale es_PY.UTF-8
pmbootstrap config ui "$UI"
pmbootstrap config service_manager openrc

echo "== kernel y device =="
# El kernel compila en silencio: sin subir el timeout, pmbootstrap lo mata a los
# 900 s (que es el default cuando detecta CI).
set +e
pmbootstrap -t "$PMB_TIMEOUT" build linux-samsung-m013f device-samsung-m013f
rc=$?
set -e
if [ "$rc" -ne 0 ]; then
    WORK="$(pmbootstrap config work)"
    echo "---- ultimas lineas de $WORK/log.txt ----"
    tail -n 150 "$WORK/log.txt" 2>/dev/null || sudo tail -n 150 "$WORK/log.txt" 2>/dev/null || true
    exit "$rc"
fi

echo "== instalacion y export =="
pmbootstrap install --password cyberdeck --filesystem "$FILESYSTEM"
rm -rf "$OUT"
pmbootstrap export "$OUT"
ls -la "$OUT"

if [ "$SD" = "1" ]; then
    echo "== rootfs para la microSD =="
    ROOTFS="$(ls "$OUT"/*.img 2>/dev/null | grep -v -E "boot\.img$" | head -1)"
    RAW="$OUT/rootfs-sd.img"
    if head -c 4 "$ROOTFS" | od -An -tx4 | grep -qi "3aff26ed"; then
        echo "la imagen es sparse: se convierte a raw"
        simg2img "$ROOTFS" "$RAW"
    else
        cp "$ROOTFS" "$RAW"
    fi
    e2fsck -fy "$RAW" || true
    resize2fs -f "$RAW" "$SD_ROOTFS_SIZE"
    truncate -s "$SD_ROOTFS_SIZE" "$RAW"
    e2fsck -fy "$RAW" || true
    rm -f "$ROOTFS"
    mv "$RAW" "$OUT/rootfs-sd.img"
    ls -la "$OUT"
fi

echo "== nota =="
echo "La particion BOOT del telefono mide 32 MB: si boot.img no entra, hay que"
echo "reducir el initramfs (deviceinfo_initfs_compression) antes de seguir."
