#!/bin/bash
# Publishes the sandy repository: stages the closures of pkglist.txt and
# machines.txt with their source, signs the staged copy, and rsyncs it to
# the server, where the machines read it as ssh://repo@wignix.net/sandy.
# The build repository stays unsigned: signing it breaks later xbps-src
# local installs.
#
#   ./publish-repo.sh [<package list>...]
# Each list given is published too, resolved on its own (the tiger branch's
# pkglist.txt: its kernel cannot be installed beside linux-sandy).
#
# Needs keys/wignix-sandy-privkey.pem (the key the discs trust; created if
# absent) and an SSH key the server's "publish" user accepts.
set -euo pipefail
W=$(cd "$(dirname "$0")" && pwd)
VP=$W/../wignix-packages
A=x86_64_sandy
BRANCH=sandy
REPO=$VP/hostdir/binpkgs/sandy
STAGE=$W/repo-publish/$BRANCH
KEY=$W/keys/wignix-sandy-privkey.pem
DEST=${WIGNIX_PUBLISH:-publish@wignix.net}:$BRANCH/
SUBS=("" nonfree multilib multilib/nonfree)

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
# Machine packages conflict with each other: one transaction each.
while read -r machine; do
    xbps-install -n -y -r "$root" "${R[@]}" "$machine" \
        | awk '{print $1}' >> "$root/closure"
done < <(grep -vE '^\s*(#|$)' "$W/machines.txt")
# An extra list may bring its own kernel (linux-tiger). base-system wants
# "linux", which is linux-sandy and conflicts with it, so ignore that here.
mkdir -p "$root/xbps.d"; echo ignorepkg=linux > "$root/xbps.d/ignore.conf"
for list in "$@"; do
    mapfile -t EXTRA < <(grep -vE '^\s*(#|$)' "$list")
    xbps-install -n -y -r "$root" -C "$root/xbps.d" "${R[@]}" base-system "${EXTRA[@]}" \
        | awk '{print $1}' >> "$root/closure"
done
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
    # Some templates set distfiles inside a case (linux-sandy).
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
