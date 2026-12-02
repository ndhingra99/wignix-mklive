#!/bin/bash
# Builds everything the tiger disc needs in the sandy package tree, in order,
# continuing past failures: linux-tiger, the boot tooling mklive installs,
# pkglist.txt, the browsers last. Whatever the sandy build already produced
# is skipped, so after a sandy build this adds only the kernel and the few
# packages the X1 Nano list has on top. Failures go to logs/build-all.failed; the last line counts them.
#   ./build-all.sh > logs/build-all.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
label=x86_64_sandy
mkdir -p "$W/logs"
failed=$W/logs/build-all.failed
: > "$failed"
clean() { grep -vE '^\s*(#|$)' "$1"; }
cd "$W/../../sandy/wignix-packages" || exit 1
first="linux-tiger sandy-sysctl
 wignix-installer dialog cryptsetup lvm2 mdadm dosfstools mtools syslinux grub grub-x86_64-efi
 grub-i386-efi memtest86+ binutils xz device-mapper dhclient dracut-network openresolv
 jq zstd"
browsers="librewolf helium"
rest=$(clean "$W/machines.txt"; clean "$W/pkglist.txt" | grep -vxE 'librewolf|helium|.*-32bit')
for p in $first $rest $browsers; do
	echo "=== build: $p $(date +%H:%M:%S)"
	if ! nice -n 10 ./xbps-src -A "$label" pkg "$p"; then
		echo "$p" >> "$failed"
		echo "=== build: FAILED $p"
		./xbps-src -A "$label" clean "$p" >/dev/null 2>&1
	fi
done
echo "=== build: done $(date +%H:%M:%S), $(wc -l < "$failed") failed"
