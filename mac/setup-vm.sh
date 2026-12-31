#!/bin/sh
# Makes an installed Void aarch64 VM (install-vm.sh) a WigNix build VM, as
# root: swap, Rosetta and qemu-user, the x86_64 userland /x86 with its host
# tools, the x86 and wignix commands, and the trees for the VM's role. Every
# step checks first, so a rerun only does what is missing. BUILD-ON-MAC.md,
# steps 3 to 6, describes each step.
#   setup-vm.sh <role> [publish]
#            role: all | x86_64 | i586; publish: yes | no (default no)
#            (writes /etc/wignix-vm.conf; later runs may omit them)
#   setup-vm.sh --check      report what is missing, change nothing
# X86_REPO: where /x86 comes from (default Void's x86_64 repository; a WigNix
# x86_64 repository once one is published, so nothing comes from Void).
set -eu
M=$(cd "$(dirname "$0")" && pwd)	# this mac/ directory
C=/etc/wignix-vm.conf
X86_REPO=${X86_REPO:-https://repo-default.voidlinux.org/current}
CHECK=
missing=0
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
if [ "${1:-}" = --check ]; then CHECK=1; shift
elif [ $# -gt 0 ]; then
	case $1 in all|x86_64|i586) ;; *) echo "role: all, x86_64 or i586" >&2; exit 1 ;; esac
	cat > $C <<E
# Written by setup-vm.sh; see wignix-mklive/mac/wignix-vm.conf.
NAME=$(cat /etc/hostname)
ROLE=$1
PUBLISH=${2:-no}
E
fi
[ -f $C ] || { echo "no $C: give the role (setup-vm.sh <role>)" >&2; exit 1; }
. $C

# step <description> <test> <command...>: run the command unless the test
# (evaluated here, so it may call this script's functions) passes.
step() {
	d=$1 t=$2; shift 2
	if (eval "$t") >/dev/null 2>&1; then echo "ok    $d"; return; fi
	if [ -n "$CHECK" ]; then echo "MISS  $d"; missing=$((missing + 1)); return; fi
	echo "do    $d"; "$@"
	(eval "$t") >/dev/null 2>&1 || { echo "FAIL  $d" >&2; exit 1; }
}

swap() {
	fallocate -l 8G /swapfile && chmod 600 /swapfile && mkswap -q /swapfile
	grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
	swapon /swapfile
}
step "8G swap file" "swapon --show=NAME | grep -qx /swapfile" swap

step "host packages" "xbps-query qemu-user-static && xbps-query bubblewrap && xbps-query tmux && xbps-query rsync && xbps-query xtools-minimal" \
	xbps-install -Sy qemu-user-static xtools-minimal bubblewrap tmux rsync git

rosetta() {
	mkdir -p /mnt/rosetta
	grep -q '^rosetta ' /etc/fstab || echo 'rosetta /mnt/rosetta virtiofs ro,nofail 0 0' >> /etc/fstab
	install -m755 "$M/rc.local" /etc/rc.local
	sh /etc/rc.local
}
step "Rosetta and qemu-i386 registered (rc.local)" \
	"cmp -s '$M/rc.local' /etc/rc.local && grep -q enabled /proc/sys/fs/binfmt_misc/rosetta && grep -q enabled /proc/sys/fs/binfmt_misc/qemu-i386" rosetta

# Host tools the from-source bootstrap and the image scripts need, with the
# libraries glibc, binutils and gcc compile against.
TOOLS="base-voidstrap bash file binutils findutils make gawk sed gcc gcc-ada perl
 bsdtar gzip patch util-linux pkg-config git rsync curl openssh xz zstd
 squashfs-tools xorriso mtools dosfstools openssl xtools-minimal base-devel
 python3 gperf help2man zlib-devel libzstd-devel gmp-devel mpfr-devel
 libmpc-devel acl-devel libcap-devel openssl-devel libarchive-devel bzip2-devel
 liblzma-devel liblz4-devel ncurses-devel libseccomp-devel"
