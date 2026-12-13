#!/bin/bash
# build.sh TAG_ARCHIVE EMPTY_WORK_DIRECTORY
set -euo pipefail
: "${SPARKY_LC_ARCHIVE_CONFIG:?signed offline archive configuration required}" "${SPARKY_LC_SCRATCH:?link scratch required}"
here=$(cd "$(dirname "$0")" && pwd)
tree=$(cd "$here/../.." && pwd)
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL='Capitain_Jack@yahoo.com'
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$tree/repo/reproducible.py" epoch "$here")}
export PYTHONPATH="$tree" DEB_BUILD_OPTIONS=parallel=4
test -n "$SOURCE_DATE_EPOCH"
mkdir -p "$2"
test -z "$(ls -A "$2")"
cp "$1" "$2/kubik_0.13.5.orig.tar.gz"
cd "$2"
echo 'd1e5b4ae339a9ff317ea50c17640cc6e08123300480a4c4ebfc0fa7c93214022  kubik_0.13.5.orig.tar.gz' | sha256sum --check
mkdir kubik-0.13.5
tar -xf kubik_0.13.5.orig.tar.gz --strip-components=1 -C kubik-0.13.5
cd kubik-0.13.5
cp -a "$here/debian" debian
cp "$here/check-texts.cjs" debian/
mkdir debian/patches
for p in "$here"/patches/*.patch; do
    cp "$p" debian/patches/
    basename "$p" >>debian/patches/series
done
python3 -m lean.debian_prepare "$PWD" 0.13.5-0+stereo3d2+lc1 --toolkit "$tree"
python3 "$tree/repo/reproducible.py" normalize-tree "$SOURCE_DATE_EPOCH" "$PWD"
dpkg-buildpackage -S -us -uc -sa -j4
cd ..
dpkg-source -x kubik_*.dsc binary
cd binary
dpkg-buildpackage -B -us -uc -j4
cd ..
python3 -m lean.release check-debs ./*.deb
