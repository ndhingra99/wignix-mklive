#!/bin/bash
# Builds whatever -32bit packages the lists still need.
# Dry-runs an install of every -32bit package in pkglist.txt and machines/*.sh, maps each MISSING
# package to its source package through the srcpkgs symlinks, appends the sources
# to multilib.txt and builds them in the i686 masterdir. Repeats until nothing is
# missing or only sources that already failed remain. Failures go to
# logs/build-multilib-missing.failed. JOBS sets the compile jobs, NO_NATIVE=1
# skips the native packages (after-multilib.txt).
set -u
W=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/logs"
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
failed=$W/logs/build-multilib-missing.failed
: > "$failed"
cd "$W/../wignix-packages" || exit 1
# the i686 masterdir, from Void's i686 repository, as in build-multilib.sh
[ -s masterdir-i686/.xbps_chroot_init ] || ./xbps-src -A i686 binary-bootstrap || exit 1
repo=hostdir/binpkgs/x86_64
missing() {
	local root pk p
	root=$(mktemp -d)
	pk=$( (grep -vE '^\s*#' "$W/pkglist.txt"; for m in "$W"/machines/*.sh; do (. "$m"; echo $PKGS); done) |
		tr ' ' '\n' | grep -E '\-32bit$' | sort -u | tr '\n' ' ')
	# A requested package that is absent from the pool aborts the dry run
	# before any MISSING line is printed, so those are listed first.
	for p in $pk; do
		XBPS_ARCH=x86_64 xbps-query -i --repository=$repo --repository=$repo/multilib \
			--repository=$repo/nonfree "$p" >/dev/null 2>&1 || echo "$p"
	done | sort -u
	XBPS_ARCH=x86_64 xbps-install -n -r "$root" --repository=$repo \
		--repository=$repo/multilib --repository=$repo/nonfree $pk 2>&1 |
		sed -n 's/^.*MISSING: \([^<>=]*\).*/\1/p' | sort -u
	rm -rf "$root"
}
for round in 1 2 3 4 5 6 7 8; do
	srcs=
	for m in $(missing); do
		s=$(basename "$(readlink -f "srcpkgs/${m%-32bit}")")
		[ -e "srcpkgs/$s/template" ] || { echo "=== multilib: no source for $m"; continue; }
		grep -qx "$s" "$failed" && continue
		srcs="$srcs $s"
	done
	srcs=$(echo $srcs | tr ' ' '\n' | sort -u)
	[ -n "$srcs" ] || { echo "=== multilib: closure complete $(date +%H:%M:%S)"; break; }
	echo "=== multilib: round $round, sources: $(echo $srcs | tr '\n' ' ')"
	for s in $srcs; do
		grep -qx "$s" "$W/multilib.txt" || echo "$s" >> "$W/multilib.txt"
		echo "=== multilib: $s $(date +%H:%M:%S)"
		if ! nice -n 10 ./xbps-src -A i686 -j "$jobs" -f pkg "$s"; then
			echo "$s" >> "$failed"
			echo "=== multilib: FAILED $s"
			./xbps-src -A i686 clean "$s" >/dev/null 2>&1
		fi
	done
done
# Native packages that could not build before the 32-bit set existed. They
# use the main masterdir: NO_NATIVE=1 skips them while build-all.sh runs.
if [ "${NO_NATIVE:-0}" = 1 ]; then
	echo "=== multilib: done $(date +%H:%M:%S), $(wc -l < "$failed") failed, native packages skipped (NO_NATIVE=1)"
	exit 0
fi
for p in $(grep -vE '^\s*(#|$)' "$W/after-multilib.txt"); do
	echo "=== multilib: native $p $(date +%H:%M:%S)"
	if ! nice -n 10 ./xbps-src -A x86_64 -j "$jobs" pkg "$p"; then
		echo "$p" >> "$failed"
		echo "=== multilib: FAILED $p"
		./xbps-src -A x86_64 clean "$p" >/dev/null 2>&1
	fi
done
echo "=== multilib: done $(date +%H:%M:%S), $(wc -l < "$failed") failed, still missing: $(missing | tr '\n' ' ')"
