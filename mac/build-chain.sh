#!/bin/bash
# Every WigNix tree, built in the x86_64 userland on the Mac Studio VM (see
# wignix-mklive/BUILD-ON-MAC.md), one step at a time. Each step logs to its tree's
# logs/, and ~/wignix/chain.log records when each starts and ends. A step that
# fails stops the chain; rerunning it resumes (every step only builds what is
# missing). Publishing is not part of it: see BUILD-ON-MAC.md, step 14.
X=~/wignix/x86_64/wignix-mklive
I=~/wignix/i586/wignix-mklive
C=~/wignix/chain.log
mkdir -p "$X/logs" "$I/logs"
step() {	# step <dir> <log name> <command...>
	local d=$1 log=$2; shift 2
	echo "$(date -u '+%F %T') start $log" | tee -a "$C"
	(cd "$d" && "$@") > "$d/logs/$log.log" 2>&1
	local rc=$?
	echo "$(date -u '+%F %T') end $log rc=$rc" | tee -a "$C"
	[ $rc = 0 ] || { echo "stopped: $d/logs/$log.log"; exit 1; }
}
# 1. x86_64: every machine's kernel, the machine packages, pkglist.txt.
#    It goes on past single failures (logs/build-all.failed), so it is not
#    allowed to stop the chain; the failures are listed at the end.
step "$X" build-all ./build-all.sh
# 2. x86_64: the 32-bit set (Steam), in an i686 chroot run by qemu-i386.
step "$X" build-multilib ./build-multilib-missing.sh
# 3. i586: the ThinkPad 770 tree, cross-built.
step "$I" build-closure ./build-closure.sh
# 4. The install media.
for m in sandy ivy tiger; do step "$X" "iso-$m" ./build-iso.sh "$m"; done
step "$I" mkimg ./mkimg.sh
echo "all built. x86_64 failures: $(wc -l < "$X/logs/build-all.failed" 2>/dev/null)"
ls -l "$X"/iso/*.iso "$I"/out/*.img 2>/dev/null
