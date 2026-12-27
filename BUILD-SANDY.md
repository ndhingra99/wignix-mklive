# Building the sandy tree on the W520

The sandy tree is the ThinkPad W520's own: every package is built natively on the W520 with `-march=sandybridge` (`wignix-packages/common/build-profiles/x86_64_sandy.sh`), and its repository is published from there.

| directory | branch | what |
|---|---|---|
| wignix-packages | sandy | xbps-src tree (arch `x86_64_sandy`, repo `hostdir/binpkgs/sandy`) |
| wignix-mklive | sandy | package list, build scripts, disc builder, publish |
| wignix-kernel | sandy | the kernel source that the `linux-sandy` patches mirror |
| wignix-mesa, wignix-nouveau | sandy | the Quadro 2000M (GF106) nouveau/NVK work |
| others | sandy | installer, utilities, menubar, windowmaker, record, remote-desktop(-server) |

`wignix-packages/hostdir/keys/module-signing.pem` (the key that signs linux-sandy's modules) and `wignix-mklive/keys/` (the repository signing key) are not in git and travel with a copy of the tree.

## Steps (on the W520)

```
sudo xbps-install -S file binutils findutils make gawk bash sed gcc gcc-ada \
    perl bsdtar gzip patch util-linux pkg-config      # host tools, once
cd wignix-mklive
mkdir -p logs
./bootstrap-chroot.sh  > logs/bootstrap-chroot.log 2>&1  # once
./build-all.sh         > logs/build-all.log 2>&1         # resumable
./build-multilib.sh    > logs/build-multilib.log 2>&1    # the 32-bit set (Steam)
./build-multilib-missing.sh
./build-iso.sh                                           # iso/wignix-sandy-<date>.iso
./publish-repo.sh                                        # ssh://repo@wignix.net/sandy
```

What each step does:
- `bootstrap-chroot.sh` builds the build chroot from source and takes nothing from a prebuilt repository:
  1. `xbps-src bootstrap` builds base-chroot with the host's own compiler (plain -O2) and installs it as the chroot.
  2. `rebuild-chroot.sh` rebuilds every package of it inside that chroot with `-march=sandybridge` (the toolchain first), then recreates the chroot from those. It is resumable through `logs/rebuild-chroot.done`.
- `build-all.sh` builds the kernel and its modules, the boot tooling, `machines.txt`, `pkglist.txt` and the browsers (last). It cleans the chroot after every package. Packages already built are skipped. Failures go to `logs/build-all.failed`.
- `build-multilib.sh` builds the 32-bit packages in an i686 chroot.
- `publish-repo.sh` refuses a tree with uncommitted changes, so commit first.
