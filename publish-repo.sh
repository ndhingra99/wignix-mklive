#!/bin/bash
# Publishes the WigNix x86_64 repository: stages the closures of pkglist.txt,
# of each machine's packages (machines/*.sh) and of pkglist-build.txt (all a
# WigNix machine needs to rebuild everything from this repository) with their
# source, signs the staged copy, and rsyncs it to the server, where every
# WigNix x86_64 machine reads it as ssh://repo@wignix.net/x86_64. The build
# repository stays unsigned: signing it breaks later xbps-src local installs.
#
#   ./publish-repo.sh
#
# Needs keys/wignix-privkey.pem (the key the discs trust; created if absent)
# and an SSH key the server's "publish" user accepts.
set -euo pipefail
W=$(cd "$(dirname "$0")" && pwd)
VP=$W/../wignix-packages
A=x86_64
BRANCH=x86_64
REPO=$VP/hostdir/binpkgs/x86_64
STAGE=$W/repo-publish/$BRANCH
KEY=$W/keys/wignix-privkey.pem
DEST=${WIGNIX_PUBLISH:-publish@wignix.net}:$BRANCH/
# bootstrap/ holds base-chroot, the build root (part of pkglist-build.txt).
SUBS=("" bootstrap nonfree multilib multilib/nonfree)

step() { echo "== $(date +%T) $*"; }

# The published source/ is HEAD of both trees, so it has to be what was built.
for g in "$VP" "$W"; do
    if [ -n "$(git -C "$g" status --porcelain)" ]; then
        echo "$g has uncommitted changes; commit first" >&2; exit 1
    fi
done

export XBPS_ARCH=$A XBPS_TARGET_ARCH=$A
[ -f "$KEY" ] || { umask 077; openssl genrsa -out "$KEY" 4096; umask 022; }
root=$(mktemp -d); trap 'rm -rf "$root"' EXIT
mapfile -t PKGS < <(grep -vE '^\s*(#|$)' "$W/pkglist.txt")
step "resolving the package list"
R=() Q=()
for sub in "${SUBS[@]}"; do
    [ -d "$REPO/$sub" ] && R+=(-R "$REPO/$sub")
    [ -d "$REPO/$sub" ] && Q+=(--repository="$REPO/$sub")
done
xbps-install -S -n -y -r "$root" "${R[@]}" base-system "${PKGS[@]}" \
    | awk '{print $1}' > "$root/closure"
