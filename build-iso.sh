#!/bin/bash
# Builds the installer DVD from the local repository, unprivileged inside a user namespace.
#   ./build-iso.sh            desktop disc  -> iso/wignix-sandy-<date>.iso
#   ./build-iso.sh headless   server disc   -> iso/wignix-sandy-headless-<date>.iso
# The disc trusts every key in keys/; without one it can only install from itself.
# Packages named in iso-drop.txt stay out of the live rootfs and go in the disc's repository;
# the machines.txt packages ride inside the rootfs as a local repository for the installer.
# live-include/ logs the live user in on tty1 and starts X; slim is enabled on the
# installed system by the installer, not on the disc.
set -euo pipefail
# "headless" builds the server variant: the same rootfs with live-include-headless/
# on top (no X on tty1, sshd on with password logins, port 22 open) and its own name.
VARIANT=${1:-}
F=sandy
W=$(cd "$(dirname "$0")" && pwd)
A=x86_64_$F
REPO=$W/../wignix-packages/hostdir/binpkgs/$F

if [ "$(id -u)" != 0 ]; then
	exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$0" "$@"
fi
[ -d "$REPO" ] || { echo "no repository at $REPO" >&2; exit 1; }
compgen -G "$W/keys/*.plist" >/dev/null ||
	echo "warning: no key in keys/, this disc can only install from itself" >&2

clean() { grep -vE '^\s*(#|$)' "$1"; }
PKGS=$(clean "$W/pkglist.txt" | grep -vxFf <(clean "$W/iso-drop.txt"; echo :) | tr '\n' ' ')

# Live kernel cmdline. The Mac Pro 6,1 needs its FirePros on amdgpu (radv for the
# installer's GPU test), VT-d off and the PCI reset register; the installed
# system gets the same from macpro2013-modifications.
LIVE_CMDLINE="radeon.si_support=0 amdgpu.si_support=1 amdgpu.gpu_recovery=1 intel_iommu=off reboot=pci"

export ISO_ARCH=$A
export ISO_LIMIT=4700000000
export ISO_REPOS="$REPO $REPO/nonfree"
export ISO_ROOTFS_PKGS="$(clean "$W/machines.txt" | tr '\n' ' ')"
export ISO_EXTRA_PKGS="$(clean "$W/iso-drop.txt" | tr '\n' ' ')"
export ISO_REPO_SCRIPT=./iso-repo.sh
export SQUASHFS_ARGS="-Xbcj x86 -Xdict-size 100%"

mkdir -p "$W/iso"
out=$W/iso/wignix-$F${VARIANT:+-$VARIANT}-$(date -u +%Y%m%d).iso
INCLUDES=(-I "$W/live-include")
SERVICES="dbus dhcpcd wpa_supplicant acpid chronyd zramen iptables ip6tables elogind cronie socklog-unix nanoklogd"
if [ "$VARIANT" = headless ]; then
	INCLUDES+=(-I "$W/live-include-headless")
	SERVICES="$SERVICES sshd"
fi

REPOS=(-r "$REPO" -r "$REPO/nonfree")
[ -d "$REPO/multilib" ] && REPOS+=(-r "$REPO/multilib" -r "$REPO/multilib/nonfree")

cd "$W"
./mklive.sh -a "$A" "${REPOS[@]}" -v "linux-$F" \
	-T "WigNix $F${VARIANT:+ $VARIANT}" -s xz -i zstd "${INCLUDES[@]}" -o "$out" -C "$LIVE_CMDLINE" \
	-p "wignix-installer dialog cryptsetup lvm2 mdadm grub-i386-efi grub-x86_64-efi $PKGS" \
	-S "$SERVICES"

size=$(stat -c %s "$out")
echo "$out: $size bytes, limit $ISO_LIMIT"
[ "$size" -le "$ISO_LIMIT" ]
