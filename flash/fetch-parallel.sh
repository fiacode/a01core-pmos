#!/bin/sh
# Baja un artefacto de GitHub Actions con varias conexiones en paralelo.
#
# Uso:  sh flash/fetch-parallel.sh <artifact-id> [salida.zip] [conexiones]
#
# Con una conexion esta red da ~480 KB/s; con varias se llega a ~800 KB/s o mas,
# y con --retry no se pierde lo bajado si se corta.
set -eu

REPO="${REPO:-fiacode/a01core-pmos}"
ART="${1:?falta el id del artefacto}"
ZIP="${2:-$PWD/images.zip}"
PARTS="${3:-8}"
TOKEN="$(gh auth token)"
URL="https://api.github.com/repos/$REPO/actions/artifacts/$ART/zip"

mkdir -p "$(dirname "$ZIP")"
TMP="$(dirname "$ZIP")/.part"
mkdir -p "$TMP"

echo "== tamaño del artefacto =="
SIZE="$(curl -sIL -H "Authorization: Bearer $TOKEN" "$URL" | grep -i "^content-length" | tail -1 | tr -dc '0-9')"
[ -n "$SIZE" ] || { echo "no se pudo obtener el Content-Length"; exit 1; }
echo "$SIZE bytes"

CHUNK=$(( (SIZE + PARTS - 1) / PARTS ))
echo "== $PARTS conexiones de $CHUNK bytes =="

for i in $(seq 0 $((PARTS - 1))); do
    start=$(( i * CHUNK ))
    end=$(( start + CHUNK - 1 ))
    [ "$end" -ge "$SIZE" ] && end=$((SIZE - 1))
    [ "$start" -gt "$end" ] && continue
    part=$(printf "%s/part%03d" "$TMP" "$i")
    (
        curl -sL -H "Authorization: Bearer $TOKEN" -r "$start-$end" -o "$part" \
            --retry 8 --retry-all-errors --retry-delay 3 --max-time 5400 "$URL"
        got=$(stat -c%s "$part" 2>/dev/null || echo 0)
        want=$((end - start + 1))
        [ "$got" = "$want" ] || { echo "parte $i incompleta ($got de $want)"; exit 1; }
    ) &
done
wait

echo "== juntando =="
cat "$TMP"/part* > "$ZIP"
GOT=$(stat -c%s "$ZIP")
echo "descargado: $GOT de $SIZE bytes"
[ "$GOT" = "$SIZE" ] || { echo "el tamano no coincide"; exit 1; }
rm -rf "$TMP"
echo "== comprobando el zip =="
unzip -t "$ZIP" | tail -2
