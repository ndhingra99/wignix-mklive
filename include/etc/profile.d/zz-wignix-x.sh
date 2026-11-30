# wig's login on the first console starts the desktop. When X ends or cannot
# start, the login shell stays, so the console is still usable.
if [ "$(tty)" = /dev/tty1 ] && [ "$(id -un)" = wig ] && [ -z "$DISPLAY" ]; then
	startx
fi
