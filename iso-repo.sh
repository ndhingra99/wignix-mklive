#!/bin/bash
# Maintains the package repository on the disc, holding what the live rootfs doesn't have.
#   iso-repo.sh list <rootfs> <builddir>   record the packages to offer, in priority order
#   iso-repo.sh fill <imagedir> <builddir> copy them while the image stays under ISO_LIMIT
# Reads ISO_ARCH, ISO_LIMIT, ISO_REPOS (directories) and ISO_EXTRA_PKGS from the environment.
set -eu

action=$1
list=$3/disc-repo.list

case "$action" in
list)
	rootfs=$2
	args=()
	for r in $ISO_REPOS; do
		args+=("--repository=$r")
	done
	: > "$list"
	for pkg in $ISO_EXTRA_PKGS; do
		XBPS_ARCH=$ISO_ARCH xbps-install -r "$rootfs" "${args[@]}" -n -y "$pkg" |
			awk '$2 == "install" { print $1 }' >> "$list"
	done
	;;
fill)
	image=$2
	used=$(du -sb "$image" | cut -f1)
	# Directory records and the boot catalog.
	budget=$((ISO_LIMIT - used - 16 * 1024 * 1024))
	if [ "$budget" -lt 0 ]; then
		echo "image is $used bytes before the disc repository, limit is $ISO_LIMIT" >&2
		exit 1
	fi
	mkdir -p "$image/repo"
	kept=0
	skipped=0
	while read -r pv; do
		[ -e "$image/repo/$pv.$ISO_ARCH.xbps" ] && continue
		found=
		for r in $ISO_REPOS; do
			[ -f "$r/$pv.$ISO_ARCH.xbps" ] && found=$r/$pv.$ISO_ARCH.xbps && break
		done
		if [ -z "$found" ]; then
			echo "not in any repository: $pv" >&2
			exit 1
		fi
		size=$(stat -c %s "$found")
		if [ "$size" -gt "$budget" ]; then
			skipped=$((skipped + 1))
			continue
		fi
		cp "$found" "$image/repo/"
		budget=$((budget - size))
		kept=$((kept + 1))
	done < "$list"
	if [ "$kept" -gt 0 ]; then
		XBPS_TARGET_ARCH=$ISO_ARCH xbps-rindex -a "$image"/repo/*.xbps
	fi
	echo "disc repository: $kept packages, $skipped left out, $budget bytes unused"
	;;
*)
	echo "usage: iso-repo.sh list|fill <dir> <builddir>" >&2
	exit 1
	;;
esac
