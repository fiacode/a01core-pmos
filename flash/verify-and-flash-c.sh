#!/bin/sh
# Verifica los superblocks de /cache y USERDATA (UUID + etiqueta) y escribe el
# kernel variante C (cmdline sin pmos_*_uuid, para que el initramfs caiga al
# label) en BOOT.
set -eu
ADB="${ADB:-adb}"
W="${WORKDIR:-$PWD}"

echo "=== superblock de /cache (deberia ser pmOS_boot / 1956cf2b-...) ==="
"$ADB" shell "dd if=/dev/block/by-name/cache bs=1 skip=1024 count=256 2>/dev/null | od -An -tx1 -j104 -N16 | tr -s ' '; echo '--- label (offset 120, 16 bytes) ---'; dd if=/dev/block/by-name/cache bs=1 skip=1024 count=256 2>/dev/null | od -An -c -j120 -N16" 2>&1 | tr -d '\r'

echo
echo "=== superblock de USERDATA (deberia ser pmOS_root / 646ccd52-...) ==="
"$ADB" shell "dd if=/dev/block/by-name/userdata bs=1 skip=1024 count=256 2>/dev/null | od -An -tx1 -j104 -N16 | tr -s ' '; echo '--- label ---'; dd if=/dev/block/by-name/userdata bs=1 skip=1024 count=256 2>/dev/null | od -An -c -j120 -N16" 2>&1 | tr -d '\r'

echo
echo "=== kernel variante C en BOOT ==="
cd "$W/out"
"$ADB" push ./boot-C.img /cache/boot.img 2>&1 | tail -1
"$ADB" shell "dd if=/cache/boot.img of=/dev/block/by-name/boot bs=1M conv=fsync 2>&1 | tail -1; rm -f /cache/boot.img; sync" 2>&1 | tr -d '\r'
"$ADB" shell "dd if=/dev/block/by-name/boot bs=1 skip=84 count=150 2>/dev/null | tr -d '\0'" 2>&1 | tr -d '\r'

echo
echo "=== reiniciar ==="
"$ADB" reboot 2>&1 | head -1
