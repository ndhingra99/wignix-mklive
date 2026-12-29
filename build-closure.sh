#!/bin/bash
# Cross-builds every package in pkglist.txt and pkglist-build.txt for i586 from the wignix-packages
# checkout next to this one. Packages that already have a binary package are
# skipped (XBPS_PRESERVE_PKGS in etc/conf). One line per package goes to
# logs/closure-summary.txt, the full output to logs/pkgs/<name>.log.
#
# glibc is built on its own first and the build root is recreated after it:
# building glibc installs and then removes kernel headers in the cross
# sysroot, which breaks every package built after it in the same root.
set -u
W=$(cd "$(dirname "$0")" && pwd)
S=${PACKAGES:-$W/../wignix-packages}
REPO=$S/hostdir/binpkgs/i586
mkdir -p "$W/logs/pkgs"
sum=$W/logs/closure-summary.txt
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
: > "$sum"

cd "$S" || exit 1
if ! compgen -G "$REPO/glibc-[0-9]*.i586.xbps" >/dev/null; then
	./xbps-src -A x86_64 -a i586 -j "$jobs" pkg glibc > "$W/logs/pkgs/glibc.log" 2>&1 ||
		{ echo "FAIL  glibc" | tee -a "$sum"; exit 1; }
	"$W/host-bootstrap.sh" --fresh >> "$W/logs/pkgs/glibc.log" 2>&1 || exit 1
fi

pass=0 fail=0
# pkglist.txt, then pkglist-build.txt: all an i586 machine needs to rebuild
# everything from the published repository (build-deps.sh).
for p in $(grep -vhE '^\s*(#|$)' "$W/pkglist.txt" "$W/pkglist-build.txt" | awk '!seen[$0]++'); do
	start=$SECONDS
	if ./xbps-src -A x86_64 -a i586 -j "$jobs" pkg "$p" > "$W/logs/pkgs/$p.log" 2>&1; then
		echo "PASS  $p  ($((SECONDS - start))s)" >> "$sum"; pass=$((pass + 1))
	else
		echo "FAIL  $p  ($((SECONDS - start))s)  $(grep -m1 -E '=> ERROR|error:' "$W/logs/pkgs/$p.log" | cut -c1-120)" >> "$sum"
		fail=$((fail + 1))
	fi
done
echo "=== DONE. $pass passed, $fail failed ===" >> "$sum"
[ "$fail" = 0 ]
