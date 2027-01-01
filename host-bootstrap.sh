#!/bin/bash
# Makes the x86_64 build root this tree cross-builds in
# (wignix-packages/masterdir-x86_64) from WigNix's own x86_64 packages, not
# Void's, on this machine alone:
# - base-chroot already in this tree's local repository: the root is
#   installed from it;
# - an x86_64 tree beside this one (X86_64_REPO; by default
#   ../../x86_64/wignix-packages/hostdir/binpkgs/x86_64, after its
#   bootstrap-chroot.sh): base-chroot and everything it needs are linked from
#   its repository, then the root is installed;
# - neither: base-chroot is built from source here with this machine's own
#   compiler (xbps-src bootstrap, as the x86_64 tree starts), then the
#   packages with root-only subpackages are rebuilt in it; once, hours.
#   ./host-bootstrap.sh            make the root if there is none
#   ./host-bootstrap.sh --fresh    recreate it (build-closure.sh, after glibc)
set -eu
W=$(cd "$(dirname "$0")" && pwd)
X=${X86_64_REPO:-$W/../../x86_64/wignix-packages/hostdir/binpkgs/x86_64}
cd "$W/../wignix-packages"
if [ "${1:-}" != --fresh ] && [ -s masterdir-x86_64/.xbps_chroot_init ]; then exit 0; fi
L=$PWD/hostdir/binpkgs			# this tree's local repository
have_base() {	# xbps-src builds into binpkgs/<branch> (i586); links go to binpkgs
	XBPS_ARCH=x86_64 xbps-query -i --repository="$L/i586/bootstrap" --repository="$L/i586" \
		--repository="$L/bootstrap" --repository="$L" base-chroot >/dev/null 2>&1
}
link_from_x86_64_tree() {
	mkdir -p "$L/bootstrap"
	root=$(mktemp -d); trap 'rm -rf "$root"' EXIT
	XBPS_ARCH=x86_64 xbps-install -n -y -r "$root" --repository="$X/bootstrap" --repository="$X" base-chroot |
		awk '{print $1}' > "$root/closure"
	[ -s "$root/closure" ] || { echo "base-chroot does not resolve in $X" >&2; exit 1; }
	# Each package comes with every other package built from the same source at
	# that version (zlib brings zlib-devel): xbps-src takes a source as built when
	# one of its packages is in the repository, so a missing sibling would never
	# be built.
	declare -A subs
	for d in srcpkgs/*; do
		t=$(basename "$(readlink -f "$d")"); subs[$t]+=" ${d##*/}"
	done
	added=()
	while read -r pv; do
		n=${pv%-*} v=${pv##*-}
		s=$(basename "$(readlink -f "srcpkgs/$n")")
		found=
		for m in ${subs[$s]:-$n}; do
			for sub in bootstrap .; do
				for f in "$X/$sub/$m-$v.x86_64.xbps" "$X/$sub/$m-$v.noarch.xbps"; do
					[ -f "$f" ] && [ ! -e "$L/$sub/${f##*/}" ] || continue
					ln -f "$f" "$L/$sub/" 2>/dev/null || cp -p "$f" "$L/$sub/"
					added+=("$L/$sub/${f##*/}")
				done
				[ -e "$L/$sub/$m-$v.x86_64.xbps" ] || [ -e "$L/$sub/$m-$v.noarch.xbps" ] && [ "$m" = "$n" ] && found=1
			done
		done
		[ -n "$found" ] || { echo "not found in $X: $pv" >&2; exit 1; }
	done < "$root/closure"
	for sub in bootstrap .; do
		set -- $(printf '%s\n' "${added[@]}" | grep "^$L/$sub/[^/]*$" || true)
		[ $# -gt 0 ] && XBPS_TARGET_ARCH=x86_64 xbps-rindex -a "$@" >/dev/null
	done
	echo "${#added[@]} x86_64 packages from $X"
}
if ! have_base; then
	if [ -d "$X/bootstrap" ]; then
		link_from_x86_64_tree
	else
		echo "no base-chroot here and no x86_64 tree at $X: building it from source"
		[ -d masterdir-x86_64 ] && ./xbps-src -A x86_64 zap
		./xbps-src -A x86_64 bootstrap
		# Some bootstrap packages get subpackages only inside a root (templates
		# test CHROOT_READY): binutils-devel and libiberty-devel, gcc's
		# Fortran, Objective-C, Go and D compilers (gdc via gcc11-gdc),
		# libcap-pam, openssl-c_rehash. xbps-src takes a built package's
		# siblings as built, so they are rebuilt there (as the x86_64 tree's
		# rebuild-chroot.sh does); hours.
		for p in binutils gcc libcap openssl; do
			./xbps-src -A x86_64 -f pkg "$p"
		done
		cat masterdir-x86_64/.xbps_chroot_init
		exit 0
	fi
fi
[ -d masterdir-x86_64 ] && ./xbps-src -A x86_64 zap
./xbps-src -A x86_64 binary-bootstrap
cat masterdir-x86_64/.xbps_chroot_init
