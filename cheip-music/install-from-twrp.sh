#!/bin/sh
# Instala los decodificadores y la app "Cheip Music" en el rootfs de pmOS
# (el rootfs esta montado en /data mientras el telefono esta en TWRP).
set -eu
ADB="${ADB:-/c/Users/USER/AppData/Local/Android/Sdk/platform-tools/adb.exe}"
W="$(cd "$(dirname "$0")/.." && pwd)"
APKS="$W/out/apk"

export MSYS_NO_PATHCONV=1
# Con MSYS_NO_PATHCONV=1 las rutas locales NO se convierten, asi que tienen
# que ser relativas al directorio de trabajo.
cd "$W"

echo "== binarios de decodificacion =="
for b in mpg123 flac oggdec; do
    "$ADB" push "out/apk/x/usr/bin/$b" "/data/usr/bin/$b" >/dev/null
    echo "  /usr/bin/$b"
done

echo "== app =="
"$ADB" push "cheip-music/cheip-music.py" /data/usr/bin/cheip-music >/dev/null
"$ADB" push "cheip-music/cheip-music.desktop" /data/usr/share/applications/cheip-music.desktop >/dev/null
"$ADB" push "cheip-music/cheip-music-autostart.desktop" /data/etc/xdg/xfce4/autostart/cheip-music.desktop >/dev/null
"$ADB" push "cheip-music/99-chep-music.rules" /data/etc/udev/rules.d/99-chep-music.rules >/dev/null

echo "== permisos y grupo de los botones =="
"$ADB" shell 'chmod 755 /data/usr/bin/cheip-music /data/usr/bin/mpg123 /data/usr/bin/flac /data/usr/bin/oggdec;
    chown root:root /data/usr/bin/cheip-music /data/usr/bin/mpg123 /data/usr/bin/flac /data/usr/bin/oggdec;
    mkdir -p /data/home/cheip/Music /data/etc/udev/rules.d /data/etc/xdg/xfce4/autostart;
    chown -R cheip:cheip /data/home/cheip/Music;
    grep -q "^input:" /data/etc/group && sed -i "s|^input:\([^:]*\):\([^:]*\):.*|input:\1:\2:cheip|" /data/etc/group || echo "input:x:103:cheip" >> /data/etc/group;
    grep "^input:" /data/etc/group'

echo "== comprobacion de enlaces dinamicos =="
"$ADB" shell 'cd /data && for b in mpg123 flac oggdec; do echo "--- $b"; ldd usr/bin/$b 2>&1 | grep -i "not found" || echo "   ok"; done'
