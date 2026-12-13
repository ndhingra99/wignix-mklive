#!/bin/bash
# Builds everything the tiger disc needs, natively on the X1 Nano (Tiger Lake),
# in order, continuing past failures: linux-tiger, the boot tooling mklive
# installs, pkglist.txt, Helium last. Every package gets -march=tigerlake
# (wignix-packages/common/build-profiles/x86_64_tiger.sh). After each package
# the build chroot is cleaned. Failures go to logs/build-all.failed.
# Needs the chroot first: ./bootstrap-chroot.sh
#   ./build-all.sh > logs/build-all.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
A=x86_64_tiger
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
mkdir -p "$W/logs"
failed=$W/logs/build-all.failed
: > "$failed"
clean() { grep -vE '^\s*(#|$)' "$1"; }
cd "$W/../wignix-packages" || exit 1
first="linux-tiger tiger-sysctl
 wignix-installer dialog cryptsetup lvm2 mdadm dosfstools mtools syslinux grub grub-x86_64-efi
 grub-i386-efi memtest86+ binutils xz device-mapper dhclient dracut-network openresolv
 jq zstd"
browsers="helium"
# The 32-bit set (the -32bit packages) and Steam come after this run, from
# build-multilib-missing.sh.
rest=$(clean "$W/pkglist.txt" | grep -vxE 'helium|steam|.*-32bit')
for p in $first $rest $browsers; do
	echo "=== build: $p $(date +%H:%M:%S)"
	if ! nice -n 10 ./xbps-src -A "$A" -j "$jobs" pkg "$p"; then
		echo "$p" >> "$failed"
		echo "=== build: FAILED $p"
	fi
	./xbps-src -A "$A" remove-autodeps >/dev/null 2>&1
	./xbps-src -A "$A" clean >/dev/null 2>&1
done
echo "=== build: done $(date +%H:%M:%S), $(wc -l < "$failed") failed"
