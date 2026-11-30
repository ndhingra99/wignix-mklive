#!/bin/bash
# Boots a copy of the image in QEMU as a Pentium (no CMOV) on a larger disk and
# checks what can be checked without the ThinkPad: it boots, the first boot
# grows / to the disk, the second boot leaves it alone, the services run and
# wig is logged in. X is not tested: QEMU has no Trident Cyber9397.
#
#   ./test-img.sh image.img [disk size, default 4G]
#
# The copy gets two test-only changes: a serial console on the kernel command
# line, and an /etc/rc.local that writes a report to the serial port.
set -euo pipefail

IMG=$1
SIZE=${2:-4G}
BOOT_OFF=$((1 * 1048576))
ROOT_OFF=$((129 * 1048576))
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
D=$T/disk.img
cp --sparse=always "$IMG" "$D"
truncate -s "$SIZE" "$D"

dbg() { debugfs -w -R "$2" "$D?offset=$1" >/dev/null 2>&1; }
# kernel messages and the report on the serial port
debugfs -R "cat /grub/grub.cfg" "$D?offset=$BOOT_OFF" 2>/dev/null |
	sed 's|^\(\tlinux .*\)$|\1 console=tty0 console=ttyS0,115200|' > "$T/grub.cfg"
dbg $BOOT_OFF "rm /grub/grub.cfg"
dbg $BOOT_OFF "write $T/grub.cfg /grub/grub.cfg"
cat > "$T/rc.local" <<'RC'
(
sleep 60
{
echo "TEST-ROOT-KB $(df -k --output=size / | tail -1 | tr -d ' ')"
echo "TEST-BOOT-KB $(df -k --output=size,used /boot | tail -1)"
echo "TEST-BOOT-KERNEL-KB $(du -kc /boot/vmlinuz-* /boot/initramfs-* /boot/config-* /boot/System.map-* 2>/dev/null | tail -1 | cut -f1)"
echo "TEST-MARKER $(ls /var/lib/wignix/growroot.done 2>/dev/null)"
for s in dhcpcd dbus usbmuxd chronyd zramen alsa; do echo "TEST-SV $(sv status $s 2>&1 | cut -c1-40)"; done
echo "TEST-TTY1 $(ps -o user=,comm= -t tty1 | tr '\n' ';')"
echo "TEST-FAULTS $(dmesg | grep -ciE 'invalid opcode|illegal instruction')"
echo "TEST-KERNEL $(uname -rm)"
echo "TEST-END"
} > /dev/ttyS0
) &
RC
dbg $ROOT_OFF "rm /etc/rc.local"
dbg $ROOT_OFF "write $T/rc.local /etc/rc.local"
dbg $ROOT_OFF "sif /etc/rc.local mode 0100755"

boot() {
	: > "$T/serial.$1"
	qemu-system-i386 -cpu pentium -m 128 -accel kvm -accel tcg \
		-drive file="$D",format=raw,if=ide -display none \
		-serial file:"$T/serial.$1" >/dev/null 2>&1 &
	local pid=$! i
	for i in $(seq 1 180); do
		grep -q TEST-END "$T/serial.$1" && break
		sleep 5
	done
	kill $pid 2>/dev/null; wait $pid 2>/dev/null || :
	grep -a '^TEST-' "$T/serial.$1" || { echo "boot $1: no report"; tail -20 "$T/serial.$1"; return 1; }
}

echo "== first boot"
boot 1
echo "== second boot"
boot 2

fail=0
check() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fail=1; fi; }
kb1=$(awk '/^TEST-ROOT-KB/{print $2}' "$T/serial.1")
kb2=$(awk '/^TEST-ROOT-KB/{print $2}' "$T/serial.2")
want=$(( ($(stat -c %s "$D") - ROOT_OFF) / 1024 * 9 / 10 ))
check "first boot grew / to the disk ($kb1 KB)" '[ "$kb1" -ge "$want" ]'
check "first boot announced the growth" 'grep -aq "Growing / to fill" "$T/serial.1"'
check "second boot did not grow again" '! grep -aq "Growing / to fill" "$T/serial.2" && [ "$kb1" = "$kb2" ]'
check "marker written" 'grep -aq "^TEST-MARKER /var/lib/wignix/growroot.done" "$T/serial.2"'
check "services run" '[ "$(grep -ac "^TEST-SV run:" "$T/serial.2")" = 6 ]'
check "wig is logged in on tty1" 'grep -a "^TEST-TTY1" "$T/serial.2" | grep -q "wig "'
check "no illegal instructions" 'grep -aq "^TEST-FAULTS 0" "$T/serial.1" && grep -aq "^TEST-FAULTS 0" "$T/serial.2"'
read -r _ bsize bused < <(grep -a '^TEST-BOOT-KB' "$T/serial.2" | tr -d '\r')
kkb=$(awk '/^TEST-BOOT-KERNEL-KB/{sub(/\r/, ""); print $2}' "$T/serial.2")
check "/boot has room for a second kernel (${kkb} KB each, $((bsize - bused)) KB free)" '[ $((bsize - bused)) -ge "$kkb" ]'
exit $fail
