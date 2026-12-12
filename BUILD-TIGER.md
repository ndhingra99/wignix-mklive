# Building the tiger tree on the X1 Nano

This tree is the X1 Nano's own: every package is built natively on the X1 with `-march=tigerlake` (`wignix-packages/common/build-profiles/x86_64_tiger.sh`), and its repository is published from there.

| directory | branch | what |
|---|---|---|
| wignix-packages | tiger | xbps-src tree (arch `x86_64_tiger`, repo `hostdir/binpkgs/tiger`) |
| wignix-mklive | tiger | package list, build scripts, disc builder, publish |
| wignix-kernel | tiger | the kernel source that the `linux-tiger` patches mirror |
| others | tiger | installer, utilities, menubar, windowmaker, record, remote-desktop |

`wignix-packages/hostdir/keys/module-signing.pem` (the key that signs linux-tiger's modules) and `wignix-mklive/keys/` (the repository signing key) are not in git and travel with this copy.

## Steps (on the X1)

```
sudo xbps-install -S file binutils findutils make gawk bash sed gcc gcc-ada \
    perl bsdtar gzip patch util-linux pkg-config      # host tools, once
cd wignix-mklive
mkdir -p logs
./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1   # once
./build-all.sh        > logs/build-all.log 2>&1          # resumable
./build-iso.sh                                           # iso/wignix-tiger-<date>.iso
./publish-repo.sh                                        # ssh://repo@wignix.net/tiger
```

What each step does:
- `bootstrap-chroot.sh` builds the build chroot from source and takes nothing from a prebuilt repository:
  1. `xbps-src bootstrap` builds base-chroot with the host's own compiler (plain -O2) and installs it as the chroot.
  2. Every one of those packages is rebuilt inside that chroot with `-march=tigerlake`, the toolchain first.
  3. The chroot is recreated from the rebuilt packages.

  It is resumable: finished rebuilds are listed in `logs/bootstrap-chroot.done`.
- `build-all.sh` builds the kernel, the boot tooling, `pkglist.txt` and the browsers (last), and cleans the chroot after every package. Packages already built are skipped. Failures go to `logs/build-all.failed`.
- `publish-repo.sh` refuses a tree with uncommitted changes, so commit first.

The 32-bit set (steam and the `-32bit` packages) is not built for tiger yet.

## Desktop scale

The desktop runs at a whole-number scale, 2 on the X1 Nano's ~196 dpi panel.
`wignix-scale` (wmaker-desktop) picks it: `/etc/wignix/scale` if set, else
from the primary output's real size (2 from 168 dpi, 3 from 264). At login
`~/.xinitrc` sources `/usr/lib/wignix/scale-session`, which publishes it as
`Xft.dpi` (96 per step) and over XSETTINGS (xsettingsd), with GTK's window
scale and Qt5 scaling; nothing changes at 1. Toolkits and browsers follow on
their own; Window Maker, the menubar, the dockapps, urxvt, st, slim,
xscreensaver, feh, tigervnc and the WigNix tools carry `wignix-hidpi`
patches (or commits in their wignix-* repos) that read `Xft.dpi`. slim
computes the scale itself, before any session. Pixel art (button glyphs,
dockapps, slim's panel) is drawn with every pixel repeated, never smoothed.
