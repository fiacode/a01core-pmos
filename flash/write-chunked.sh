#!/bin/sh
# Escribe una imagen grande en un bloque del telefono por tramos.
#
# Uso:  sh flash/write-chunked.sh <imagen-local> <dispositivo-bloque-remoto>
#
# Por que: una escritura grande y sostenida a la microSD falla con ENOSPC
# (el controlador de la tarjeta se queda sin margen a los ~60 MB); escribiendo
# por tramos de 200 MB cada uno, todos los tramos pasan.
#
# La imagen se sube comprimida (los ceros del rootfs comprimen 4x) y se
# descomprime en el telefono antes de escribir.
set -eu

IMG="${1:?falta la imagen}"
DST="${2:?falta el bloque destino}"
ADB="${ADB:-adb}"
CHUNK_MB="${CHUNK_MB:-200}"
REMOTE="/data/chunk.img"

SIZE=$(stat -c%s "$IMG")
echo "== imagen: $SIZE bytes =="

echo "== subiendo (comprimido) =="
GZ="/tmp/chunk.img.gz"
gzip -1 -c "$IMG" > "$GZ"
"$ADB" push "$GZ" "$REMOTE.gz"
rm -f "$GZ"

echo "== descomprimiendo en el telefono =="
"$ADB" shell "gunzip -f $REMOTE.gz; ls -la $REMOTE" | tr -d '\r'

TOTAL=$(( (SIZE + 1024 * 1024 - 1) / (1024 * 1024) ))
echo "== escribiendo $TOTAL MB en tramos de $CHUNK_MB MB =="
OFFSET=0
while [ "$OFFSET" -lt "$TOTAL" ]; do
    COUNT=$CHUNK_MB
    REMAIN=$((TOTAL - OFFSET))
    [ "$REMAIN" -lt "$COUNT" ] && COUNT=$REMAIN
    printf "  tranche %6d MB (offset %d MB): " "$COUNT" "$OFFSET"
    OUT=$("$ADB" shell "dd if=$REMOTE of=$DST bs=1M count=$COUNT seek=$OFFSET conv=notrunc 2>&1 | tail -1" | tr -d '\r')
    echo "$OUT"
    case "$OUT" in
        *"No space"*|*"error"*|*"denied"*)
            echo "FALLO en el tranche del offset $OFFSET MB"
            exit 1
            ;;
    esac
    OFFSET=$((OFFSET + COUNT))
done

echo "== sincronizando =="
"$ADB" shell "sync" | tr -d '\r'
echo "== listo: $DST escrito =="
