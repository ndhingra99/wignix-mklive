#!/bin/bash
# Creates the x86_64 build chroot (wignix-packages/masterdir-x86_64) from
# source, on any x86_64 machine. Nothing is taken from a prebuilt repository:
#  1. xbps-src bootstrap: base-chroot built on the host with the host's own
#     compiler and plain -O2, then installed as the chroot;
#  2. rebuild-chroot.sh: every one of those packages rebuilt inside that chroot
#     with -march=x86-64-v2 (toolchain first), then the chroot recreated
#     from the rebuilt packages.
# Needs on the host (xbps-install them first): file binutils findutils make
# gawk bash sed gcc gcc-ada perl bsdtar gzip patch util-linux pkg-config, and
# the toolchain's own build tools: base-devel (bison, flex, gettext, texinfo,
# autotools) python3 gperf help2man, and the libraries they compile against:
# zlib-devel libzstd-devel gmp-devel mpfr-devel libmpc-devel acl-devel
# libcap-devel openssl-devel libarchive-devel bzip2-devel liblzma-devel
# liblz4-devel ncurses-devel libseccomp-devel.
#   ./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1
set -eu
W=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/logs"
cd "$W/../wignix-packages"
if [ ! -s masterdir-x86_64/.xbps_chroot_init ]; then
	echo "=== 1. bootstrap from source $(date +%H:%M:%S)"
	nice -n 10 ./xbps-src -A x86_64 bootstrap
fi
echo "=== 2. rebuild for Sandy Bridge $(date +%H:%M:%S)"
"$W/rebuild-chroot.sh"
