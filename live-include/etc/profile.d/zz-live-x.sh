# Live disc only: the live user's login on the first console starts X with the
# live session file, which opens the installer. wignix-installer removes this
# file from the installed system, which uses slim.
if [ "$(tty)" = /dev/tty1 ] && [ "$(id -un)" = wig ] && [ -f /etc/default/live.conf ]; then
	exec startx /etc/X11/xinit/xinitrc.live
fi
