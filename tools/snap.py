import sys
import paramiko
from PIL import Image
import struct

# Captura la pantalla del telefono (X -> xwd) y la guarda como PNG.
#   uso: py tools/snap.py [salida.png]
out = sys.argv[1] if len(sys.argv) > 1 else "out/snap.png"

c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect("172.16.42.1", username="cheip", password="cyberdeck",
          look_for_keys=False, allow_agent=False)
cmd = ("echo cyberdeck | sudo -S env DISPLAY=:0 XAUTHORITY=/run/lightdm/root/:0 "
       "xwd -root -silent > /tmp/snap.xwd 2>/tmp/snap.err; "
       "ls -l /tmp/snap.xwd; cat /tmp/snap.err")
stdin, stdout, stderr = c.exec_command(cmd)
info = stdout.read().decode("utf-8", "replace")
sftp = c.open_sftp()
sftp.get("/tmp/snap.xwd", "/tmp/snap.xwd")
sftp.close()
c.close()
print(info.strip()[-300:])

data = open("/tmp/snap.xwd", "rb").read()
if len(data) < 100:
    raise SystemExit("captura vacia")
f = struct.unpack(">25I", data[:100])
header_size = f[0]
width, height = f[4], f[5]
byte_order = f[7]
bits_per_pixel = f[11]
bytes_per_line = f[12]
ncolors = f[19]
offset = header_size + ncolors * 12
pixels = data[offset:offset + bytes_per_line * height]
rows = []
for y in range(height):
    row = pixels[y * bytes_per_line: y * bytes_per_line + width * 4]
    rows.append(bytes(b for i in range(0, len(row), 4)
                      for b in (row[i + 2], row[i + 1], row[i])))
img = Image.frombytes("RGB", (width, height), b"".join(rows))
img.save(out)
print("guardado %s (%dx%d, %d bpp)" % (out, width, height, bits_per_pixel))