# The machines' kernels conflict with each other: one transaction each, with
# base-system, the shared list and that machine's own packages.
for m in "$W"/machines/*.sh; do
    read -ra MP < <(. "$m"; echo $MACHINE_PKG $PKGS)
    xbps-install -n -y -r "$root" "${R[@]}" base-system "${PKGS[@]}" "${MP[@]}" \
        | awk '{print $1}' >> "$root/closure"
done
# Everything a WigNix machine needs to rebuild all of this from this repository
# (pkglist-build.txt, from build-deps.sh). Some of it conflicts (alternatives,
# kernels), so each package is resolved on its own.
step "resolving the build list"
while read -r p; do
    xbps-install -n -y -r "$root" "${R[@]}" "$p" 2>/dev/null | awk '{print $1}' >> "$root/closure" ||
        echo "build list: cannot resolve $p" >&2
done < <(grep -vE '^\s*(#|$)' "$W/pkglist-build.txt")
sort -u -o "$root/closure" "$root/closure"
[ -s "$root/closure" ]
rm -rf "$STAGE"
for sub in "${SUBS[@]}"; do mkdir -p "$STAGE/$sub"; done

step "collecting source for $(wc -l < "$root/closure") packages"
# Corresponding source, beside the binaries in source/: both trees at HEAD
# and the upstream distfiles of every package in the closure. Restricted
# packages are not redistributable and are left out. A package whose
# distfiles are missing from hostdir/sources stops the publish.
srcdir=$STAGE/source; mkdir -p "$srcdir/distfiles"
missing=()
while read -r pv; do
    name=${pv%-*}; ver=${pv##*-}; ver=${ver%_*}
    # The template that built this binary: its sourcepkg, not its name, which
    # an upstream rename can point at another template (icu-devel).
    src=$(xbps-query -i "${Q[@]}" -p sourcepkg "$pv" 2>/dev/null) || :
    t=$VP/srcpkgs/${src:-${name%-32bit}}
    [ -e "$t/template" ] || { missing+=("$pv(no template)"); continue; }
    base=$(basename "$(readlink -f "$t")")
    tmpl=$VP/srcpkgs/$base/template
    grep -q '^restricted=yes' "$tmpl" && continue
    # Some templates set distfiles inside a case (the kernels).
    grep -qE '^[[:space:]]*distfiles\+?=' "$tmpl" || continue
    d=$VP/hostdir/sources/$base-$ver
    [ -d "$d" ] || { missing+=("$base-$ver"); continue; }
    [ -e "$srcdir/distfiles/$base-$ver" ] || cp -rl "$d" "$srcdir/distfiles/"
done < "$root/closure"
if [ ${#missing[@]} -gt 0 ]; then
    printf 'no source for: %s\n' "${missing[@]}" | sort -u >&2
    exit 1
fi
for g in "$VP" "$W"; do
    n=$(basename "$(readlink -f "$g")")
    git -C "$g" archive --format=tar.gz --prefix="$n/" \
        -o "$srcdir/$n-$(git -C "$g" rev-parse --short=12 HEAD).tar.gz" HEAD
done

step "staging the packages"
while read -r pv; do
    for sub in "${SUBS[@]}"; do
        src="$REPO/${sub:+$sub/}$pv.$A.xbps"
        [ -f "$src" ] || src="$REPO/${sub:+$sub/}$pv.noarch.xbps"
        [ -f "$src" ] || continue
        cp -l "$src" "$STAGE/${sub:+$sub/}"; break
    done
done < "$root/closure"

for sub in "${SUBS[@]}"; do
    r=$STAGE${sub:+/$sub}
    if ! compgen -G "$r/*.xbps" >/dev/null; then
        # Every client lists all the trees and a missing repodata aborts
        # its sync, so an empty tree still gets an index. xbps-rindex
        # can't create or sign an empty one: index a seed package, drop
        # it, clean. Unsigned is fine: there is nothing in it to fetch.
        seeds=("$STAGE"/*.xbps); seed=${seeds[0]}
        cp -l "$seed" "$r/"
        xbps-rindex -a "$r/${seed##*/}" >/dev/null
        rm -f "$r/${seed##*/}"
        xbps-rindex -c "$r" >/dev/null
        continue
    fi
    step "indexing and signing $(compgen -G "$r/*.xbps" | wc -l) packages in ${sub:-main}"
    xbps-rindex -a "$r"/*.xbps >/dev/null
    xbps-rindex --privkey "$KEY" --sign --signedby "git@wignix.net" "$r"
    xbps-rindex --privkey "$KEY" --sign-pkg "$r"/*.xbps >/dev/null
done

# The public key the disc trusts, in the name and format xbps stores it.
keyroot=$root/keyroot; mkdir -p "$keyroot"
yes | xbps-install -S -r "$keyroot" --repository "$STAGE" >/dev/null 2>&1 || :
compgen -G "$keyroot/var/db/xbps/keys/*.plist" >/dev/null
rm -f "$W"/keys/*.plist
cp "$keyroot"/var/db/xbps/keys/*.plist "$W/keys/"

step "uploading $(du -sh "$STAGE" | cut -f1) to $DEST"
rsync -a --delete --partial --info=progress2 --chmod=D755,F644 "$STAGE/" "$DEST"
echo "published $(wc -l < "$root/closure") packages:" \
    "ssh://repo@wignix.net/$BRANCH"
