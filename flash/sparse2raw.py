#!/usr/bin/env python3
"""Convert an Android sparse image into a raw image.

pmbootstrap exports the rootfs as a sparse image (deviceinfo_flash_sparse="true"),
which is what heimdall wants. Odin/UMS wants a raw image, so we expand it here.

Sparse format: header of 28 bytes, then chunks.
"""
import struct
import sys

SPARSE_MAGIC = 0xED26FF3A
CHUNK_RAW = 0xCAC1
CHUNK_FILL = 0xCAC2
CHUNK_DONT_CARE = 0xCAC3
CHUNK_CRC32 = 0xCAC4


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: sparse2raw.py in.simg out.img", file=sys.stderr)
        return 1
    src, dst = sys.argv[1], sys.argv[2]
    with open(src, "rb") as f:
        magic = struct.unpack("<I", f.read(4))[0]
        if magic != SPARSE_MAGIC:
            # already raw: copy as is
            with open(dst, "wb") as o:
                o.write(open(src, "rb").read())
            print("not sparse, copied as is")
            return 0
        major, minor, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, checksum = struct.unpack(
            "<HHHHIIII", f.read(24)
        )
        f.seek(file_hdr_sz)
        print(f"sparse v{major}.{minor}: blk={blk_sz} blocks={total_blks} chunks={total_chunks}")
        with open(dst, "wb") as out:
            written = 0
            for _ in range(total_chunks):
                ctype, _reserved, chunk_sz, total_sz = struct.unpack("<HHII", f.read(chunk_hdr_sz))
                if ctype == CHUNK_RAW:
                    data = f.read(total_sz)
                    out.write(data)
                    written += len(data)
                elif ctype == CHUNK_FILL:
                    fill = f.read(4)
                    out.write(fill * (chunk_sz * blk_sz))
                    written += chunk_sz * blk_sz
                elif ctype == CHUNK_DONT_CARE:
                    out.write(b"\0" * (chunk_sz * blk_sz))
                    written += chunk_sz * blk_sz
                elif ctype == CHUNK_CRC32:
                    f.read(total_sz)
                else:
                    print(f"unknown chunk type {ctype:#x}", file=sys.stderr)
                    return 2
        print(f"wrote {written} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
