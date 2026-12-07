#!/usr/bin/env python3
"""Convierte la imagen sparse de pmbootstrap (rootfs con subparticiones) a raw.

La imagen que exporta pmbootstrap para este dispositivo es un disco GPT con
particiones ext4 dentro, comprimido en formato sparse de Android. Odin (UMS) y
el dd del telefono necesitan la imagen cruda.

Nota: pmbootstrap escribe el campo total_sz de los chunks RAW con 12 bytes de
mas (el tamaño del chunk header). Los datos reales son chunk_sz * blk_sz, que es
lo que se lee aqui; asi se reconstruye el disco con el GPT y los UUID correctos
(comprobado contra pmos_root_uuid del cmdline del boot.img).

Uso: python3 sparse2raw.py in.simg out.img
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
        head = f.read(28)
        magic, _major, _minor, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, _cs = struct.unpack(
            "<IHHHHIIII", head
        )
        if magic != SPARSE_MAGIC:
            print("no es una imagen sparse: se copia tal cual", file=sys.stderr)
            with open(dst, "wb") as o, open(src, "rb") as i:
                o.write(i.read())
            return 0

        print(
            f"sparse: blk={blk_sz} bloques={total_blks} "
            f"({total_blks * blk_sz / 1024 / 1024:.0f} MB) chunks={total_chunks}"
        )
        f.seek(file_hdr_sz)
        written = 0
        with open(dst, "wb") as out:
            for _ in range(total_chunks):
                ch = f.read(chunk_hdr_sz)
                if len(ch) < chunk_hdr_sz:
                    break
                ctype, _res, chunk_sz, _total_sz = struct.unpack("<HHII", ch)
                if ctype == CHUNK_RAW:
                    data = f.read(chunk_sz * blk_sz)
                    out.write(data)
                    written += len(data)
                elif ctype == CHUNK_FILL:
                    fill = f.read(4)
                    # el valor de relleno son 4 bytes: se repite cada 4 bytes
                    out.write(fill * ((chunk_sz * blk_sz) // 4))
                    written += chunk_sz * blk_sz
                elif ctype == CHUNK_DONT_CARE:
                    out.write(b"\0" * (chunk_sz * blk_sz))
                    written += chunk_sz * blk_sz
                elif ctype == CHUNK_CRC32:
                    f.read(4)
                else:
                    print(f"chunk desconocido {ctype:#x}", file=sys.stderr)
                    return 2
        print(f"escrito {written} bytes ({written / 1024 / 1024:.0f} MB)")

    # Comprobacion: el disco reconstruido tiene que tener GPT y el rootfs
    with open(dst, "rb") as f:
        mbr = f.read(512)
        f.seek(512)
        gpt = f.read(8)
        if mbr[510:512] == b"\x55\xaa" and gpt == b"EFI PART":
            print("GPT: ok")
        else:
            print("aviso: no se ve el GPT en el principio de la imagen", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
