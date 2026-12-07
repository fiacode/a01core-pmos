// Parchea el cmdline de una imagen de boot ANDROID! (header v2).
//   uso: node tools/patch-cmdline.js <boot.img> <cmdline> <salida.img>
// El cmdline vive en el header, offset 64, 512 bytes (NUL-terminated).
const fs = require('fs');

const [, , inFile, cmdline, outFile] = process.argv;
if (!inFile) {
  console.error('uso: node tools/patch-cmdline.js <in.img> "<cmdline>" <out.img>');
  process.exit(1);
}

const buf = fs.readFileSync(inFile);
if (buf.toString('ascii', 0, 8) !== 'ANDROID!') {
  console.error('no es una imagen ANDROID!: ' + buf.toString('ascii', 0, 8));
  process.exit(1);
}

if (cmdline === '--print') {
  console.log(buf.toString('ascii', 64, 64 + 512).replace(/\0.*/, ''));
  process.exit(0);
}

const headerVersion = buf.readUInt32LE(0x28);
const pageSize = buf.readUInt32LE(0x24);
const name = buf.toString('ascii', 48, 64).replace(/\0.*/, '');
console.log('in        : ' + inFile);
console.log('nombre    : ' + name);
console.log('version hd: ' + headerVersion);
console.log('page size : ' + pageSize);

if (Buffer.byteLength(cmdline) + 1 > 512) {
  console.error('el cmdline no cabe en 512 bytes: ' + Buffer.byteLength(cmdline));
  process.exit(1);
}

buf.fill(0, 64, 64 + 512);
buf.write(cmdline, 64, 'ascii');

fs.writeFileSync(outFile, buf);
console.log('cmdline   : ' + cmdline);
console.log('longitud  : ' + Buffer.byteLength(cmdline));
console.log('escrito   : ' + outFile);