userland() {
	mkdir -p /x86/var/db/xbps/keys
	cp -a /var/db/xbps/keys/. /x86/var/db/xbps/keys/
	# Installed from here (aarch64 xbps), not by xbps under Rosetta; the
	# package scripts need /proc, so they are finished in xchroot.
	XBPS_ARCH=x86_64 xbps-install -Sy -r /x86 -R "$X86_REPO" $TOOLS || :
	cp /etc/resolv.conf /x86/etc/
	xchroot /x86 xbps-reconfigure -a
	xchroot /x86 sh -c 'id dev >/dev/null 2>&1 || useradd -m -u 1000 dev'
}
step "x86_64 userland /x86 with the host tools" \
	"[ -x /x86/usr/bin/bash ] && XBPS_ARCH=x86_64 xbps-query -r /x86 gcc-ada && XBPS_ARCH=x86_64 xbps-query -r /x86 libseccomp-devel && grep -q ^dev: /x86/etc/passwd" userland

cmds() {
	install -m755 "$M/x86" /usr/local/bin/x86
	install -m755 "$M/wignix" /usr/local/bin/wignix
	# where x86 shows the VM's role inside the userland (bwrap binds onto it)
	touch /x86/etc/wignix-vm.conf
}
step "x86 and wignix commands" "cmp -s '$M/x86' /usr/local/bin/x86 && cmp -s '$M/wignix' /usr/local/bin/wignix && [ -e /x86/etc/wignix-vm.conf ]" cmds
step "x86 runs x86_64 code" '[ "$(x86 uname -m)" = x86_64 ]' false
step "the role is seen inside the userland" "su dev -c 'x86 cat /etc/wignix-vm.conf' | grep -qx ROLE=$ROLE" false

# The trees, cloned read-only over https (push goes over ssh, with a key
# GitHub accepts in ~dev/.ssh).
G=https://github.com/ndhingra99
trees() {
	set --
	case $ROLE in all|x86_64) set -- "$@" \
		"x86_64 packages mklive installer menubar windowmaker record utilities" ;; esac
	case $ROLE in all|i586) set -- "$@" \
		"i586 packages mklive dmenu dwm st slstatus sylpheed remote-desktop utilities kernel" ;; esac
	for l in "$@"; do
		set -- $l; b=$1; shift
		for r in "$@"; do echo "$b $r"; done
	done
	# Every VM has this mac/ directory (x86_64 wignix-mklive); a publishing
	# VM with the x86_64 tree has the website.
	case $ROLE in i586) echo "x86_64 mklive" ;; esac
	case $PUBLISH/$ROLE in yes/all|yes/x86_64) echo "x86_64 website" ;; esac
	:
}
clone() {
	trees | while read b r; do
		d=$(tree_dir $b $r)
		[ -d "$d/.git" ] && continue
		depth=; [ $r = kernel ] && depth="--depth 1"
		su dev -c "mkdir -p '${d%/*}' && x86 git clone -q $depth -b $b $G/wignix-$r.git '$d' &&
			x86 git -C '$d' remote set-url --push origin git@github.com:ndhingra99/wignix-$r.git"
		echo "  cloned $d"
	done
}
tree_dir() { [ $2 = website ] && echo /home/dev/wignix/wignix-website || echo /home/dev/wignix/$1/wignix-$2; }
trees_present() { trees | while read b r; do [ -d "$(tree_dir $b $r)/.git" ] || exit 1; done; }
step "the trees for role $ROLE" trees_present clone

if [ -n "$CHECK" ]; then
	k=/home/dev/wignix
	case $ROLE in all|x86_64)
		[ -f $k/x86_64/wignix-packages/hostdir/keys/module-signing.pem ] ||
			echo "note  no kernel module-signing key (step 9): the kernels will not build" ;; esac
	if [ "$PUBLISH" = yes ]; then
		case $ROLE in all|x86_64) [ -f $k/x86_64/wignix-mklive/keys/wignix-privkey.pem ] ||
			echo "note  no x86_64 repository key (step 9): publishing would make a new one" ;; esac
		case $ROLE in all|i586) [ -f $k/i586/wignix-mklive/keys/wignix-i586-privkey.pem ] ||
			echo "note  no i586 repository key (step 9): publishing would make a new one" ;; esac
	fi
	echo "$missing missing"
	exit $((missing > 0))
fi
echo "done: $NAME, role $ROLE. Next: the keys (step 9), then as dev: wignix start"
