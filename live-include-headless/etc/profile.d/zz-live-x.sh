# Headless live disc only: the live user's login on the first console stays a
# shell and shows where the machine is reachable. The installer is started by
# hand, here or over ssh. wignix-installer removes this file from the installed
# system.
if [ "$(tty)" = /dev/tty1 ] && [ "$(id -un)" = wig ] && [ -f /etc/default/live.conf ]; then
	echo
	echo "WigNix headless live. Addresses:"
	ip -brief -4 address show up scope global 2>/dev/null | awk '{ print "  " $1 "  " $3 }'
	echo "ssh in as wig or root, password wignix."
	echo "To install: sudo wignix-installer"
	echo
fi
