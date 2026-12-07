#!/bin/sh
# Baja el artefacto 'images' de una corrida del CI, con reintentos y reanudacion.
#
# Uso:  sh flash/fetch-artifact.sh [run-id]
#
# gh run download se corta solo con esta red (unexpected EOF a los 200 MB), asi
# que se baja el zip del artefacto con curl (--retry y -C - para reanudar) y se
# descomprime en ./out/.
set -eu

REPO="${REPO:-fiacode/a01core-pmos}"
RUN="${1:-}"
WORKDIR="${WORKDIR:-$PWD}"
OUT="$WORKDIR/out"

if [ -z "$RUN" ]; then
    RUN="$(gh run list -R "$REPO" --workflow build.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
fi
[ -n "$RUN" ] || { echo "no encuentro ninguna corrida"; exit 1; }

ART_ID="$(gh api "repos/$REPO/actions/runs/$RUN/artifacts" --jq '.artifacts[] | select(.name=="images") | .id' | head -1)"
[ -n "$ART_ID" ] || { echo "la corrida $RUN no tiene el artefacto 'images'"; exit 1; }

TOKEN="$(gh auth token)"
ZIP="$OUT/images.zip"
mkdir -p "$OUT"

echo "== bajando el artefacto $ART_ID de la corrida $RUN =="
for attempt in 1 2 3 4 5 6 7 8; do
    curl -L -C - \
        -H "Authorization: Bearer $TOKEN" \
        -H "Accept: application/vnd.github+json" \
        -o "$ZIP" \
        "https://api.github.com/repos/$REPO/actions/artifacts/$ART_ID/zip" \
        --retry 5 --retry-all-errors --retry-delay 5 --max-time 1800 \
        && break
    echo "intento $attempt: la descarga se corto, se reanuda"
    ls -la "$ZIP" 2>/dev/null || true
done

ls -la "$ZIP"
echo "== descomprimiendo =="
rm -rf "$OUT/images"
unzip -o -q "$ZIP" -d "$OUT/images"
ls -la "$OUT/images"
echo "Listo: las imagenes estan en $OUT/images"
