#!/bin/bash
# Creates the tiger build chroot (wignix-packages/masterdir-x86_64_tiger) on the
# X1 Nano. There is no x86_64_tiger repository to start from, so:
#  1. a chroot of base-chroot from the published sandy repository (Tiger Lake
#     runs Sandy Bridge code), relabelled x86_64_tiger;
#  2. base-chroot and its dependencies rebuilt for Tiger Lake in it;
#  3. the chroot recreated from those tiger packages only.
# Needs xbps access to ssh://repo@wignix.net (wignix-enroll).
#   ./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1
set -eu
W=$(cd "$(dirname "$0")" && pwd)
cd "$W/../wignix-packages"
M=masterdir-x86_64_tiger
S=${SANDY_REPO:-ssh://repo@wignix.net/sandy}
if [ ! -e "$M/.xbps_chroot_init" ]; then
	echo "=== seeding $M from $S"
	mkdir -p "$M"
	XBPS_ARCH=x86_64_sandy xbps-install -S -y -r "$M" -R "$S" base-chroot
	XBPS_ARCH=x86_64_sandy xbps-reconfigure -r "$M" -f base-files >/dev/null 2>&1 || :
	# Let xbps-src set the chroot up (chroot_prepare/chroot_init), then make
	# it build for x86_64_tiger.
	./xbps-src -A x86_64_tiger clean >/dev/null
	echo x86_64_tiger > "$M/.xbps_chroot_init"
fi
echo "=== base-chroot for Tiger Lake"
nice -n 10 ./xbps-src -A x86_64_tiger -j "$(nproc)" pkg base-chroot
echo "=== recreating the chroot from tiger packages"
./xbps-src -A x86_64_tiger zap
./xbps-src -A x86_64_tiger binary-bootstrap
cat "$M/.xbps_chroot_init"
