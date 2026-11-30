#!/bin/bash
# Rebuilds the toolchain and every package already in the repository inside
# the build chroot, then recreates the chroot from the result. Run it after
# the first from-source bootstrap (so nothing built by the host's compiler
# ships) and after an upstream gcc/glibc/binutils/kernel-libc-headers bump.
# Resumable: finished packages are recorded in logs/rebuild-chroot.done;
# delete that file to start over.
#   ./rebuild-chroot.sh > logs/rebuild-chroot.log 2>&1
set -eu
W=$(cd "$(dirname "$0")" && pwd)
label=x86_64_sandy
mkdir -p "$W/logs"
stamp=$W/logs/rebuild-chroot.done
touch "$stamp"
cd "$W/../wignix-packages"
repo=$PWD/hostdir/binpkgs/sandy

# Source packages of everything in the repository.
sources() {
	local f name
	for f in "$repo"/*.xbps "$repo"/bootstrap/*.xbps; do
		[ -e "$f" ] || continue
		name=$(basename "$f" ".$label.xbps")
		name=${name%-*}
		[ -e "srcpkgs/$name/template" ] && basename "$(realpath "srcpkgs/$name")"
	done | sort -u
}

first="kernel-libc-headers glibc binutils gmp mpfr libmpc gcc"
rest=$(sources | grep -vxE "$(echo "$first" | tr ' ' '|')" || true)
for p in $first $rest; do
	grep -qx "$p" "$stamp" && continue
	echo "=== rebuild: $p $(date +%H:%M:%S)"
	nice -n 10 ./xbps-src -A "$label" -f pkg "$p"
	echo "$p" >> "$stamp"
done
echo "=== rebuild: replacing chroot $(date +%H:%M:%S)"
./xbps-src -A "$label" zap
./xbps-src -A "$label" binary-bootstrap
echo "=== rebuild: done $(date +%H:%M:%S)"
