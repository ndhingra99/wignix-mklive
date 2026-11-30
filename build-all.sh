#!/bin/bash
# Builds everything the disc needs, in order, continuing past failures:
# the kernel and its out-of-tree modules, the boot tooling mklive installs,
# machines.txt, pkglist.txt, the browsers last. A rerun only builds what is
# missing. Failures go to logs/build-all.failed; the last line counts them.
#   ./build-all.sh > logs/build-all.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
label=x86_64_sandy
mkdir -p "$W/logs"
failed=$W/logs/build-all.failed
: > "$failed"
clean() { grep -vE '^\s*(#|$)' "$1"; }
cd "$W/../wignix-packages" || exit 1
first="linux-sandy broadcom-wl tp_smapi-modules smi2021-modules apfs-modules sandy-sysctl
 wignix-installer dialog cryptsetup lvm2 mdadm dosfstools mtools syslinux grub grub-x86_64-efi
 grub-i386-efi memtest86+ binutils xz device-mapper dhclient dracut-network openresolv
 squashfs-tools xorriso jq zstd"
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
