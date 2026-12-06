#!/usr/bin/env python3
"""Parchea el vbmeta del teléfono: byte 0x7b = 0x03 (flags 3, sin verificación).

Uso: python3 patch-vbmeta.py vbmeta.img
"""
import sys

if len(sys.argv) != 2:
    print("usage: patch-vbmeta.py <vbmeta.img>", file=sys.stderr)
    sys.exit(1)

path = sys.argv[1]
with open(path, "r+b") as f:
    f.seek(0x7B)
    old = f.read(1)[0]
    f.seek(0x7B)
    f.write(bytes([0x03]))
print(f"vbmeta: byte 0x7b {old:#04x} -> 0x03")
