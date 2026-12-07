#!/bin/sh
# GLib 2.84+ usa faccessat() con AT_SYMLINK_NOFOLLOW para comprobar si un
# archivo existe. musl solo acepta AT_EACCESS y, como el kernel 4.14 no tiene
# el syscall faccessat2 (Linux 5.8+), musl devuelve EINVAL -> GLib responde
# SIEMPRE "no existe" y avisa por consola:
#
#   GLib-GIO-CRITICAL: g_local_file_query_exists: faccessat doesn't support supplied flags
#
# Eso rompe todo lo que usa g_file_query_exists():
#   - garcon (el motor de menus de XFCE) se salta /usr/share/applications
#     -> el menu de Aplicaciones y el de Ajustes salen VACIOS
#   - GDesktopAppInfo sigue funcionando (usa stat), por eso los iconos del
#     escritorio y los .desktop si cargan.
#
# Solucion: glib 2.82.5, que todavia no usa ese camino. Se sustituyen solo las
# librerias (mismo SONAME) y se conservan las de 2.90 por si hay que volver
# atras. Verificado en el dispositivo: query_exists() -> True y los menus se
# llenan.
set -e

VER="2.82.5-r0"
URL="https://dl-cdn.alpinelinux.org/alpine/v3.21/main/armv7/glib-${VER}.apk"

if [ -e /usr/lib/libglib-2.0.so.0 ]; then
    # Si ya esta aplicado, no hacer nada.
    if ! grep -aq "faccessat doesn't support supplied flags" /usr/lib/libglib-2.0.so.0 2>/dev/null; then
        echo "glib ya parece el corregido"
        exit 0
    fi
fi

if ! wget -q -O /tmp/glib.apk "$URL"; then
    echo "aviso: no se pudo descargar $URL"
    exit 0
fi

rm -rf /tmp/glib && mkdir -p /tmp/glib
tar -xzf /tmp/glib.apk -C /tmp/glib 2>/dev/null || true

for l in libglib-2.0 libgobject-2.0 libgio-2.0 libgmodule-2.0 libgthread-2.0; do
    src="/tmp/glib/usr/lib/${l}.so.0.8200.5"
    [ -f "$src" ] || continue
    dst=$(readlink -f "/usr/lib/${l}.so.0" 2>/dev/null || echo "/usr/lib/${l}.so.0")
    if [ -f "$dst" ]; then
        cp -a "$dst" "${dst}.2.90.bak" 2>/dev/null || true
        cp -f "$src" "$dst"
        echo "sustituida $dst"
    fi
done

rm -rf /tmp/glib /tmp/glib.apk
