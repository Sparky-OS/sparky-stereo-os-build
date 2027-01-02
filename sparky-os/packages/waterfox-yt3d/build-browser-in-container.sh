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
# +stereo3d30 starts from the published +stereo3d23+lc1 source (+stereo3d24 to +stereo3d29 were built and never published); its engine
# commit is the head of the engine branch of this work (Sparky-OS/stereo-waterfox).
OLD=6.7.5-0+stereo3d23+lc1 NEW=6.7.5-0+stereo3d30 COMMIT=e4e1d24a3f5a0e08f666040bed7bd8bab99797ff OLDCOMMIT=4c092853d72c6f47f7e9448c3108030590685bde
ORIG=sparky-stereo-browser_6.7.5.orig.tar.xz
XITE=sparky-stereo-browser_6.7.5.orig-xite.tar.xz
if [ -z "${BROWSER_RESUME:-}" ]; then
# How far apart the eyes of a real 3D scene stand is the shared library's own number: no patch line may hold it. The library is the
# unpublished one beside this build, or the published one.
for policy in /sib/libstereo-policy1_*_amd64.deb /repo/pool/main/s/stereo-layer/libstereo-policy1_*_amd64.deb; do [ -f "$policy" ] && break; done
[ -f "$policy" ] || { echo "no libstereo-policy1 in SIBLINGS_DIR or SPARKY_REPO_DIR" >&2; exit 1; }
dpkg-deb -x "$policy" /tmp/policy
python3 -I "$(dirname "$0")/check-eye-distance.py" "$(ls /tmp/policy/usr/lib/x86_64-linux-gnu/libstereo-policy.so.1)" /patches/*.patch /patches/*.top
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
# The published +stereo3d23 series ends at 0040 (the recipe's 0001 to 0040, byte for byte). 0041 to 0096 are the engine's commits:
# WebXR on the flat stereo display (inline and immersive input, the view angle, the eye cameras, the sentences of a flat scene) and, 0077,
# an element put back on top is painted there. 0097 is the view selector in nine languages, 0098 the sentences of a flat scene in nine,
# 0099 records the engine commit and this version.
# +stereo3d23's own defaults already carry the WebGPU block.
test "$(tail -n 1 debian/patches/series)" = 0040-SOURCE.edition.json-version-of-the-WebGPU-default.patch
grep -q 'dom.webgpu.enabled' debian/package-prefs.js
for patch in /patches/004[1-9]-*.patch /patches/005[0-9]-*.patch /patches/006[0-9]-*.patch /patches/007[0-9]-*.patch /patches/008[0-9]-*.patch /patches/009[0-9]-*.patch; do
    cp "$patch" debian/patches/
    basename "$patch" >> debian/patches/series
done
python3 - <<'PY'
import os
date = os.environ['SOURCE_DATE_RFC2822']
top = open('/patches/changelog30.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d30').replace('@DATE@', date)
top += open('/patches/changelog29.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d29').replace('@DATE@', date)
top += open('/patches/changelog28.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d28').replace('@DATE@', date)
top += open('/patches/changelog27.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d27').replace('@DATE@', date)
top += open('/patches/changelog25.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d25').replace('@DATE@', date)
top += open('/patches/changelog24m1.top').read().replace('@DEBVERSION@', '6.7.5-0+stereo3d24').replace('@DATE@', date)
lc = ('sparky-stereo-browser (6.7.5-0+stereo3d30+lc1) UNRELEASED; urgency=medium\n\n'
      '  * Apply verified native Lean Code before compilation and qualified lc1\n'
      '    payload assembly; retain exact authored source and HR companions.\n\n'
      ' -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + os.environ['SOURCE_DATE_RFC2822'] + '\n\n')
old = open('debian/changelog').read()
assert old.startswith('sparky-stereo-browser (6.7.5-0+stereo3d23+lc1)')
open('debian/changelog', 'w').write(lc + top + old)
PY
# The eyes' distance for a real 3D scene by the kind of display is libstereo-policy 1.27's; with an older library every
# scene would be flat, so the package asks for it.
grep -q 'libstereo-policy1 (>= 1.15.0)$' debian/control
sed -i 's/libstereo-policy1 (>= 1.15.0)$/libstereo-policy1 (>= 1.27.0)/' debian/control
# The kind of display comes from Stereo KWin (kde_stereo_content_manager_v1 from version 8 on, first in 6.7.4-3+stereo3d3). An older one
# leaves every scene flat, so apt brings the newer KWin along with the browser; Breaks, not Depends: the browser runs on other desktops.
if grep -q '^Breaks:' debian/control; then echo 'the published control names a Breaks of its own: add to it' >&2; exit 1; fi
sed -i '/libstereo-policy1 (>= 1.27.0)$/a Breaks: kwin-wayland (<< 4:6.7.4-3+stereo3d3~)' debian/control
grep -q '^Breaks: kwin-wayland (<< 4:6.7.4-3+stereo3d3~)$' debian/control
# The package's languages: the nine of the edition and the four Spanish locales (Spanish is the tenth required language; Mozilla's
# locales carry a territory, and the edition gives the same Spanish text to all four). +stereo3d14's source already lists them.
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
runuser -u builder -- env SPARKY_BROWSER_TOOLCHAIN_ROOT=/browser-toolchains dpkg-buildpackage -us -uc -b $NC -j${BROWSER_JOBS:-4}
cp .sparky-lc/source.json /work/native-source.json
cd /work/build
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/build/*+lc1_*.deb
# The link gate: the browser's libraries resolve in the public archives and the edition's published tree, with the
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
