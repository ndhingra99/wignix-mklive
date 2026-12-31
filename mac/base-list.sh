#!/bin/bash
# Lists, relative to the x86_64 repository, the packages an i586 tree's build
# root is made from (host-bootstrap.sh): base-chroot's closure, each with every
# package built from the same source. Run on the VM with the x86_64 tree, in
# the x86 userland; `wignix fetch-base` on an i586 VM runs it there.
set -euo pipefail
P=$HOME/wignix/x86_64/wignix-packages R=$HOME/wignix/x86_64/wignix-packages/hostdir/binpkgs/x86_64
cd "$P"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
XBPS_ARCH=x86_64 xbps-install -n -y -r "$t" --repository="$R/bootstrap" --repository="$R" base-chroot |
	awk '{print $1}' | while read -r pv; do
	n=${pv%-*} v=${pv##*-}
	s=$(basename "$(readlink -f "srcpkgs/$n")")
	for m in "$s" $(find srcpkgs -maxdepth 1 -lname "$s" -printf '%f '); do
		for sub in bootstrap/ ""; do
			for f in "$R/$sub$m-$v".{x86_64,noarch}.xbps; do [ -f "$f" ] && echo "$sub${f##*/}"; done
		done
	done
done | sort -u
