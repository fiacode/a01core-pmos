import sys
import paramiko

# SSH al telefono (pmOS) por el enlace USB RNDIS.
#   uso: py tools/ssh.py "comando" [usuario]
host = "172.16.42.1"
user = sys.argv[2] if len(sys.argv) > 2 else "root"
password = "cyberdeck"
cmd = sys.argv[1]

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect(host, username=user, password=password, timeout=15,
               look_for_keys=False, allow_agent=False)
chan = client.get_transport().open_session()
chan.get_pty()
chan.exec_command(cmd)
out = b""
while True:
    if chan.recv_ready():
        out += chan.recv(65536)
    elif chan.exit_status_ready():
        while chan.recv_ready():
            out += chan.recv(65536)
        break
sys.stdout.write(out.decode("utf-8", "replace"))
client.close()
