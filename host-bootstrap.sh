#!/bin/bash
# Makes the x86_64 build root this tree cross-builds in
# (wignix-packages/masterdir-x86_64) from WigNix's own x86_64 packages, not
# Void's: base-chroot and everything it needs are linked from the x86_64 tree's
# repository into this tree's local repository, then the root is installed
# from there.
#   ./host-bootstrap.sh            make the root if there is none
#   ./host-bootstrap.sh --fresh    recreate it (build-closure.sh, after glibc)
# X86_64_REPO names the x86_64 repository; by default the x86_64 tree beside
# this one (../../x86_64/wignix-packages/hostdir/binpkgs/x86_64), whose
# bootstrap-chroot.sh has built base-chroot.
set -eu
W=$(cd "$(dirname "$0")" && pwd)
X=${X86_64_REPO:-$W/../../x86_64/wignix-packages/hostdir/binpkgs/x86_64}
cd "$W/../wignix-packages"
if [ "${1:-}" != --fresh ] && [ -s masterdir-x86_64/.xbps_chroot_init ]; then exit 0; fi
[ -d "$X/bootstrap" ] || { echo "no x86_64 repository with base-chroot at $X" >&2; exit 1; }
L=$PWD/hostdir/binpkgs			# this tree's local repository
mkdir -p "$L/bootstrap"
root=$(mktemp -d); trap 'rm -rf "$root"' EXIT
XBPS_ARCH=x86_64 xbps-install -n -y -r "$root" --repository="$X/bootstrap" --repository="$X" base-chroot |
	awk '{print $1}' > "$root/closure"
[ -s "$root/closure" ] || { echo "base-chroot does not resolve in $X" >&2; exit 1; }
added=()
while read -r pv; do
	for sub in bootstrap .; do
		for f in "$X/$sub/$pv.x86_64.xbps" "$X/$sub/$pv.noarch.xbps"; do
			[ -f "$f" ] || continue
			ln -f "$f" "$L/$sub/" 2>/dev/null || cp -p "$f" "$L/$sub/"
			added+=("$L/$sub/${f##*/}")
			continue 3
		done
	done
	echo "not found in $X: $pv" >&2; exit 1
done < "$root/closure"
for sub in bootstrap .; do
	set -- $(printf '%s\n' "${added[@]}" | grep "^$L/$sub/[^/]*$" || true)
	[ $# -gt 0 ] && XBPS_TARGET_ARCH=x86_64 xbps-rindex -a "$@" >/dev/null
done
echo "${#added[@]} x86_64 packages from $X"
[ -d masterdir-x86_64 ] && ./xbps-src -A x86_64 zap
./xbps-src -A x86_64 binary-bootstrap
cat masterdir-x86_64/.xbps_chroot_init
