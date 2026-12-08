#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07. Copyright 2026 under the GNU GPL3 License.
# Runs inside make-source.sh's container: /debsrc Debian's mlt 7.42.0-1, /predecessor the published source, /recipe this folder,
# /toolkit sparky-os, /out the new .dsc and Debian tarball.
set -euo pipefail
cd /tmp && mkdir w && cd w
dpkg-source -x /debsrc/mlt_7.42.0-1.dsc tree > /dev/null
tar -xJOf "/predecessor/$PREDECESSOR.debian.tar.xz" debian/changelog > published.changelog
cd tree
patch -p1 -F0 --no-backup-if-mismatch < /recipe/edition-debian.patch
mkdir debian/patches
cp /recipe/patches/*.patch /recipe/patches/series debian/patches/
python3 /recipe/changelog.py debian/changelog /tmp/w/published.changelog /toolkit/repo
test "$(dpkg-parsechangelog -S Version)" = 7.42.0-1+stereo3d1
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 7.42.0-1+stereo3d1+lc1
cd ..
python3 - <<'PACK'
import os, subprocess, sys
sys.path.insert(0, '/toolkit/repo')
import reproducible
reproducible.pack('.', 'tree', int(os.environ['SOURCE_DATE_EPOCH']), stdout=subprocess.DEVNULL)
PACK
cp mlt_7.42.0-1+stereo3d1+lc1.dsc mlt_7.42.0-1+stereo3d1+lc1.debian.tar.xz /out/
