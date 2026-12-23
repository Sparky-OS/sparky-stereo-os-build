#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/05
# Copyright 2026 under the GNU GPL3 License
# Runs inside the Lean Code migration container; build-browser.sh starts it. /work: job folder; /in: the published pool folder;
# /patches: browser/ of this recipe; /browser-toolchains: the compiler bundle.
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=${BROWSER_JOBS:-4}
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
# +stereo3d23 (row 820) starts from the published +stereo3d22+lc1 source; the engine commit is the same.
OLD=6.7.5-0+stereo3d22+lc1 NEW=6.7.5-0+stereo3d23 COMMIT=4c092853d72c6f47f7e9448c3108030590685bde OLDCOMMIT=4c092853d72c6f47f7e9448c3108030590685bde
ORIG=sparky-stereo-browser_6.7.5.orig.tar.xz
XITE=sparky-stereo-browser_6.7.5.orig-xite.tar.xz
if [ -z "${BROWSER_RESUME:-}" ]; then
cd /work && mkdir -p plain && cd plain
ln -s "/in/$ORIG" "$ORIG"
cp /xite.tar.xz "$XITE"
printf '%s  %s\n' 997cf4c01ff8a224addddd27d1d926ddb421f17991df949187a5ab834ff6595d "$XITE" | sha256sum -c -
cp "/in/sparky-stereo-browser_$OLD.dsc" "/in/sparky-stereo-browser_$OLD.debian.tar.xz" .
sha256sum sparky-stereo-browser_6.7.5.orig.tar.xz | tee /work/orig.sha256
# 1. The new source package: the published source, the series' patches, the new debian/ entries; dpkg-source -b.
dpkg-source --skip-patches -x "sparky-stereo-browser_$OLD.dsc" src >/dev/null
cd src
mkdir -p debian/patches
# The published +stereo3d22 series ends at 0039 (the recipe's 0001 to 0039, byte for byte); 0040 records this version.
test "$(tail -n 1 debian/patches/series)" = 0039-SOURCE.edition.json-browser-revision.patch
for patch in /patches/0040-*.patch; do
    cp "$patch" debian/patches/
    basename "$patch" >> debian/patches/series
