// Lista las entradas del cpio (newc) con su tipo: symlink, dir o archivo.
const fs = require('fs');
const zlib = require('zlib');

let d = fs.readFileSync(process.argv[2]);
if (d[0] === 0x1f && d[1] === 0x8b) d = zlib.gunzipSync(d);

const filter = process.argv[3];
let off = 0;
while (off + 110 <= d.length) {
  const magic = d.toString('ascii', off, off + 6);
  if (magic !== '070701' && magic !== '070702') break;
  const hex = (n) => parseInt(d.toString('ascii', off + n, off + n + 8), 16);
  const fsize = hex(54);
  const nsize = hex(94);
  const mode = hex(14);
  const name = d.toString('utf8', off + 110, off + 110 + nsize - 1);
  let ds = off + 110 + nsize;
  ds += (4 - (ds % 4)) % 4;
  const type = mode & 0o170000;
  let kind = 'archivo';
  if (type === 0o120000) kind = 'symlink -> ' + d.toString('utf8', ds, ds + fsize).replace(/\0.*/, '');
  else if (type === 0o040000) kind = 'dir';
  if (!filter || name === filter || name.startsWith(filter)) {
    console.log(name.padEnd(24), 'modo 0' + mode.toString(8).padStart(6, '0'), kind);
  }
  off = ds + fsize;
  off += (4 - (off % 4)) % 4;
  if (name === 'TRAILER!!!') break;
}
