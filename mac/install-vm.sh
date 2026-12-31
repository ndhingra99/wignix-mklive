#!/bin/sh
# Installs Void Linux aarch64 on a new WigNix build VM, from Void's aarch64 live
# ISO, as root. Wipes the disk. See BUILD-ON-MAC.md, step 2.
#   install-vm.sh <hostname> [disk]          disk: /dev/vda
# Optional: TZ (default UTC), WIGNIX_PASSWORD (root and dev; default wignix),
# AUTHORIZED_KEY (an SSH public key for dev and root).
set -eu
H=${1:?usage: install-vm.sh <hostname> [disk]}
D=${2:-/dev/vda}
R=https://repo-default.voidlinux.org/current/aarch64
PW=${WIGNIX_PASSWORD:-wignix}
[ "$(uname -m)" = aarch64 ] || { echo "not aarch64" >&2; exit 1; }
[ -b "$D" ] || { echo "no disk $D" >&2; exit 1; }
! grep -q " /mnt " /proc/mounts || { echo "/mnt is in use" >&2; exit 1; }
part() { case $D in *[0-9]) echo "${D}p$1" ;; *) echo "$D$1" ;; esac; }

sfdisk -q --wipe always "$D" <<P
label: gpt
size=512MiB, type=uefi, name=efi
type=linux, name=root
P
mkfs.vfat -F32 -n EFI "$(part 1)" >/dev/null
mkfs.ext4 -qF -L void "$(part 2)"
mount "$(part 2)" /mnt
mkdir -p /mnt/boot/efi /mnt/var/db/xbps/keys
mount "$(part 1)" /mnt/boot/efi
cp -a /var/db/xbps/keys/. /mnt/var/db/xbps/keys/
XBPS_ARCH=aarch64 xbps-install -Sy -r /mnt -R "$R" \
	base-system linux grub-arm64-efi openssh dhcpcd sudo git

uuid() { blkid -s UUID -o value "$1"; }
cat > /mnt/etc/fstab <<F
UUID=$(uuid "$(part 2)") / ext4 defaults 0 1
UUID=$(uuid "$(part 1)") /boot/efi vfat defaults 0 2
tmpfs /tmp tmpfs defaults,nosuid,nodev 0 0
F
echo "$H" > /mnt/etc/hostname
sed -i 's/^#\(en_US.UTF-8 UTF-8\)/\1/' /mnt/etc/default/libc-locales

xchroot /mnt /bin/sh -eu <<C
xbps-reconfigure -f glibc-locales
ln -sf /usr/share/zoneinfo/${TZ:-UTC} /etc/localtime
useradd -m -u 1000 -G wheel dev
printf 'root:%s\ndev:%s\n' '$PW' '$PW' | chpasswd
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel
ln -sf /etc/sv/sshd /etc/sv/dhcpcd /etc/runit/runsvdir/default/
grub-install --target=arm64-efi --efi-directory=/boot/efi --bootloader-id=void
# The Apple Virtualization firmware may forget boot entries: the fallback path.
grub-install --target=arm64-efi --efi-directory=/boot/efi --bootloader-id=void --removable
xbps-reconfigure -fa
C

if [ -n "${AUTHORIZED_KEY:-}" ]; then
	for h in /mnt/root /mnt/home/dev; do
		mkdir -p -m700 "$h/.ssh"
		echo "$AUTHORIZED_KEY" >> "$h/.ssh/authorized_keys"
		chmod 600 "$h/.ssh/authorized_keys"
	done
	chown -R 1000:1000 /mnt/home/dev/.ssh
fi
umount -R /mnt
echo "installed $H on $D: remove the ISO from the VM in UTM, then reboot."
