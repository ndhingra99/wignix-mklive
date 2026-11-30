# NVIDIA firmware on the live disc

The disc can carry NVIDIA's firmware for the Quadro 2000M of the ThinkPad
W520. The files are NVIDIA's and are not redistributable, so they are in no
WigNix repository: `live-include/usr/lib/firmware/` is listed in
`.gitignore`, and whoever builds a disc extracts them on the build machine.
The disc builds and installs without them.

## What it is for

The W520's NVIDIA GPU (GF106, "NVC3", a Fermi chip) runs on the nouveau
driver. Two things on it need code that only NVIDIA ships:

- **Video decoding.** The decode engines (`nvc0_bsp`, `nvc0_vp`, `nvc0_ppp`,
  the `nv*_fuc084/085/086` files) and Mesa's bitstream helpers (`vuc-*`,
  `nv84_*`) give VA-API and VDPAU hardware decoding of H.264, MPEG-2,
  MPEG-4 and VC-1. Without them video is decoded on the CPU.
- **The graphics context switch.** `nvc3_fuc409c`, `nvc3_fuc409d`,
  `nvc3_fuc41ac` and `nvc3_fuc41ad` are NVIDIA's context-switch firmware
  for this chip. `linux-sandy` uses them when they are present and
  nouveau's own firmware otherwise; with NVIDIA's, every channel gets a
  ZCULL save buffer, which the nvc0 ZCULL support in WigNix's Mesa uses.
  The kernel reads them when the driver loads, from the initramfs.

Why on the disc: the installer copies the live system to the drive and
never needs a network, so firmware that is on the disc is on the installed
system from the first boot. Nothing else on the disc or on the Mac Pro 6,1
uses it.

## Getting it

The files come out of NVIDIA's Linux driver 325.15, the release the
extractor is written for. The `nouveau-firmware`
package in `wignix-packages` holds the two tools: `nouveau-firmware-fetch`
(downloads the driver from NVIDIA, checks its sha256, extracts) and
`extract_firmware.py` (Ilia Mirkin's extractor, MIT).

From this directory, with `wignix-packages` checked out beside it:

```
F=../wignix-packages/srcpkgs/nouveau-firmware/files
NOUVEAU_FW_SHARE=$F sh $F/nouveau-firmware-fetch \
    live-include/usr/lib/firmware/nouveau
```

It downloads
`https://us.download.nvidia.com/XFree86/Linux-x86_64/325.15/NVIDIA-Linux-x86_64-325.15.run`
(about 50 MB; sha256
`01446fbd94f6eb3b2e1b3d3f2b06970bf470c3ee2cb1838b3d0c2416e6c74500`) and
leaves 66 files, 1.4 MB, in `live-include/usr/lib/firmware/nouveau/`. It
needs `curl`, `python3`, `tar`, `gzip` and `awk`. With the driver already
downloaded, pass it instead of fetching:

```
NOUVEAU_FW_RUN=/path/NVIDIA-Linux-x86_64-325.15.run \
NOUVEAU_FW_SHARE=$F sh $F/nouveau-firmware-fetch \
    live-include/usr/lib/firmware/nouveau
```

Then build the disc (`./build-iso.sh`); `live-include/` is copied over the
live system as it is.

## Without it on the disc

A system installed from a disc that has no firmware gets it from the
`nouveau-firmware` package, which `w520-modifications` depends on: its
install step runs `nouveau-firmware-fetch`, which needs a network. Offline
it prints a note; run this once online:

```
sudo nouveau-firmware-fetch
```

It installs into `/usr/lib/firmware/nouveau` and rebuilds the initramfs of
every installed kernel; reboot to use the graphics firmware.

## A public disc

Leave the directory empty when building an image for others to download,
and check that none got in:

```
ls live-include/usr/lib/firmware 2>/dev/null
```
