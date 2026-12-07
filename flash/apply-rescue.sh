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
TMP=/data/local/tmp
# Sin esto, Git Bash convierte "/data/local/tmp/boot.img" en
# "C:/Program Files/Git/data/local/tmp/boot.img" y el archivo se escribe en el
# PC en vez de en el telefono (adb push "suceede" y luego el dd no lo encuentra).
export MSYS_NO_PATHCONV=1

echo "=== 0) el telefono esta en TWRP? ==="
"$ADB" shell "getprop ro.product.device 2>/dev/null; ls -ld /data/local/tmp 2>/dev/null" 2>&1 | tr -d '\r'

echo
echo "=== 1) pstore (log del kernel) ==="
"$ADB" shell "ls -la /sys/fs/pstore/ 2>/dev/null; wc -c /sys/fs/pstore/* 2>/dev/null" 2>&1 | tr -d '\r'
"$ADB" shell "tail -c 1500 /sys/fs/pstore/console-ramoops-0 2>/dev/null" 2>&1 | tr -d '\r'

echo
echo "=== 2) cmdline del boot.img que se va a flashear ==="
node tools/patch-cmdline.js "$BOOT_IMG" --print 2>&1 | grep -v UNDICI

echo
echo "=== 3) escribir el boot.img en BOOT ==="
cd "$(dirname "$BOOT_IMG")"
"$ADB" shell "mkdir -p $TMP" 2>&1 | tr -d '\r'
"$ADB" push ./"$(basename "$BOOT_IMG")" "$TMP/boot.img" 2>&1 | tail -1
"$ADB" shell "ls -l $TMP/boot.img" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=$TMP/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f $TMP/boot.img; sync" 2>&1 | tr -d '\r'

echo
echo "=== 4) verificar lo escrito en BOOT (NO se reinicia si no cuadra) ==="
CMDLINE=$("$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=64 count=512 2>/dev/null | tr -d '\0'" 2>/dev/null | tr -d '\r')
echo "$CMDLINE"
EXPECT="${EXPECT:-pmos.debug-shell}"
if [ -n "$EXPECT" ]; then
  case "$CMDLINE" in
    *"$EXPECT"*) echo "OK: la imagen quedo escrita (contiene '$EXPECT')" ;;
    *) echo "FALLO: BOOT no contiene '$EXPECT' -> NO se reinicia"; exit 1 ;;
  esac
else
  case "$CMDLINE" in
    *pmos_root_uuid*) echo "OK: la imagen quedo escrita" ;;
    *) echo "FALLO: cmdline inesperado -> NO se reinicia"; exit 1 ;;
  esac
fi

echo
echo "=== 5) reiniciar ==="
"$ADB" reboot 2>&1 | head -1
echo
echo "Esperando el puerto serie USB (acm.usb0). En Windows deberia aparecer un"
echo "'Dispositivo serie USB' (COMx) junto al adaptador USB de red."
