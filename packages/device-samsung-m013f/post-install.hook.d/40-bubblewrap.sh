#!/bin/sh
# bubblewrap 0.13 usa openat2() para resolver las rutas (kernel 5.6+). Este
# port corre con el kernel 4.14 del A01 Core, asi que bwrap falla con
# "Can't open source /usr: Function not implemented" y el cargador de iconos
# de GTK (glycin, que lo invoca como sandbox) aborta: los iconos no cargan y
# el escritorio XFCE se queda en negro.
# 0.10.0 es la ultima version que usa open() + MS_BIND y funciona con 4.14.
set -e

VER="0.10.0-r0"
URL="https://dl-cdn.alpinelinux.org/alpine/v3.20/main/armv7/bubblewrap-${VER}.apk"

if [ -x /usr/bin/bwrap ] && /usr/bin/bwrap --ro-bind /etc /etc --dev /dev /bin/true 2>/dev/null; then
    echo "bwrap ya funciona: no hace falta tocarlo"
    exit 0
fi

if ! wget -q -O /tmp/bubblewrap.apk "$URL"; then
    echo "aviso: no se pudo descargar $URL (bwrap se queda como esta)"
    exit 0
fi

rm -rf /tmp/bw && mkdir -p /tmp/bw
tar -xzf /tmp/bubblewrap.apk -C /tmp/bw 2>/dev/null || true
if [ -f /tmp/bw/usr/bin/bwrap ]; then
    cp -a /usr/bin/bwrap /usr/bin/bwrap.orig 2>/dev/null || true
    cp /tmp/bw/usr/bin/bwrap /usr/bin/bwrap
    chmod 755 /usr/bin/bwrap
    echo "bubblewrap sustituido por ${VER}"
else
    echo "aviso: el apk no traia usr/bin/bwrap"
fi
rm -rf /tmp/bw /tmp/bubblewrap.apk
