const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

function parseCpio(buf) {
  const files = [];
  let off = 0;
  while (off + 110 <= buf.length) {
    const magic = buf.toString('ascii', off, off + 6);
    if (magic !== '070701' && magic !== '070702') break;
    const hex = (n) => parseInt(buf.toString('ascii', off + n, off + n + 8), 16);
    const filesize = hex(54);
    const namesize = hex(94);
    const nameStart = off + 110;
    const name = buf.toString('utf8', nameStart, nameStart + namesize - 1);
    let dataStart = nameStart + namesize;
    dataStart = dataStart + ((4 - (dataStart % 4)) % 4);
    if (name === 'TRAILER!!!') break;
    files.push({ name, size: filesize, mode: hex(6), dataStart });
    off = dataStart + filesize;
    off += (4 - (off % 4)) % 4;
  }
  return files;
}

const src = process.argv[2];
const outDir = process.argv[3];
const listOnly = process.argv[4] === '--list';
let data = fs.readFileSync(src);
if (data[0] === 0x1f && data[1] === 0x8b) data = zlib.gunzipSync(data);
const files = parseCpio(data);

if (listOnly) {
  for (const f of files) {
    console.log(f.mode.toString(8).padStart(7, '0') + ' ' + String(f.size).padStart(9) + ' ' + f.name);
  }
  console.log('--- ' + files.length + ' entradas');
} else {
  fs.mkdirSync(outDir, { recursive: true });
  for (const f of files) {
    const dest = path.join(outDir, f.name);
    if (f.size === 0) { fs.mkdirSync(dest, { recursive: true }); continue; }
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, data.slice(f.dataStart, f.dataStart + f.size));
  }
  console.log(files.length + ' entradas -> ' + outDir);
}
