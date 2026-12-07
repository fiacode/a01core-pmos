#!/bin/sh
# El greeter de LightDM (slick-greeter, GTK) muere al renderizar en este
# device: la GPU es una PowerVR sin firmware (PVR_K: All RGX Firmware image
# loads failed) y no hay GL utilizable. El servidor X si arranca (modesetting
# sobre /dev/dri/card0, 720x1480) y la sesion XFCE funciona, asi que se
# entra directamente con auto-login en vez de passar por el greeter.
set -e

USER_NAME="$(awk -F: '$3 >= 1000 && $3 < 65534 { print $1; exit }' /etc/passwd)"
[ -n "$USER_NAME" ] || USER_NAME="cheip"

mkdir -p /etc/lightdm
cat > /etc/lightdm/lightdm.conf <<EOF
[LightDM]
default-session=xfce

[Seat:*]
autologin-user=${USER_NAME}
autologin-user-timeout=0
autologin-session=xfce
EOF
