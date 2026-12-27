# Machines

One file per WigNix x86_64 machine, sourced by `build-all.sh`, `build-iso.sh`
and `kernel-update.sh`. Everything else in the repository is shared.

| variable | what |
|---|---|
| `NAME` | the machine, in the disc's title |
| `KERNEL` | its kernel package, tuned for its CPU (the kernels conflict: one per machine) |
| `MACHINE_PKG` | its machine package: tuning, drivers, firmware; it pulls in `KERNEL` and the sysctl package. The installer picks it by DMI. |
| `MODULES` | out-of-tree kernel modules built against `KERNEL` |
| `PKGS` | extra packages for this machine's disc, beside `pkglist.txt` |
| `LIVE_CMDLINE` | extra kernel command line for the live disc |
| `QEMU_CPU` | the CPU model `kernel-update.sh` boot-tests the kernel on |
