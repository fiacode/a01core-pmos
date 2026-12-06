#!/bin/sh
# Descarga los artefactos del build de CI y arma los .tar para Odin.
#
# Uso:  sh flash/fetch-and-prepare.sh [run-id]
#
# Sin run-id usa la ultima corrida del workflow. Deja todo en ./out/odin/:
#   ap.tar   -> vbmeta parcheado + boot.img (particion BOOT)
#   ums.tar  -> userdata.img (particion USERDATA)
set -eu

REPO="${REPO:-fiacode/a01core-pmos}"
RUN="${1:-}"
WORKDIR="${WORKDIR:-$PWD}"
OUT="$WORKDIR/out"

if [ -z "$RUN" ]; then
    RUN="$(gh run list -R "$REPO" --workflow build.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
fi
[ -n "$RUN" ] || { echo "no encuentro ninguna corrida"; exit 1; }
echo "== descargando artefactos de la corrida $RUN =="
mkdir -p "$OUT"
gh run download "$RUN" -R "$REPO" --name images --dir "$OUT" || {
    echo "no se pudo descargar el artefacto 'images' (el build fallo?)"
    exit 1
}
ls -la "$OUT"

echo "== armando los .tar para Odin =="
sh "$WORKDIR/flash/prepare-odin.sh" "$OUT" "${BACKUP:-$WORKDIR/../a01core-dump}"

echo
echo "Listo. En Odin: AP = ap.tar, UMS = ums.tar, Auto Reboot, Start."
