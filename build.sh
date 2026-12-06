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
export UI FILESYSTEM PMB_TIMEOUT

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

echo "== nota =="
echo "La particion BOOT del telefono mide 32 MB: si boot.img no entra, hay que"
echo "reducir el initramfs (deviceinfo_initfs_compression) antes de seguir."
