import sys
import paramiko
from PIL import Image

# Saca una foto de la pantalla del telefono leyendo /dev/fb0 por SSH.
#   uso: py tools/fb-shot.py [salida.png]
host = "172.16.42.1"
user = "cheip"
password = "cyberdeck"
out = sys.argv[1] if len(sys.argv) > 1 else "screen.png"

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect(host, username=user, password=password, timeout=15,
               look_for_keys=False, allow_agent=False)

cmd = "echo cyberdeck | sudo -S sh -c 'cat /dev/fb0'"
stdin, stdout, stderr = client.exec_command(cmd, get_pty=False)
data = stdout.read()
client.close()

w, h = 720, 1480
need = w * h * 4
if len(data) < need:
    raise SystemExit("framebuffer incompleto: %d de %d bytes" % (len(data), need))
data = data[:need]

img = Image.frombytes("RGB", (w, h), data, "raw", "BGRX")
img.save(out)
print("guardado %s (%d bytes de framebuffer)" % (out, need))
