// Sonda DHCP cruda: averigua si el servidor DHCP del telefono (unudhcpd) responde.
const dgram = require('dgram');
const os = require('os');

const BROADCAST = '255.255.255.255';
const PORT = 67;

function macToBuf(mac) {
  return Buffer.from(mac.replace(/[:-]/g, '').match(/../g).map(h => parseInt(h, 16)));
}

const iface = process.argv[2] || 'Ethernet 4';
const mac = process.argv[3] || 'E6:DD:EC:53:26:66';
const srcIp = process.argv[4] || '0.0.0.0';

const macBuf = macToBuf(mac);
const xid = Buffer.from([0x13, 0x37, 0xbe, 0xef]);
const chaddr = Buffer.concat([macBuf, Buffer.alloc(10)]);

const discover = Buffer.concat([
  Buffer.from([1, 1, 6, 0]),          // op=1 (request), htype=1 (ether), hlen=6, hops=0
  xid,                                // xid
  Buffer.from([0, 0]),                // secs
  Buffer.from([0, 0]),                // flags
  Buffer.from([0, 0, 0, 0]),          // ciaddr
  Buffer.from([0, 0, 0, 0]),          // yiaddr
  Buffer.from([0, 0, 0, 0]),          // siaddr
  Buffer.from([0, 0, 0, 0]),          // giaddr
  chaddr,
  Buffer.alloc(64),                   // sname
  Buffer.alloc(128),                  // file
  Buffer.from([99, 130, 83, 99]),     // magic cookie
  Buffer.from([53, 1, 3, 6]),         // param request list: mask, router, dns
  Buffer.alloc(300),
]);

const sock = dgram.createSocket({ type: 'udp4', reuseAddr: true });

sock.on('error', (e) => {
  console.log('ERROR socket:', e.code || e.message);
  process.exit(1);
});

sock.on('message', (msg, rinfo) => {
  const type = msg[0];
  const names = { 2: 'OFFER', 5: 'ACK' };
  const yiaddr = Array.from(msg.slice(16, 20)).join('.');
  const siaddr = Array.from(msg.slice(20, 24)).join('.');
  const xidOk = msg.slice(4, 8).equals(xid);
  console.log(`RECIBIDO ${names[type] || type} desde ${rinfo.address}:${rinfo.port} yiaddr=${yiaddr} siaddr=${siaddr} xid-coincide=${xidOk}`);
  sock.close();
  process.exit(0);
});

sock.bind(() => {
  try {
    sock.setBroadcast(true);
  } catch (e) { /* some privileges */ }
  const n = sock.send(discover, PORT, BROADCAST, (err) => {
    if (err) console.log('ERROR send:', err.code || err.message);
    else console.log(`DISCOVER enviado por ${iface} (mac ${mac})`);
  });
});

setTimeout(() => {
  console.log('SIN RESPUESTA DHCP en 6 s -> el servidor DHCP del telefono no responde');
  sock.close();
  process.exit(2);
}, 6000);
