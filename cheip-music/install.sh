#!/bin/sh
# Instala "Cheip Music" en el telefono (desde el PC, con adb).
#
#   sh cheip-music/install.sh
#
# Descarga los decodificadores de Alpine (mpg123, flac, vorbis-tools, opusfile)
# para armv7, los sube al telefono y los instala; copia la app, el launcher y
# la regla de udev para los botones; y mete al usuario en el grupo "input".
set -eu

ADB="${ADB:-/c/Users/USER/AppData/Local/Android/Sdk/platform-tools/adb.exe}"
W="$(cd "$(dirname "$0")/.." && pwd)"
DEST=/data/local/tmp
APKS="$W/out/apk"
MIRROR=https://dl-cdn.alpinelinux.org/alpine/edge/community/armv7

PKGS="mpg123 flac vorbis-tools opusfile"

# --- resolver versiones con el APKINDEX del CDN ---
echo "== versiones =="
INDEX="$APKS/edge-community-armv7-index.tar.gz"
mkdir -p "$APKS"
if [ ! -f "$INDEX" ]; then
    curl -sL "$MIRROR/../community/armv7/APKINDEX.tar.gz" -o "$INDEX"
fi
for p in $PKGS; do
    v=$(tar -xzO -f "$INDEX" APKINDEX 2>/dev/null | grep -A3 "^P:$p\$" | grep "^V:" | head -1 | cut -d: -f2)
    echo "$p -> $v"
    curl -sL -o "$APKS/$p-$v.apk" "$MIRROR/$p-$v.apk"
done

# --- subir e instalar en el telefono ---
echo "== subir al telefono =="
"$ADB" shell "mkdir -p $DEST"
for f in "$APKS"/*.apk; do
    case "$(basename "$f")" in
        *index*) continue;;
    esac
    "$ADB" push "$f" "$DEST/$(basename "$f")" >/dev/null
    echo "  $(basename "$f")"
done

echo "== instalar =="
"$ADB" shell "echo cyberdeck | sudo -S apk add --allow-untrusted $DEST/*.apk 2>&1 | tail -5"

echo "== instalar la app =="
"$ADB" push "$W/cheip-music/cheip-music.py" /data/local/tmp/cheip-music.py >/dev/null
"$ADB" push "$W/cheip-music/cheip-music.desktop" /data/local/tmp/cheip-music.desktop >/dev/null
"$ADB" push "$W/cheip-music/99-chep-music.rules" /data/local/tmp/99-chep-music.rules >/dev/null
"$ADB" shell "echo cyberdeck | sudo -S sh -c '
    install -m 755 /data/local/tmp/cheip-music.py /usr/bin/cheip-music
    install -m 644 /data/local/tmp/cheip-music.desktop /usr/share/applications/cheip-music.desktop
    install -m 644 /data/local/tmp/99-chep-music.rules /etc/udev/rules.d/99-chep-music.rules
    mkdir -p /home/cheip/Music
    chown -R cheip:cheip /home/cheip/Music
    grep -q ^input: /etc/group || echo \"input:x:103:cheip\" >> /etc/group
    usermod -aG input cheip 2>/dev/null || true
    echo INSTALADO'"

echo "== prueba de audio (el dato que decide) =="
"$ADB" shell "echo cyberdeck | sudo -S sh -c '
    cat /proc/asound/cards 2>&1 | head -6
    echo ---
    aplay -l 2>&1 | head -6'"
