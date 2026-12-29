#!/bin/bash
# Makes the i686 build root (wignix-packages/masterdir-i686), where the 32-bit
# set for Steam is built, from WigNix's own packages: base-chroot is
# cross-built for i686 from x86_64 (with the cross-i686 toolchain, itself
# built here), then the root is installed from those packages. No binary
# comes from Void. The packages land in hostdir/binpkgs/x86_64, labelled i686.
#   ./i686-bootstrap.sh
set -eu
W=$(cd "$(dirname "$0")" && pwd)
cd "$W/../wignix-packages"
[ -s masterdir-i686/.xbps_chroot_init ] && exit 0
n=$(nproc)
./xbps-src -A x86_64 -a i686 -j "$((n > 1 ? n - 1 : 1))" pkg base-chroot
./xbps-src -A i686 binary-bootstrap
cat masterdir-i686/.xbps_chroot_init
