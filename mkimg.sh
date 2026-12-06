#!/bin/bash
# Builds the WigNix i586 disk image for the ThinkPad 770: an installed system,
# written to the IDE drive with dd. Runs unprivileged inside a user namespace.
#
#   ./mkimg.sh [output.img]
#
# Layout: MBR, GRUB for BIOS, /boot ext2 (room for two kernels), / ext4.
# The image fits a 4 GB drive; wignix-growroot grows / to the whole drive on
# the first boot. Packages come from pkglist.txt and the local repository of
# the wignix-packages checkout next to this one.
set -euo pipefail

W=$(cd "$(dirname "$0")" && pwd)
. "$W/lib.sh"

ARCH=i586
REPO=${REPO:-$W/../wignix-packages/hostdir/binpkgs/i586}
OUT=${1:-$W/out/wignix-i586-$(date -u +%Y%m%d).img}

IMG_MIB=${IMG_MIB:-2400}        # the smallest supported drive is 4 GB
BOOT_MIB=128
HOST_NAME=wignix
TIMEZONE=America/Los_Angeles
KEYMAP=us
LOCALE=en_US.UTF-8
LIVE_USER=wig
PASSWORD=wignix
USER_GROUPS="wheel audio video input storage network cdrom optical floppy"
SERVICES="udevd agetty-tty1 agetty-tty2 agetty-tty3 agetty-tty4 agetty-tty5 agetty-tty6
 dhcpcd dbus usbmuxd chronyd zramen alsa socklog-unix nanoklogd"

if [ "$(id -u)" != 0 ]; then
	exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$0" "$@"
fi

[ -f "$REPO/$ARCH-repodata" ] || { echo "no repository at $REPO" >&2; exit 1; }

BUILD=$(mktemp -d "$W/mkimg-build.XXXXXX")
# The tree is built on a tmpfs: 32-bit programs without large-file support
# (dracut-install is one) fail to stat files whose inode number needs more
# than 32 bits, which big host filesystems hand out.
mount -t tmpfs -o size=8g,mode=755 tmpfs "$BUILD"
ROOTFS=$BUILD/rootfs
mkdir -p "$ROOTFS" "$(dirname "$OUT")"

# Inside a user namespace the mounts bound in from the host are locked
# together and a recursive unmount of their children is refused; a lazy
# detach of the top mount takes the whole tree.
umount_pseudofs() {
	local f
	for f in dev proc sys tmp; do
		mountpoint -q "$ROOTFS/$f" || continue
		umount -R -f "$ROOTFS/$f" 2>/dev/null || umount -l "$ROOTFS/$f"
	done
}
cleanup() {
	umount_pseudofs
	umount -l "$BUILD" 2>/dev/null
	rmdir "$BUILD"
}
trap cleanup EXIT

# The host's TMPDIR does not exist inside the image.
in_root() { env -u TMPDIR chroot "$ROOTFS" "$@"; }

info_msg "Installing the packages..."
# The kernel's install hook builds the initramfs; it has to be a generic one,
# not one fitted to the machine this runs on.
mkdir -p "$ROOTFS/etc/dracut.conf.d"
echo 'hostonly="no"' > "$ROOTFS/etc/dracut.conf.d/00-wignix.conf"
mount_pseudofs
PKGS=$(grep -vE '^\s*(#|$)' "$W/pkglist.txt" | tr '\n' ' ')
# shellcheck disable=SC2086
XBPS_ARCH=$ARCH xbps-install -y -r "$ROOTFS" -R "$REPO" -R "$REPO/nonfree" $PKGS
if grep -rqsE '^repository=.*voidlinux\.org' "$ROOTFS/usr/share/xbps.d" "$ROOTFS/etc/xbps.d"; then
	die "the image would point at Void's repositories"
fi

info_msg "Configuring the system..."
echo "$HOST_NAME" > "$ROOTFS/etc/hostname"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$ROOTFS/etc/localtime"
sed -i "s|^#\?KEYMAP=.*|KEYMAP=\"$KEYMAP\"|" "$ROOTFS/etc/rc.conf"
echo "LANG=$LOCALE" > "$ROOTFS/etc/locale.conf"
sed -i "s|^#\($LOCALE \)|\1|" "$ROOTFS/etc/default/libc-locales"
in_root xbps-reconfigure -f glibc-locales

groups=
for g in $USER_GROUPS; do
	in_root getent group "$g" >/dev/null && groups=${groups:+$groups,}$g
done
in_root useradd -m -s /bin/bash -G "$groups" "$LIVE_USER"
printf 'root:%s\n%s:%s\n' "$PASSWORD" "$LIVE_USER" "$PASSWORD" | in_root chpasswd -c SHA512
echo '%wheel ALL=(ALL:ALL) ALL' > "$ROOTFS/etc/sudoers.d/wheel"
chmod 440 "$ROOTFS/etc/sudoers.d/wheel"

