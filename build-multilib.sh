#!/bin/bash
# Builds the 32-bit (multilib) packages Steam needs, the sources in multilib.txt.
# Uses a native i686 masterdir (xbps-src re-execs itself under linux32). Every
# package built there also yields <pkg>-32bit labelled x86_64_sandy, landing in
# hostdir/binpkgs/sandy/multilib. A rerun rebuilds every package in the list;
# retry a single failure with `./xbps-src -A i686 -j "$jobs" pkg <name>` instead.
# Failures go to logs/build-multilib.failed.
#   ./build-multilib.sh > logs/build-multilib.log 2>&1
set -u
W=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$W/logs"
# Compile jobs: every core of this machine but one, unless JOBS says otherwise.
n=$(nproc)
jobs=${JOBS:-$((n > 1 ? n - 1 : 1))}
failed=$W/logs/build-multilib.failed
: > "$failed"
cd "$W/../wignix-packages" || exit 1
[ -d masterdir-i686 ] || ./xbps-src -A i686 binary-bootstrap || exit 1
for p in $(grep -vE '^\s*(#|$)' "$W/multilib.txt"); do
	echo "=== multilib: $p $(date +%H:%M:%S)"
	if ! nice -n 10 ./xbps-src -A i686 -j "$jobs" pkg "$p"; then
		echo "$p" >> "$failed"
		echo "=== multilib: FAILED $p"
		./xbps-src -A i686 clean "$p" >/dev/null 2>&1
	fi
done
echo "=== multilib: done $(date +%H:%M:%S), $(wc -l < "$failed") failed"
