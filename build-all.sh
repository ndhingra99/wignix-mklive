#!/bin/bash
# Builds everything every WigNix x86_64 disc needs, in order, continuing past
# failures: each machine's kernel and its out-of-tree modules (machines/*.sh),
# the boot tooling mklive installs, the machine packages, pkglist.txt and each
# machine's extra packages, pkglist-build.txt (everything a WigNix machine
# needs to rebuild all of it: build-deps.sh), the browsers last. All of it goes to one
# repository (hostdir/binpkgs/x86_64). A rerun only builds what is missing.
# After every package the chroot is emptied: the kernels conflict, so each
# module package must find only its own kernel's headers.
# Failures go to logs/build-all.failed; the last line counts them.
#   ./build-all.sh > logs/build-all.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
label=x86_64
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
mkdir -p "$W/logs"
failed=$W/logs/build-all.failed
: > "$failed"
clean() { grep -vE '^\s*(#|$)' "$1"; }
kernels= machines= extras=
for m in "$W"/machines/*.sh; do
	kernels+=" $(. "$m"; echo $KERNEL $MODULES)"
	machines+=" $(. "$m"; echo $MACHINE_PKG)"
	extras+=" $(. "$m"; echo $PKGS)"
done
cd "$W/../wignix-packages" || exit 1
boot="wignix-installer dialog cryptsetup lvm2 mdadm dosfstools mtools syslinux grub grub-x86_64-efi
 grub-i386-efi memtest86+ binutils xz device-mapper dhclient dracut-network openresolv
 jq zstd"
browsers="librewolf helium"
rest=$(echo $machines $extras | tr ' ' '\n'; clean "$W/pkglist.txt"; clean "$W/pkglist-build.txt")
rest=$(grep -vxE 'librewolf|helium|.*-32bit' <<<"$rest" | awk '!seen[$0]++')
# Until the 32-bit set exists, leave out what needs it to build.
compgen -G "hostdir/binpkgs/$label/multilib/glibc-32bit-[0-9]*.xbps" >/dev/null ||
	rest=$(grep -vxFf <(clean "$W/after-multilib.txt") <<<"$rest")
for p in $kernels $boot $rest $browsers; do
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