done
# WebGPU on by default (row 820): the block goes into the package's own defaults beside the WebXR lines, as pref(), so a person's
# own value in about:config or in a profile wins.
python3 - <<'PY'
p = 'debian/package-prefs.js'
src = open(p).read()
anchor = 'pref("dom.vr.flat.enabled", true);\n'
assert src.count(anchor) == 1 and 'dom.webgpu.' not in src
open(p, 'w').write(src.replace(anchor, anchor + open('/patches/package-prefs-webgpu.js').read()))
PY
python3 - <<'PY'
import os
top = open('/patches/changelog23.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d23').replace('@DATE@', os.environ['SOURCE_DATE_RFC2822'])
lc = ('sparky-stereo-browser (6.7.5-0+stereo3d23+lc1) UNRELEASED; urgency=medium\n\n'
      '  * Apply verified native Lean Code before compilation and qualified lc1\n'
      '    payload assembly; retain exact authored source and HR companions.\n\n'
      ' -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + os.environ['SOURCE_DATE_RFC2822'] + '\n\n')
old = open('debian/changelog').read()
assert old.startswith('sparky-stereo-browser (6.7.5-0+stereo3d22+lc1)')
open('debian/changelog', 'w').write(lc + top + old)
PY
# The package's languages: the nine of the edition and the four Spanish locales (Spanish is the tenth required language; Mozilla's
# locales carry a territory, and ORDER 473u round 3b gives the same Spanish text to all four). +stereo3d14's source already lists them.
grep -q -- '--locales en-US pl pt-BR fr de ja ko zh-CN zh-TW es-ES es-MX es-AR es-CL$' debian/build.sh
grep -q "^MOZ_SOURCE_CHANGESET=$OLDCOMMIT\$" debian/browser-build.env
sed -i "s/^MOZ_SOURCE_CHANGESET=.*/MOZ_SOURCE_CHANGESET=$COMMIT/" debian/browser-build.env
# The build ID is how a profile learns that its cached interface is old: the same ID over a new package kept the interface of the
# first build, and menus added later never appeared. Every release gets its own, dated by the recipe, always later than the one before.
grep -q '^MOZ_BUILD_DATE=' debian/browser-build.env
sed -i "s/^MOZ_BUILD_DATE=.*/MOZ_BUILD_DATE=$(date -u -d "@$SOURCE_DATE_EPOCH" +%Y%m%d%H%M%S)/" debian/browser-build.env
grep -q "\"browser_commit\": \"$OLDCOMMIT\"" debian/cargo-baseline.json
sed -i "s/\"browser_commit\": \"$OLDCOMMIT\"/\"browser_commit\": \"$COMMIT\"/" debian/cargo-baseline.json
cd ..
dpkg-source --before-build src
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" src
dpkg-source -b src
rm -rf src
sha256sum -c /work/orig.sha256
ls -la
if [ -n "${BROWSER_SOURCE_ONLY:-}" ]; then
    if [ -n "${BROWSER_SOURCE_TMPFS:-}" ]; then
        mkdir /work/sealed
        cp -a -- "$XITE" "sparky-stereo-browser_$NEW+lc1.dsc" "sparky-stereo-browser_$NEW+lc1.debian.tar.xz" /work/sealed/
    fi
    exit 0
fi
# 2. The build, from the new source package.
mkdir -p /work/build && cd /work/build
ln -s "/in/$ORIG" "$ORIG"
cp "/work/plain/$XITE" /work/plain/sparky-stereo-browser_$NEW+lc1.* .
# On a first run with BROWSER_OBJ_DIR or BROWSER_RUST_DIR, Docker has already made source/ for the mount points, and dpkg-source
# refuses an existing target ("unpack target exists"): unpack beside it and move the tree in.
dpkg-source -x "sparky-stereo-browser_$NEW+lc1.dsc" source.unpacked >/dev/null
mkdir -p source && find source.unpacked -mindepth 1 -maxdepth 1 -exec mv -t source {} + && rmdir source.unpacked
test "$(cat source/SOURCE.edition.json | python3 -c 'import json,sys;print(json.load(sys.stdin)["browser_commit"])')" = "$COMMIT"

fi
cd /work/build
if [ -n "${BROWSER_WAIT_BUILD_TMPFS:-}" ]; then
    test "$(stat -f -c %T .)" = tmpfs
    echo "Build-tree tmpfs ready for verified seed"
    while [ ! -f /work/build-tmpfs-ready ]; do sleep 2; done
fi
if [ -n "${BROWSER_WAIT_OBJECT_TMPFS:-}" ]; then
    test "$(stat -f -c %T source/obj-x86_64-pc-linux-gnu)" = tmpfs
    echo "Object tmpfs ready for verified seed"
    while [ ! -f /work/obj-tmpfs-ready ]; do sleep 2; done
fi
if [ -d /browser-rust-seed ]; then
    target=source/obj-x86_64-pc-linux-gnu/x86_64-unknown-linux-gnu
    test "$(stat -f -c %T "$target")" = tmpfs
    cp -a /browser-rust-seed/. "$target/"
    diff -qr /browser-rust-seed "$target"
    du -sb "$target" | tee /work/browser-rust-seed-verified.txt
fi
apt-get -y update >/dev/null 2>&1
apt-get -y --no-install-recommends build-dep /work/build/source >/work/build-dep.log 2>&1
id builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd source
sed -i "s/^mk_add_options MOZ_PARALLEL_BUILD=.*/mk_add_options MOZ_PARALLEL_BUILD=${BROWSER_JOBS:-4}/" debian/mozconfig
# A resumed build keeps its objects; a mounted object folder (BROWSER_OBJ_DIR, BROWSER_RUST_DIR) cannot be removed by debian/rules
# clean ("Device or resource busy"), and the freshly unpacked source has nothing to clean: both build without cleaning.
if [ -n "${BROWSER_RESUME:-}${BROWSER_MOUNTED:-}" ]; then
    NC=-nc
    # Keep compiler objects. The debhelper stamp can skip mach build and
    # package completely, even after the sealed source has changed.
    rm -f debian/debhelper-build-stamp
else
    NC=
fi
bash /run/as-build-user.sh builder env SPARKY_BROWSER_TOOLCHAIN_ROOT=/browser-toolchains dpkg-buildpackage -us -uc -b $NC -j${BROWSER_JOBS:-4}
cp .sparky-lc/source.json /work/native-source.json
cd /work/build
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/build/*+lc1_*.deb
# The link gate (ORDER 414b): the browser's libraries resolve in the public archives and the edition's published tree, with the
# unpublished libstereo-policy1 of /sib as its sibling, and the program starts (LD_BIND_NOW=1, no display).
if [ -d /sib ]; then
    printf '# package\tprogram\targuments\nsparky-stereo-browser\t/usr/lib/sparky-stereo-browser/sparky-stereo-browser-bin\t--version\n' > /work/browser-smoke.tsv
    printf 'deb [trusted=yes] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
    apt-get -y update >/work/apt-update-gate.log 2>&1 || true
    apt-get -y --no-install-recommends install bubblewrap >/work/gate-setup.log 2>&1
    mkdir -p /work/link-scratch && chown -R builder:builder /work/link-scratch
    unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
    PYTHONPATH=/toolkit bash /run/as-build-user.sh builder python3 -m lean.release check-link --archive-config "$SPARKY_LC_ARCHIVE_CONFIG" --scratch "$SPARKY_LC_SCRATCH" \
        --siblings-file /sib/siblings.txt --previous-dir /in --smoke /work/browser-smoke.tsv /work/build/sparky-stereo-browser_*+lc1_amd64.deb 2>&1 | tee /work/link-gate.log
fi
# Hold volatile objects until the installed-browser proof can use the package.
if [ -n "${BROWSER_WAIT_BUILD_TMPFS:-}" ]; then
    mkdir -p /work/finished/build
    find . -maxdepth 1 -type f -name 'sparky-stereo-browser*' -exec cp -a -t /work/finished/build {} +
    chown -R 1000:1000 /work/finished
fi
if [ -n "${BROWSER_WAIT_OBJECT_TMPFS:-}${BROWSER_WAIT_BUILD_TMPFS:-}" ]; then
    touch /work/obj-tmpfs-build-complete
    while [ ! -f /work/obj-tmpfs-done ]; do sleep 2; done
fi
