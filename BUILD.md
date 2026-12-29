# Building WigNix x86_64

One package tree builds every WigNix x86_64 machine; one repository
(`ssh://repo@wignix.net/x86_64`) serves them all.

| machine | file | kernel | machine package |
|---|---|---|---|
| ThinkPad W520 | `machines/sandy.sh` | `linux-sandy` | `w520-modifications` |
| Mac Pro 6,1 | `machines/ivy.sh` | `linux-ivy` | `macpro2013-modifications` |
| ThinkPad X1 Nano | `machines/tiger.sh` | `linux-tiger` | `x1nano-modifications` |

- Every package is built for x86-64-v2 (`wignix-packages/common/build-profiles/x86_64.sh`), the floor all three CPUs share, so any x86_64 machine can build the whole tree.
- The kernels are the exception. Each one has its own config and patches (`wignix-packages/srcpkgs/linux-*/`), is tuned for its machine's CPU, and conflicts with the others: one kernel per machine.
- The machine package pulls in the kernel, the sysctl tuning, drivers and firmware. The installer picks it by DMI.
- Each machine has its own disc: `pkglist.txt` plus that machine's `PKGS` (`machines/README.md`).

| directory | branch | what |
|---|---|---|
| wignix-packages | x86_64 | xbps-src tree (arch `x86_64`, repo `hostdir/binpkgs/x86_64`) |
| wignix-mklive | x86_64 | package lists, machines, build scripts, disc builder, publish |
| wignix-installer | x86_64 | the installer (`wignix-installer` package) |
| wignix-kernel | sandy, ivy, tiger | each kernel's source, mirroring its patches |
| others | | menubar, windowmaker, record, remote-desktop(-server), mesa, nouveau, utilities |

`wignix-packages/hostdir/keys/module-signing.pem` (the key that signs the kernels' modules) and `wignix-mklive/keys/` (the repository signing key) are not in git.

On an Apple Silicon Mac (an x86_64 Void userland under Rosetta, in a Linux VM), see `BUILD-ON-MAC.md`: it is how the WigNix build machine is set up, from an empty Mac to the publish.

## Steps

```
sudo xbps-install -S file binutils findutils make gawk bash sed gcc gcc-ada \
    perl bsdtar gzip patch util-linux pkg-config base-devel python3 gperf \
    help2man zlib-devel libzstd-devel gmp-devel mpfr-devel libmpc-devel \
    acl-devel libcap-devel openssl-devel libarchive-devel bzip2-devel \
    liblzma-devel liblz4-devel ncurses-devel libseccomp-devel  # host tools, once
cd wignix-mklive
mkdir -p logs
./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1        # once
./build-all.sh > logs/build-all.log 2>&1                      # resumable
./build-multilib-missing.sh > logs/build-multilib.log 2>&1    # 32-bit set, then Steam
./build-iso.sh <machine>                                      # iso/wignix-<machine>-<date>.iso
./publish-repo.sh                                             # ssh://repo@wignix.net/x86_64
./build-deps.sh                                               # after a list or dependency change: pkglist-build.txt
./kernel-update.sh <machine>                                  # a kernel update, boot-tested
```

What each step does:
- `bootstrap-chroot.sh` builds the build chroot from source and takes nothing from a prebuilt repository:
  1. `xbps-src bootstrap` builds base-chroot with the host's own compiler (plain -O2) and installs it as the chroot.
  2. `rebuild-chroot.sh` rebuilds every package of it inside that chroot for x86-64-v2 (the toolchain first), then recreates the chroot from those. It is resumable through `logs/rebuild-chroot.done`.
- `build-all.sh` builds:
  1. every machine's kernel and out-of-tree modules;
  2. the boot tooling;
  3. the machine packages and their extras;
  4. `pkglist.txt`;
  5. the browsers, last.

  It empties the chroot after every package, so each module package only finds its own kernel's headers. Packages already built are skipped. Failures go to `logs/build-all.failed`.
- `build-deps.sh` writes `pkglist-build.txt`: every package a WigNix machine needs to rebuild everything this repository publishes (build and runtime dependencies, and theirs, natively evaluated, base-chroot included). `build-all.sh` builds it and `publish-repo.sh` publishes it, so the repository is self-sustaining. No binary comes from Void: the tree lists no remote repository, and a missing dependency is built from source.
- `build-multilib-missing.sh` builds the 32-bit set Steam needs:
  1. Every `-32bit` package in the lists that does not install yet is traced to its source package and added to `multilib.txt`.
  2. Those are built in a native i686 masterdir, made by `i686-bootstrap.sh` from an i686 base-chroot cross-built here (not Void's i686 repository), each also yielding its `<pkg>-32bit` package in `hostdir/binpkgs/x86_64/multilib`.
  3. Then it builds `after-multilib.txt` (Steam).

  `NO_NATIVE=1` skips step 3 while `build-all.sh` still runs.
- `publish-repo.sh` refuses a tree with uncommitted changes, so commit first.

## Desktop scale

- **The scale.** The desktop runs at a whole-number scale: 2 on the X1 Nano's ~196 dpi panel, 1 on the W520 and the Mac Pro's displays. Nothing changes at 1.
- **How it is picked.** `wignix-scale` (wmaker-desktop) chooses it: `/etc/wignix/scale` if that file is set, else from the primary output's real size (2 from 168 dpi, 3 from 264).
- **How it is published.** At login `~/.xinitrc` sources `/usr/lib/wignix/scale-session`. That publishes the scale as `Xft.dpi` (96 per step) and over XSETTINGS (xsettingsd), along with GTK's window scale and Qt5 scaling.
- **What follows it.**
  - Toolkits and browsers follow on their own.
  - These carry `wignix-hidpi` patches (or commits in their wignix-* repos) that read `Xft.dpi`: Window Maker, the menubar, the dockapps, urxvt, st, slim, xscreensaver, feh, tigervnc and the WigNix tools. slim computes the scale itself, before any session.
  - Pixel art (button glyphs, dockapps, slim's panel) is drawn with every pixel repeated, never smoothed.
