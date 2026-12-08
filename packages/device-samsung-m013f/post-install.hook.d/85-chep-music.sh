#!/bin/sh
# Decodificadores del reproductor y arranque directo en el.
#
# La app en si (cheip-music.py, .desktop y la regla de udev) la instala el
# propio paquete del device; aqui solo lo que necesita el sistema.
set -e

# mpg123 (MP3), flac (FLAC), oggdec/opusdec (Ogg Vorbis y Opus) y aplay.
apk add --no-cache mpg123 flac vorbis-tools opusfile alsa-utils || \
    echo "aviso: no se pudieron instalar todos los decodificadores"

# El usuario debe poder leer el keypad (/dev/input/event*) para los botones.
if ! grep -q '^input:' /etc/group; then
    echo 'input:x:103:' >> /etc/group
fi

# Carpeta de musica
install -d -o cheip -g cheip /home/cheip/Music

# Arranque directo en el reproductor (XFCE queda como respaldo: se cierra con
# el boton de "Salir" del reproductor).
install -d /etc/xdg/xfce4/autostart
cat > /etc/xdg/xfce4/autostart/cheip-music.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Cheip Music
Exec=python3 /usr/bin/cheip-music
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

echo "Cheip Music listo"
