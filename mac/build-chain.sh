#!/bin/bash
# The build for this VM's role (/etc/wignix-vm.conf; no file: every tree), in
# the x86_64 userland, one step at a time. `wignix start` runs a copy of it in
# tmux. Each step logs to its tree's logs/, and ~/wignix/chain.log records
# when each starts and ends. A failing step stops the chain; rerunning
# resumes, since every step only builds what is missing. Publishing is not
# part of it: BUILD-ON-MAC.md, step 14.
ROLE=all
[ -f /etc/wignix-vm.conf ] && . /etc/wignix-vm.conf
X=~/wignix/x86_64/wignix-mklive
I=~/wignix/i586/wignix-mklive
C=~/wignix/chain.log
has() { case $ROLE in all|"$1") return 0 ;; esac; return 1; }
step() {	# step <dir> <log name> <command...>
	local d=$1 log=$2; shift 2
	mkdir -p "$d/logs"
	echo "$(date -u '+%F %T') start $log" | tee -a "$C"
	(cd "$d" && "$@") > "$d/logs/$log.log" 2>&1
	local rc=$?
	echo "$(date -u '+%F %T') end $log rc=$rc" | tee -a "$C"
	[ $rc = 0 ] || { echo "stopped: $d/logs/$log.log"; exit 1; }
}
# 1. i586: its build root (from WigNix x86_64 packages), cross toolchain, glibc.
has i586 && step "$I" i586-first "$X/mac/i586-first.sh"
# 2. x86_64: every machine's kernel, the machine packages, pkglist.txt and
#    pkglist-build.txt. It goes on past single failures (logs/build-all.failed).
has x86_64 && step "$X" build-all ./build-all.sh
# 3. x86_64: the 32-bit set (Steam), in an i686 root run by qemu-i386.
has x86_64 && step "$X" build-multilib ./build-multilib-missing.sh
# 4. i586: the ThinkPad 770 tree, pkglist.txt and pkglist-build.txt.
has i586 && step "$I" build-closure ./build-closure.sh
# 5. The install media.
if has x86_64; then for m in sandy ivy tiger; do step "$X" "iso-$m" ./build-iso.sh "$m"; done; fi
has i586 && step "$I" mkimg ./mkimg.sh
echo "$ROLE built. x86_64 failures: $(cat "$X/logs/build-all.failed" 2>/dev/null | tr '\n' ' ')"
ls -l "$X"/iso/*.iso "$I"/out/*.img 2>/dev/null
