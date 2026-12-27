#!/bin/bash
# Creates the sandy build chroot (wignix-packages/masterdir-x86_64_sandy) from
# source, on the ThinkPad W520. Nothing is taken from a prebuilt repository:
#  1. xbps-src bootstrap: base-chroot built on the host with the host's own
#     compiler and plain -O2, then installed as the chroot;
#  2. rebuild-chroot.sh: every one of those packages rebuilt inside that chroot
#     with -march=sandybridge (toolchain first), then the chroot recreated
#     from the rebuilt packages.
# Needs on the host (xbps-install them first): file binutils findutils make
# gawk bash sed gcc gcc-ada perl bsdtar gzip patch util-linux pkg-config.
#   ./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1
set -eu
W=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/logs"
cd "$W/../wignix-packages"
if [ ! -s masterdir-x86_64_sandy/.xbps_chroot_init ]; then
	echo "=== 1. bootstrap from source $(date +%H:%M:%S)"
	nice -n 10 ./xbps-src -A x86_64_sandy bootstrap
fi
echo "=== 2. rebuild for Sandy Bridge $(date +%H:%M:%S)"
"$W/rebuild-chroot.sh"