cp -a "$W/include/." "$ROOTFS/"
# The image trusts every repository key in keys/ (publish-repo.sh writes it).
if compgen -G "$W/keys/*.plist" >/dev/null; then
	mkdir -p "$ROOTFS/var/db/xbps/keys"
	cp "$W"/keys/*.plist "$ROOTFS/var/db/xbps/keys/"
fi

for s in $SERVICES; do
	[ -d "$ROOTFS/etc/sv/$s" ] || die "no service $s in the image"
	ln -sfn "/etc/sv/$s" "$ROOTFS/etc/runit/runsvdir/default/$s"
done

BOOT_UUID=$(uuidgen)
ROOT_UUID=$(uuidgen)
cat > "$ROOTFS/etc/fstab" <<FSTAB
UUID=$ROOT_UUID / ext4 defaults,noatime 0 1
UUID=$BOOT_UUID /boot ext2 defaults,noatime 0 2
tmpfs /tmp tmpfs defaults,nosuid,nodev 0 0
FSTAB

# The initramfs comes from the kernel's post-install hooks; run them here,
# with the whole package set in place.
info_msg "Generating the initramfs..."
in_root xbps-reconfigure -f linux-i586

info_msg "Setting up GRUB..."
KVER=$(cd "$ROOTFS/boot" && ls vmlinuz-* | sort -V | tail -1)
KVER=${KVER#vmlinuz-}
[ -f "$ROOTFS/boot/initramfs-$KVER.img" ] || die "no initramfs for $KVER"
# tp770-modifications has put the machine's options in /etc/default/grub.
CMDLINE=$(. "$ROOTFS/etc/default/grub"; echo "$GRUB_CMDLINE_LINUX_DEFAULT")
GFXMODE=$(. "$ROOTFS/etc/default/grub"; echo "${GRUB_GFXMODE:-auto}")
mkdir -p "$ROOTFS/boot/grub/i386-pc" "$ROOTFS/boot/grub/fonts"
cp "$ROOTFS"/usr/lib/grub/i386-pc/*.mod "$ROOTFS"/usr/lib/grub/i386-pc/*.lst \
	"$ROOTFS/boot/grub/i386-pc/"
cp "$ROOTFS/usr/share/grub/unicode.pf2" "$ROOTFS/boot/grub/fonts/"
# The first grub.cfg. /boot is its own partition, so paths start at its root.
# update-grub replaces this file on the machine after a kernel update.
cat > "$ROOTFS/boot/grub/grub.cfg" <<GRUBCFG
insmod part_msdos
insmod ext2
search --no-floppy --fs-uuid --set=root $BOOT_UUID
insmod all_video
insmod font
if loadfont /grub/fonts/unicode.pf2; then
	set gfxmode=$GFXMODE
	insmod gfxterm
	terminal_output gfxterm
fi
set gfxpayload=keep
set default=0
set timeout=3

menuentry 'WigNix' {
	linux /vmlinuz-$KVER root=UUID=$ROOT_UUID ro $CMDLINE
	initrd /initramfs-$KVER.img
}
GRUBCFG
in_root grub-mkimage -O i386-pc -d /usr/lib/grub/i386-pc -p '(,msdos1)/grub' \
	-o /tmp/core.img biosdisk part_msdos ext2
cp "$ROOTFS/tmp/core.img" "$ROOTFS/usr/lib/grub/i386-pc/boot.img" "$BUILD/"
[ "$(stat -c %s "$BUILD/core.img")" -le $((2047 * 512)) ] || die "core.img does not fit before the first partition"

umount_pseudofs

info_msg "Building the filesystems..."
ROOT_MIB=$((IMG_MIB - 1 - BOOT_MIB))
mv "$ROOTFS/boot" "$BUILD/boot"
mkdir "$ROOTFS/boot"
echo "/boot: $(du -sm "$BUILD/boot" | cut -f1) MiB of $BOOT_MIB, /: $(du -sm "$ROOTFS" | cut -f1) MiB of $ROOT_MIB"
mkfs.ext2 -q -L boot -U "$BOOT_UUID" -d "$BUILD/boot" "$BUILD/boot.part" "${BOOT_MIB}M" ||
	die "/boot does not fit in $BOOT_MIB MiB"
mkfs.ext4 -q -L wignix -U "$ROOT_UUID" -m 1 -d "$ROOTFS" "$BUILD/root.part" "${ROOT_MIB}M" ||
	{
		echo "largest directories (MiB):"
		(cd "$ROOTFS" && du -xsm usr/lib/* usr/share/* usr/bin usr/include \
			usr/libexec var etc 2>/dev/null | sort -rn | awk 'NR <= 40')
		die "the system does not fit in $ROOT_MIB MiB"
	}

info_msg "Assembling the image..."
img=$BUILD/disk.img
truncate -s "${IMG_MIB}M" "$img"
sfdisk -q "$img" <<PARTS
label: dos
start=2048, size=$((BOOT_MIB * 2048)), type=83, bootable
start=$(((1 + BOOT_MIB) * 2048)), type=83
PARTS
dd if="$BUILD/boot.part" of="$img" bs=1M seek=1 conv=notrunc status=none
dd if="$BUILD/root.part" of="$img" bs=1M seek=$((1 + BOOT_MIB)) conv=notrunc status=none
# GRUB by hand, since grub-bios-setup wants a real disk: the boot sector's
# code area (the first 440 bytes; the partition table follows it) and core.img
# in the gap before the first partition, where boot.img expects it (sector 1).
dd if="$BUILD/boot.img" of="$img" bs=440 count=1 conv=notrunc status=none
dd if="$BUILD/core.img" of="$img" bs=512 seek=1 conv=notrunc status=none

mv "$img" "$OUT"
(cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")" > "$(basename "$OUT").sha256")
info_msg "$OUT: $(stat -c %s "$OUT") bytes, kernel $KVER"
