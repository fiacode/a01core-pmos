// Sondeo DHCP directedo a una interfaz concreta.
//   uso: node tools/dhcp-probe2.js <ip_local> <ip_servidor>
// Responde en 12 s si el telefono sirve DHCP sobre USB (NCM).
const dgram = require('dgram');

const localIp = process.argv[2];
const serverIp = process.argv[3] || '172.16.42.1';
if (!localIp) {
  console.error('uso: node tools/dhcp-probe2.js <ip_local> [ip_servidor]');
  process.exit(1);
}

const sock = dgram.createSocket({ type: 'udp4', reuseAddr: true });
sock.on('error', (e) => { console.error('error socket:', e.message); process.exit(1); });

sock.bind(68, localIp, () => {
  sock.setBroadcast(true);
  const xid = Math.floor(Math.random() * 0xffffffff);
  const mac = Buffer.from('aabbccddeeff', 'hex');
  const p = Buffer.alloc(240);
  p.writeUInt8(1, 0); p.writeUInt8(1, 1); p.writeUInt8(6, 2);
  p.writeUInt32BE(xid >>> 0, 4);
  p.writeUInt32BE(0x80000000, 8); p.writeUInt32BE(0, 12);
  mac.copy(p, 28);
  p.writeUInt32BE(0x00008000, 236);
  p.writeUInt32BE(0x00000000, 240 - 4);

  const msg = Buffer.concat([p, Buffer.from([53, 1, 3, 6, 255, 255, 255, 255])]);
  sock.send(msg, 67, '255.255.255.255', (err) => {
    if (err) { console.error('error envio:', err.message); process.exit(1); }
    console.log(`DISCOVER enviado desde ${localIp}:68 -> ${serverIp}:67`);
  });
});

sock.on('message', (msg) => {
  if (msg.length < 240) return;
  const op = msg.readUInt8(0);
  const yiaddr = [msg.readUInt8(16), msg.readUInt8(17), msg.readUInt8(18), msg.readUInt8(19)].join('.');
  console.log(`RECIBIDO op=${op} xid=${msg.readUInt32BE(4).toString(16)} yiaddr=${yiaddr} ` +
    `servidor=${[msg.readUInt8(20), msg.readUInt8(21), msg.readUInt8(22), msg.readUInt8(23)].join('.')} bytes=${msg.length}`);
  if (op === 2) {
    console.log('*** OFER DHCP: el telefono sirve DHCP sobre USB ***');
    process.exit(0);
  }
});

setTimeout(() => { console.log('sin respuesta en 12 s'); process.exit(2); }, 12000);
