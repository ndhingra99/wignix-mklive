#!/bin/bash
# Builds everything the disc needs, in order, continuing past failures:
# the kernel and its out-of-tree modules, the boot tooling mklive installs,
# machines.txt, pkglist.txt, the browsers last. A rerun only builds what is
# missing. Failures go to logs/build-all.failed; the last line counts them.
#   ./build-all.sh > logs/build-all.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
label=x86_64_sandy
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
mkdir -p "$W/logs"
failed=$W/logs/build-all.failed
: > "$failed"
clean() { grep -vE '^\s*(#|$)' "$1"; }
cd "$W/../wignix-packages" || exit 1
first="linux-sandy tp_smapi-modules smi2021-modules sandy-sysctl
 wignix-installer dialog cryptsetup lvm2 mdadm dosfstools mtools syslinux grub grub-x86_64-efi
 grub-i386-efi memtest86+ binutils xz device-mapper dhclient dracut-network openresolv
 jq zstd"
browsers="librewolf helium"
rest=$(clean "$W/machines.txt"; clean "$W/pkglist.txt" | grep -vxE 'librewolf|helium|.*-32bit')
# Until the 32-bit set exists, leave out what needs it to build.
compgen -G "hostdir/binpkgs/sandy/multilib/glibc-32bit-[0-9]*.xbps" >/dev/null ||
	rest=$(grep -vxFf <(clean "$W/after-multilib.txt") <<<"$rest")
for p in $first $rest $browsers; do
	echo "=== build: $p $(date +%H:%M:%S)"
	if ! nice -n 10 ./xbps-src -A "$label" -j "$jobs" pkg "$p"; then
		echo "$p" >> "$failed"
		echo "=== build: FAILED $p"
	fi
	# Leave nothing behind in the chroot.
	./xbps-src -A "$label" remove-autodeps >/dev/null 2>&1
	./xbps-src -A "$label" clean >/dev/null 2>&1
done
echo "=== build: done $(date +%H:%M:%S), $(wc -l < "$failed") failed"
