#!/bin/sh
# Rescate: flashea un boot.img con "pmos.debug-shell" en el cmdline.
#
# Con ese token el initramfs de pmOS se detiene en debug_shell() antes de
# switch_root y ofrece:
#   - un getty root por USB-serie (acm.usb0 -> puerto COM en Windows)
#   - un getty en la pantalla
#   - telnetd en 172.16.42.1:23
#   - /pmOS_init.log con el log completo del arranque
#
# Uso (con el telefono en TWRP y el adb enumerando):
#   BOOT_IMG=out/bootpid/boot-debug.img sh flash/apply-rescue.sh
set -eu
ADB="${ADB:-adb}"
W="${WORKDIR:-$PWD}"
BOOT_IMG="${BOOT_IMG:?falta la ruta del boot.img}"

echo "=== 0) el telefono esta en TWRP? ==="
"$ADB" shell "getprop ro.product.device 2>/dev/null; ls /system/bin/mke2fs /sbin/mke2fs 2>/dev/null | head -2" 2>&1 | tr -d '\r'

echo
echo "=== 1) pstore (log de un posible panic del kernel de pmOS) ==="
"$ADB" shell "ls -la /sys/fs/pstore/ 2>/dev/null; for f in /sys/fs/pstore/*; do echo \"--- \$f\"; head -c 2000 \"\$f\"; done 2>/dev/null" 2>&1 | tr -d '\r'

echo
echo "=== 2) cmdline del boot.img que se va a flashear ==="
node tools/patch-cmdline.js "$BOOT_IMG" /tmp/rescue-cmdline-check.img --print 2>/dev/null || true

echo
echo "=== 3) escribir el boot.img en BOOT ==="
cd "$(dirname "$BOOT_IMG")"
"$ADB" push ./"$(basename "$BOOT_IMG")" /tmp/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/tmp/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /tmp/boot.img; sync" 2>&1 | tr -d '\r'
echo "--- cmdline leido de BOOT:"
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=64 count=512 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo
echo "=== 4) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
echo
echo "Esperando el puerto serie USB (acm.usb0). En Windows deberia aparecer un"
echo "'Dispositivo serie USB' (COMx) junto al adaptador 'UsbNcm Host Device'."
