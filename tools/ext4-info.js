const fs = require('fs');

const file = process.argv[2];
const buf = fs.openSync(file, 'r');
const sb = Buffer.alloc(1024);
fs.readSync(buf, sb, 0, 1024, 0);
const be16 = (o) => sb.readUInt16BE(o);
const be32 = (o) => sb.readUInt32BE(o);
const le32 = (o) => sb.readUInt32LE(o);

const inodes = le32(0);
const blocksLo = le32(4);
const blocksHi = le32(0x150);
const logBlockSize = le32(24);
const blockSize = 1024 << logBlockSize;

const uuid = [];
for (let i = 0; i < 16; i++) uuid.push(sb.readUInt8(0x68 + i).toString(16).padStart(2, '0'));
const uuidStr = uuid.slice(0, 4).join('') + '-' + uuid.slice(4, 6).join('') + '-' + uuid.slice(6, 8).join('') + '-' + uuid.slice(8, 10).join('') + '-' + uuid.slice(10, 16).join('');

const label = sb.toString('ascii', 0x78, 0x88).replace(/\0.*$/, '');
const incompat = be32(0x60);
const roCompat = be32(0x64);
const incompatExt = be32(0x2c) | (be32(0x2c + 4) << 32);

const FEATS = {
  0x0001: 'COMPRESSION',
  0x0002: 'DIR_INDEX',
  0x0004: 'IMAGIC_INODES',
  0x0008: 'RECOVER',
  0x0010: 'HAS_JOURNAL',
  0x0020: 'EXT_ATTR',
  0x0040: 'RESIZE_INODE',
  0x0080: 'DIR_NLINK',
  0x0100: 'EXTRA_ISIZE',
  0x0200: 'HAS_SNAPSHOT',
  0x0400: 'QUOTA',
  0x0800: 'BIGALLOC',
  0x1000: 'METADATA_CSUM',
  0x2000: 'REPLACEMENT',
  0x4000: 'READONLY',
  0x8000: 'PROJECT',
};

console.log('archivo            : ' + file);
console.log('magic              : 0x' + be16(0x38).toString(16) + ' (EFS2=' + (be16(0x38) === 0xef53) + ')');
console.log('block size         : ' + blockSize);
console.log('blocks total       : ' + (blocksLo + blocksHi * 2 ** 32) + ' => ' + ((blocksLo + blocksHi * 2 ** 32) * blockSize / 1024 / 1024).toFixed(1) + ' MiB');
console.log('inodes             : ' + inodes);
console.log('UUID               : ' + uuidStr);
console.log('label              : "' + label + '"');
console.log('incompat (0x60)    : 0x' + incompat.toString(16).padStart(8, '0'));
console.log('ro_compat (0x64)   : 0x' + roCompat.toString(16).padStart(8, '0'));
console.log('incompat_ext       : 0x' + incompatExt.toString(16));
console.log('features:');
for (const [bit, name] of Object.entries(FEATS)) {
  if (incompat & bit) console.log('  incompat  ' + name);
  if (roCompat & bit) console.log('  ro_compat ' + name);
}
const sState = be16(0x3a);
console.log('s_state            : 0x' + sState.toString(16) + ' (01=clean, 02=needs repair)');
fs.closeSync(buf);
