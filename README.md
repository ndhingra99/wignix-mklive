# wignix-mklive

Builds the WigNix i586 disk image for the IBM ThinkPad 770.

The image is an installed system, not an installer: write it to the IDE
drive with `dd` and boot. There is no CD, no live system and no encryption
on this branch.

## What the image is

- `/boot`, ext2, 128 MiB: room for two kernels with their initramfs.
- MBR partition table, GRUB for BIOS.
- `/`, ext4. The image is 2,400 MiB, so it fits a 4 GB drive, the smallest
  supported. On the first boot `wignix-growroot` grows the partition and
  the filesystem to the whole drive.
- The packages in `pkglist.txt`, from the `i586` branch of `wignix-packages`.
- User `wig`, password `wignix` (root the same). The first console logs
  `wig` in and starts dwm.
- Hostname `wignix`, America/Los_Angeles, US keyboard, en_US.UTF-8.
- Services: dhcpcd, dbus, usbmuxd, chronyd, zramen, alsa. sshd and
  wpa_supplicant are installed and off.

## Building

Check out `wignix-packages` (branch `i586`) next to this repository.
`BUILDING.md` there has the full cycle: building the packages, bringing in
upstream changes, the kernel.

```
./build-closure.sh        # cross-build the packages, logs in logs/
./mkimg.sh                # out/wignix-i586-<date>.img and its .sha256
./test-img.sh out/wignix-i586-<date>.img
```

`mkimg.sh` needs no root: it runs in a user namespace, fills the
filesystems with `mke2fs -d` and writes GRUB into the image itself.
`test-img.sh` boots a copy in QEMU as a Pentium on a 4 GB disk and checks
the boot, the first-boot growth, the services and the login. It cannot test
X, sound or the PC Card slots; those need the machine.

## Writing it to the drive

```
dd if=wignix-i586-<date>.img of=/dev/sdX bs=4M conv=fsync
```

## Files

| file | purpose |
| --- | --- |
| `mkimg.sh` | builds the image |
| `pkglist.txt` | the packages in the image |
| `include/` | files copied over the system: the console autologin and the X start |
| `build-closure.sh` | builds the packages of `pkglist.txt` |
| `test-img.sh` | QEMU test |
| `lib.sh` | shared shell helpers |
