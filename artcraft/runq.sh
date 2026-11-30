#!/bin/sh
# runq.sh PKG... : builds each ArtCraft package in turn (clean first),
# appending "pkg OK|FAIL" to ../logs/artcraft/status.txt; one log per
# package beside it. Rust with fat LTO: 20 to 40 minutes each.
W=$(cd "$(dirname "$0")/.." && pwd)
L=$W/logs/artcraft
mkdir -p "$L"
cd "$W/../wignix-packages" || exit 1
for p in "$@"; do
	./xbps-src -A x86_64_sandy clean $p >/dev/null 2>&1
	if ./xbps-src -A x86_64_sandy -j 16 pkg $p > "$L/$p.log" 2>&1; then
		echo "$p OK" >> "$L/status.txt"
	else
		echo "$p FAIL" >> "$L/status.txt"
	fi
done
echo "QUEUE_DONE" >> "$L/status.txt"
