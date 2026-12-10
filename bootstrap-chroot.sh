#!/bin/bash
# Creates the tiger build chroot (wignix-packages/masterdir-x86_64_tiger) from
# source, on the X1 Nano. Nothing is taken from a prebuilt repository:
#  1. xbps-src bootstrap: base-chroot built on the host with the host's own
#     compiler and plain -O2, then installed as the chroot;
#  2. every one of those packages rebuilt inside that chroot with
#     -march=tigerlake (toolchain first), so the final compiler is one built
#     by the bootstrapped compiler;
#  3. the chroot recreated from the rebuilt packages.
# Needs on the host (xbps-install them first): file binutils findutils make
# gawk bash sed gcc gcc-ada perl bsdtar gzip patch util-linux pkg-config.
# Resumable: finished rebuilds are listed in logs/bootstrap-chroot.done.
#   ./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1
set -eu
W=$(cd "$(dirname "$0")" && pwd)
A=x86_64_tiger
mkdir -p "$W/logs"
stamp=$W/logs/bootstrap-chroot.done
touch "$stamp"
cd "$W/../wignix-packages"
repo=$PWD/hostdir/binpkgs/tiger

if [ ! -s "masterdir-$A/.xbps_chroot_init" ]; then
	echo "=== 1. bootstrap from source $(date +%H:%M:%S)"
	nice -n 10 ./xbps-src -A "$A" bootstrap
fi

# Source packages of everything the bootstrap put in the repository.
sources() {
	local f name
	for f in "$repo"/*.xbps "$repo"/bootstrap/*.xbps; do
		[ -e "$f" ] || continue
		name=$(basename "$f" ".$A.xbps")
		name=${name%-*}
		[ -e "srcpkgs/$name/template" ] && basename "$(realpath "srcpkgs/$name")"
	done | sort -u
}
first="kernel-libc-headers glibc binutils gmp mpfr libmpc gcc"
rest=$(sources | grep -vxE "$(echo "$first" | tr ' ' '|')" || true)
for p in $first $rest; do
	grep -qx "$p" "$stamp" && continue
	echo "=== 2. rebuild for Tiger Lake: $p $(date +%H:%M:%S)"
	nice -n 10 ./xbps-src -A "$A" -j "$(nproc)" -f pkg "$p"
	./xbps-src -A "$A" clean >/dev/null 2>&1 || :
	echo "$p" >> "$stamp"
done

echo "=== 3. recreating the chroot from the rebuilt packages $(date +%H:%M:%S)"
./xbps-src -A "$A" zap
./xbps-src -A "$A" binary-bootstrap
cat "masterdir-$A/.xbps_chroot_init"
echo "=== done $(date +%H:%M:%S)"
