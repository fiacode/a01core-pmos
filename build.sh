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
WORK="$(pmbootstrap config work)"
rm -rf "$OUT"
pmbootstrap export "$OUT"
ls -la "$OUT"

# Imagen del rootfs lista para Odin (UMS) o para la microSD: un ext4 plano,
# hecho desde el arbol ya instalado con mkfs.ext4 -d. No depende del formato
# que pmbootstrap exporte (que es un contenedor con subparticiones y no se
# puede escribir tal cual en una particion).
if [ -n "${SHRINK:-}${SD:-}" ]; then
    ROOTFS_DIR="$WORK/chroot_rootfs_samsung-m013f"
    if [ -d "$ROOTFS_DIR" ]; then
        SIZE="${SHRINK:-${SD_ROOTFS_SIZE:-3G}}"
        echo "== imagen ext4 del rootfs ($SIZE) desde el arbol instalado =="
        mkfs.ext4 -q -F -L pmrootfs -d "$ROOTFS_DIR" "$OUT/rootfs.img" "$SIZE" || {
            echo "aviso: mkfs.ext4 -d fallo"
        }
        file "$OUT/rootfs.img" 2>/dev/null || true
        ls -la "$OUT/rootfs.img" 2>/dev/null || true
    fi
fi

# Reduce la imagen del rootfs: la de USERDATA sale de 12 GB (poco usada) y la
# escritura por Odin/fastboot tardaria Ages; 3 GB alcanzan de sobra y la
# particion destino es mas grande que el filesystem.
shrink_rootfs() {
    src="$1"
    dst="$2"
    size="$3"
    echo "== reduciendo el rootfs a $size =="
    echo "-- formato de la imagen exportada --"
    file "$src" || true
    head -c 16 "$src" | od -An -tx1 || true
    if head -c 4 "$src" | od -An -tx4 | grep -qi "3aff26ed"; then
        echo "la imagen es sparse (android): se convierte a raw"
        simg2img "$src" "$dst" || { echo "simg2img fallo"; return 1; }
    else
        cp "$src" "$dst"
    fi
    echo "-- formato tras la conversion --"
    file "$dst" || true
    e2fsck -fy "$dst" || true
    resize2fs -f "$dst" "$size" || { echo "resize2fs fallo"; return 1; }
    truncate -s "$size" "$dst"
    e2fsck -fy "$dst" || true
    echo "-- resultado --"
    file "$dst" || true
    ls -la "$dst"
}

if [ "$SD" = "1" ]; then
    ROOTFS="$(ls "$OUT"/*.img 2>/dev/null | grep -v -E "boot\.img$" | head -1)"
    if shrink_rootfs "$ROOTFS" "$OUT/rootfs-sd.img" "$SD_ROOTFS_SIZE"; then
        rm -f "$ROOTFS"
    else
        echo "aviso: no se pudo reducir la imagen, se deja la original"
        rm -f "$OUT/rootfs-sd.img"
    fi
    ls -la "$OUT"
elif [ -n "${SHRINK:-}" ]; then
    ROOTFS="$(ls "$OUT"/*.img 2>/dev/null | grep -v -E "boot\.img$" | head -1)"
    if shrink_rootfs "$ROOTFS" "$OUT/rootfs.img" "$SHRINK"; then
        rm -f "$ROOTFS"
    else
        echo "aviso: no se pudo reducir la imagen, se deja la original"
        rm -f "$OUT/rootfs.img"
    fi
    ls -la "$OUT"
fi

echo "== nota =="
echo "La particion BOOT del telefono mide 32 MB: si boot.img no entra, hay que"
echo "reducir el initramfs (deviceinfo_initfs_compression) antes de seguir."

