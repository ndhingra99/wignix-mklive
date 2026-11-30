#!/bin/bash
# Lists every shared library some package in the build repository requires
# that no package in it provides: dependents left behind by a soname bump
# after an upstream update. Output: "<pkgver> <lib.so.N>" per line.
set -u
W=$(cd "$(dirname "$0")" && pwd)
R=$W/../wignix-packages/hostdir/binpkgs/sandy
export XBPS_ARCH=x86_64_sandy
repos="--repository=$R --repository=$R/nonfree --repository=$R/multilib"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
xbps-query -i $repos -R -s '' | sed 's/^\[[^]]*\] //; s/ .*//' > "$T/pkgs"
: > "$T/provides"
: > "$T/requires"
while read -r pv; do
	xbps-query -i $repos -R -p shlib-provides "$pv" 2>/dev/null | tr ' ' '\n' >> "$T/provides"
	xbps-query -i $repos -R -p shlib-requires "$pv" 2>/dev/null | tr ' ' '\n' | sed "s|^|$pv |" >> "$T/requires"
done < "$T/pkgs"
sort -u "$T/provides" > "$T/provides.sorted"
awk 'NR==FNR{p[$1]=1; next} !($2 in p){print}' "$T/provides.sorted" "$T/requires" \
	| grep -v ' $' | sort -u
