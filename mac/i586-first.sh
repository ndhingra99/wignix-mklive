#!/bin/bash
# The first step of the i586 tree's build-closure.sh, run on its own as a test
# that the i586 tree builds here: the cross toolchain and glibc, then the
# build root recreated (glibc's build leaves the cross sysroot unusable), and
# makes that root first if there is none: all from WigNix's own x86_64
# packages (wignix-mklive/host-bootstrap.sh in the i586 tree), not Void's.
cd ~/wignix/i586/wignix-packages || exit 1
../wignix-mklive/host-bootstrap.sh || exit 1
L=~/wignix/i586/wignix-mklive/logs; mkdir -p "$L/pkgs"
echo "$(date -u '+%F %T') start i586-glibc" | tee -a ~/wignix/chain.log
./xbps-src -A x86_64 -a i586 -j "$(( $(nproc) - 1 ))" pkg glibc > "$L/pkgs/glibc.log" 2>&1
rc=$?
echo "$(date -u '+%F %T') end i586-glibc rc=$rc" | tee -a ~/wignix/chain.log
[ $rc = 0 ] || exit 1
# The fresh root comes from WigNix's own x86_64 packages, patched xbps included.
../wignix-mklive/host-bootstrap.sh --fresh >> "$L/pkgs/glibc.log" 2>&1
