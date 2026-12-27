#!/bin/bash
# Pull the newest stable kernel into a machine's kernel package (machines/*.sh),
# build it and its out-of-tree modules, boot-test it on that machine's CPU.
#   ./kernel-update.sh <machine>            pull + build + boot test
#   ./kernel-update.sh <machine> --check    print current and available versions only
set -euo pipefail
W=$(cd "$(dirname "$0")" && pwd)
M=${1:?usage: $0 <machine> [--check]}; shift
[ -f "$W/machines/$M.sh" ] || { echo "no machines/$M.sh" >&2; exit 1; }
. "$W/machines/$M.sh"
PKG=$KERNEL ARCH=x86_64 CHANNEL=stable QEMU_MACHINE=q35 EXTRA_MODULES=$MODULES
P=$W/../wignix-packages
T=$P/srcpkgs/$PKG/template
cur=$(sed -n 's/^version=//p' "$T")

new=$(curl -fsSL https://www.kernel.org/releases.json | python3 -I -c "
import json,sys
want=sys.argv[1]
rel=json.load(sys.stdin)['releases']
vs=[r['version'] for r in rel if r['moniker']==want and not r['iseol']]
print(max(vs,key=lambda v:[int(x) for x in v.split('.')]))
" "$CHANNEL")
[[ $new == *.*.* ]] || new=$new.0
echo "$PKG: template $cur, kernel.org $CHANNEL $new"
[ "${1:-}" = --check ] && exit 0

if [ "$new" != "$cur" ]; then
    d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
    base=https://cdn.kernel.org/pub/linux/kernel/v${new%%.*}.x
    curl -fsSL "$base/sha256sums.asc" -o "$d/sums"
    files="linux-${new%.*}.tar.xz"
    [ "${new##*.}" != 0 ] && files+=" patch-$new.xz"
    sums=
    for f in $files; do
        curl -fsSL "$base/$f" -o "$d/$f"
        s=$(sha256sum "$d/$f" | cut -d' ' -f1)
        grep -q "^$s  $f\$" "$d/sums" || { echo "checksum mismatch: $f" >&2; exit 1; }
        sums+="$s "
    done
    python3 -I - "$T" "$new" $sums <<'PY'
import re,sys
p,ver,*sums=sys.argv[1:]
s=open(p).read()
s=re.sub(r'^version=.*$','version='+ver,s,count=1,flags=re.M)
s=re.sub(r'^revision=.*$','revision=1',s,count=1,flags=re.M)
s=re.sub(r'^checksum=(".*?"|\S+)','checksum="'+'\n '.join(sums)+'"',s,count=1,flags=re.M|re.S)
open(p,'w').write(s)
PY
fi

cd "$P"
./xbps-src -A "$ARCH" clean "$PKG" >/dev/null 2>&1 || true
./xbps-src -A "$ARCH" pkg "$PKG"
kver=$(sed -n 's/^version=//p' "$T")_$(sed -n 's/^revision=//p' "$T")

# Out-of-tree modules are bound to one kernel, and an update that breaks them must not ship.
for m in $EXTRA_MODULES; do
    mt=srcpkgs/$m/template
    r=$(sed -n 's/^revision=//p' "$mt")
    sed -i "s/^revision=.*/revision=$((r+1))/" "$mt"
    ./xbps-src -A "$ARCH" clean "$m" >/dev/null 2>&1 || true
    ./xbps-src -A "$ARCH" pkg "$m"
done

# Boot test on the machine's CPU model: the kernel must reach the root-mount panic.
# Packages land in XBPS_ALT_REPOSITORY (etc/conf), not under the git branch.
repo=$P/hostdir/binpkgs/$(sed -n 's/^XBPS_ALT_REPOSITORY=//p' etc/conf)
img=$(mktemp)
XBPS_ARCH=$ARCH xbps-query --repository="$repo" -R --cat="/boot/vmlinuz-$kver" "$PKG" > "$img"
log=$(timeout -k 2 180 qemu-system-x86_64 -accel tcg -cpu "$QEMU_CPU" -smp 2 -m 2048 \
    -M "$QEMU_MACHINE" -display none -no-reboot -serial stdio -kernel "$img" \
    -append 'console=ttyS0 panic=-1' 2>&1 || true)
rm -f "$img"
if ! grep -q 'Unable to mount root fs' <<<"$log" || grep -q 'invalid opcode' <<<"$log"; then
    echo "$log" | tail -30; echo "boot test FAILED for $kver" >&2; exit 1
fi
echo "$PKG-$kver built and boot-tested on $QEMU_CPU"

