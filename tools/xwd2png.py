import struct
import sys
import zlib
from PIL import Image

# Convierte una captura XWD (salida de xwd -root) a PNG.
#   uso: py tools/xwd2png.py <entrada.xwd> <salida.png>

src, dst = sys.argv[1], sys.argv[2]
data = open(src, "rb").read()

fields = struct.unpack(">25I", data[:100])
(header_size, file_version, pixmap_format, pixmap_depth, width, height,
 xoffset, byte_order, bitmap_unit, bitmap_bit_order, bitmap_pad, bits_per_pixel,
 bytes_per_line, visual_class, red_mask, green_mask, blue_mask, bits_per_rgb,
 colormap_entries, ncolors, window_width, window_height, window_x, window_y,
 window_bdrwidth) = fields

print("xwd: %dx%d depth=%d bpp=%d bytes_per_line=%d ncolors=%d byte_order=%d"
      % (width, height, pixmap_depth, bits_per_pixel, bytes_per_line, ncolors, byte_order))

offset = header_size + ncolors * 12
pixels = data[offset:offset + bytes_per_line * height]

if bits_per_pixel == 32:
    rows = []
    for y in range(height):
        row = pixels[y * bytes_per_line: y * bytes_per_line + width * 4]
        # little endian (byte_order 0) -> B,G,R,X
        rows.append(bytes(b for i in range(0, len(row), 4) for b in (row[i + 2], row[i + 1], row[i])))
    img = Image.frombytes("RGB", (width, height), b"".join(rows))
else:
    raise SystemExit("formato no soportado: %d bpp" % bits_per_pixel)

img.save(dst)
print("guardado %s" % dst)
