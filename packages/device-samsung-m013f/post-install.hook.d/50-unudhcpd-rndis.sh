#!/bin/sh
# El kernel de este port crea la interfaz del gadget USB con
# gether_setup_name_default("rndis") -> se llama "rndis0" (con NCM era "ncm0").
# El paquete unudhcpd-openrc de pmOS solo habilita la instancia
# "unudhcpd.usb0" (que apunta a la interfaz "usb0"), asi que el servidor DHCP
# nunca arranca y el PC no recibe IP por el enlace USB.
# Se crea la instancia para rndis0 y se fija el mismo servidor que usa el
# initramfs (172.16.42.1) para que el telefono quede en el rango del PC.
set -e

ln -sf /etc/init.d/unudhcpd /etc/init.d/unudhcpd.rndis0

mkdir -p /etc/conf.d
cat > /etc/conf.d/unudhcpd.rndis0 <<'EOF'
UNUDHCPD_SERVER="172.16.42.1"
UNUDHCPD_CLIENT="172.16.42.2"
EOF

rc-update add unudhcpd.rndis0 boot
rc-update del unudhcpd.usb0 boot || true
