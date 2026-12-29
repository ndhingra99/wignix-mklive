#!/bin/bash
# The first step of the i586 tree's build-closure.sh, run on its own as a test
# that the i586 tree builds here: the cross toolchain and glibc, then the
# build root recreated (glibc's build leaves the cross sysroot unusable).
cd ~/wignix/i586/wignix-packages || exit 1
L=~/wignix/i586/wignix-mklive/logs; mkdir -p "$L/pkgs"
echo "$(date -u '+%F %T') start i586-glibc" | tee -a ~/wignix/chain.log
./xbps-src -A x86_64 -a i586 -j "$(( $(nproc) - 1 ))" pkg glibc > "$L/pkgs/glibc.log" 2>&1
rc=$?
echo "$(date -u '+%F %T') end i586-glibc rc=$rc" | tee -a ~/wignix/chain.log
[ $rc = 0 ] || exit 1
./xbps-src -A x86_64 zap >> "$L/pkgs/glibc.log" 2>&1
./xbps-src -A x86_64 binary-bootstrap >> "$L/pkgs/glibc.log" 2>&1 || exit 1
# The recreated root has Void's xbps again; the patched one (0.60.7_8) is
# needed under Rosetta.
R=~/wignix/x86_64/wignix-packages/hostdir/binpkgs/x86_64
XBPS_ARCH=x86_64 xbps-install -y -r masterdir-x86_64 --repository=$R -f xbps-0.60.7_8 libxbps-0.60.7_8 >> "$L/pkgs/glibc.log" 2>&1