# Plan B: recrear el rootfs SIN los features que el e2fsck de busybox (el unico
# que hay en el initramfs de pmOS) no entiende. Con 64bit/metadata_csum el
# initramfs hace "e2fsck -p", falla con >=4 y aborta con
# "Filesystem needs manual repair (fsck)", aunque el fs este impecable.
# El UUID y el label tienen que ser los que espera el cmdline del boot.img.
if [ -n "${CLEAN_ROOTFS:-}" ]; then
    echo "== recrear el rootfs sin 64bit/metadata_csum =="
    ROOTFS_DIR="$WORK/chroot_rootfs_samsung-m013f"
    if [ -d "$ROOTFS_DIR" ]; then
        # pmbootstrap deja "/boot ext2" en el fstab, pero el filesystem de boot
        # es ext4 y el driver ext2 no lo monta (usa extents): el servicio
        # localmount falla con "wrong fs type, bad superblock".
        # Todo esto va con sudo: el chroot deja ficheros de root (p.ej.
        # /etc/.pwd.lock) y mkfs.ext4 -d no los puede copiar sin permisos.
        # pmbootstrap deja /proc (y /sys) montados dentro del arbol: mkfs.ext4 -d
        # intenta copiar /proc/self/auxv y los symlinks que cambian en caliente
        # y aborta. Se desmontan antes de copiar el arbol.
        sudo umount -R "$ROOTFS_DIR/proc" 2>/dev/null || true
        sudo umount -R "$ROOTFS_DIR/sys" 2>/dev/null || true
        sudo umount -R "$ROOTFS_DIR/dev" 2>/dev/null || true
        # /etc/.pwd.lock (lo crea "passwd" en el chroot) es un DIRECTORIO de
        # root: "find -delete" no lo borra y mkfs.ext4 -d no lo puede copiar
        # ("Permission denied while opening .pwd.lock"). Se borra con rm -rf.
        sudo find "$ROOTFS_DIR" -name '*.lock' -exec rm -rf {} + 2>/dev/null || true
        if [ -d "$ROOTFS_DIR/etc/.pwd.lock" ]; then
            sudo rm -rf "$ROOTFS_DIR/etc/.pwd.lock"
        fi
        if [ -f "$ROOTFS_DIR/etc/fstab" ]; then
            sudo sed -i 's| /boot ext2 | /boot ext4 |' "$ROOTFS_DIR/etc/fstab"
            cat "$ROOTFS_DIR/etc/fstab"
        fi
        # Los .apk descargados se quedan en el arbol del chroot y ocupan mas de
        # un gigabyte: no hacen falta en el rootfs final.
        sudo find "$ROOTFS_DIR" -name '*.apk' -delete 2>/dev/null || true
        sudo rm -rf "$ROOTFS_DIR"/var/cache/apk/* 2>/dev/null || true
        TREE_MB=$(sudo du -sm "$ROOTFS_DIR" 2>/dev/null | cut -f1)
        [ -n "${TREE_MB:-}" ] || TREE_MB=2048
        IMG_MB=$((TREE_MB + 512))
        echo "arbol del chroot: ${TREE_MB} MB -> imagen de ${IMG_MB} MB"
        if ! sudo mkfs.ext4 -q -F -L pmOS_root \
            -U 646ccd52-beb9-4ea0-97bf-2c84245321a3 \
            -O ^64bit,^metadata_csum,^metadata_csum_seed \
            -d "$ROOTFS_DIR" "$OUT/rootfs-plain.img" "${IMG_MB}M"; then
            echo "ERROR: no se pudo crear el rootfs plano (mkfs.ext4 -d fallo)"
            exit 1
        fi
        sudo chown "$(id -u):$(id -g)" "$OUT/rootfs-plain.img"
        echo "--- chequeo con el e2fsck viejo (busybox) no disponible aqui; ---"
        e2fsck -fn "$OUT/rootfs-plain.img" 2>&1 | tail -4 || true
        ls -la "$OUT/rootfs-plain.img"
    else
        echo "aviso: no encuentro el arbol del rootfs en $ROOTFS_DIR"
    fi
fi
