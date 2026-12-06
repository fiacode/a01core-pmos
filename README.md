# pmOS para Samsung Galaxy A01 Core (MT6739)

Imágenes de postmarketOS para el **Samsung Galaxy A01 Core** (SM-A013F/G/M) y el
**Galaxy M01 Core** (SM-M013F): misma placa, MediaTek **MT6739** (4x A53 1.5 GHz,
PowerVR GE8100, 1 GB RAM, pantalla 720x1480).

El CI compila la imagen con el kernel downstream 4.14.141 del port
(árbol `android_kernel_samsung_a01core`) y deja los `.img` listos para flashear.

Esto es la **fase A**: pmOS real (XFCE4) para medir el hardware. La interfaz de
Cheip OS necesita kernel mainline y display por KMS, y viene después.

## Build

Workflow **Build pmOS for Samsung Galaxy A01 Core (MT6739)** → artefacto `images`:

- `boot.img` — kernel 4.14.141 + initramfs, formato boot.img de Samsung
  (offsets `kernel 0x00008000`, `tags 0x04000000`, `ramdisk 0x05000000`,
  `base 0x40000000`, páginas de 2048, `SEANDROIDENFORCE` al final)
- `samsung-m013f.img` — rootfs (ext4, sparse)

## Flasheo en el teléfono

1. Descargar el artefacto `images` y el backup `a01core-dump/vbmeta.img`.
2. Preparar los tars para Odin:

   ```sh
   sh flash/prepare-odin.sh <carpeta-con-las-imagenes> <carpeta-a01core-dump>
   ```

   Sale `ap.tar` (vbmeta parcheado + boot.img) y `ums.tar` (userdata.img raw).

3. En el teléfono: apagado, **Vol Up + Vol Down + cable USB** → Download Mode →
   confirmar con Vol Up.
4. En Odin: **AP** = `ap.tar`, **UMS** = `ums.tar`, marcar *Auto Reboot*, Start.

El `USERDATA` interno se reescribe: se pierden apps, ajustes y fotos del teléfono
(están respaldados en `a01core-dump/`). La partición `BOOT` se reemplaza: para
volver a LineageOS basta reflashear el `boot.img` del backup con Odin.

## Paquetes

- `packages/device-samsung-m013f` — deviceinfo (AT0764 de Odin: `seandroidenforce`,
  partición `vbmeta`, sparse) y cmdline del kernel
- `packages/linux-samsung-m013f` — kernel 4.14.141 + config + 4 parches
  (asm flags, check lxdialog, generación del DTB, mtkfb sin parpadeo)

Créditos: [Minha-D/postmarketOS-samsung-m013f](https://github.com/Minha-D/postmarketOS-samsung-m013f),
[MADHacker912/cyberos-m013f](https://github.com/MADHacker912/cyberos-m013f),
[almondnguyen/android_kernel_samsung_a01core](https://github.com/almondnguyen/android_kernel_samsung_a01core).
