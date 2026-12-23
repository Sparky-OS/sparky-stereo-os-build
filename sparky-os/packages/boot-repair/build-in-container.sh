#!/bin/bash
# Sparky Stereo OS: boot-repair 4ppa200+stereo3d2+lc1 (binaries boot-sav, boot-repair, boot-info, boot-sav-extra and
# os-uninstaller), SparkyLinux's 4ppa200 with one patch for the repair chroot (queue row 890)
# and one for the use counter (queue row 1323).
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
# Runs inside the build container; build.sh starts it. /work is the job folder, /src SparkyLinux's source package
# (boot-repair_4ppa200.dsc and .tar.xz from https://repo.sparkylinux.org/pool/main/b/boot-repair/), /patches this
# folder's patches, /tools this folder, /toolkit the build tree's sparky-os.
# The source is a Debian native one (3.0 (native)): dpkg-source has no patch series for it, so the patches are applied to the
# tree and kept beside the sources as debian/stereo3d1-efivarfs-in-the-repair-chroot.patch and
# debian/stereo3d2-use-counter-only-when-ticked.patch.
trap 'chown -R 1000:1000 /work' EXIT
set -euo pipefail
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: run this through build-provenance.sh (sparky_provenance_init) or export SOURCE_DATE_EPOCH}" "${SOURCE_DATE_RFC2822:?see SOURCE_DATE_EPOCH}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS='parallel=4 nocheck'
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
base=4ppa200
cd /work
mkdir s1 && cd s1
# SparkyLinux's source package, by the sha256 of its Sources index (https://repo.sparkylinux.org/dists/tiamat/main/source/Sources.gz)
printf '%s  %s\n' \
	54fd891272d031f3b67ff9bf55e78b4bccef71da32f2e1facfb9373c99d5f828 /src/boot-repair_$base.dsc \
	24570ac947235afaa1194164c07eff6b4319ddbcd9f931d1c58c86df26e5a109 /src/boot-repair_$base.tar.xz | sha256sum -c
cp /src/boot-repair_$base.dsc /src/boot-repair_$base.tar.xz .
dpkg-source -x boot-repair_$base.dsc t >/dev/null
cd t
patch -p1 --no-backup-if-mismatch < /patches/efivarfs-in-the-repair-chroot.patch
cp /patches/efivarfs-in-the-repair-chroot.patch debian/stereo3d1-efivarfs-in-the-repair-chroot.patch
patch -p1 --no-backup-if-mismatch < /patches/use-counter-only-when-ticked.patch
cp /patches/use-counter-only-when-ticked.patch debian/stereo3d2-use-counter-only-when-ticked.patch
python3 - <<'CHANGELOG'
from pathlib import Path
import os
c = Path('debian/control')
text = c.read_text()
old = ' debhelper-compat (= 12),\n python-all\n'
assert text.count(old) == 1
c.write_text(text.replace(old, ' debhelper-compat (= 12)\n'))
Path('debian/rules').write_text(Path('debian/rules').read_text().rstrip('\n') + '\n\noverride_dh_installchangelogs:\n\tdh_installchangelogs --no-trim\n')
p = Path('debian/changelog')
assert p.read_text().startswith('boot-repair (4ppa200) ')
# the staged +stereo3d1 (row 890, never published) keeps the entry and the date it was built with; the new one is dated by the recipe
for number, date in ((1, 'Fri, 18 Dec 2026 04:35:09 +0000'), (2, os.environ['SOURCE_DATE_RFC2822'])):
    entry = Path(f'/tools/changelog-stereo3d{number}.txt').read_text()
    assert entry.startswith(f'boot-repair (4ppa200+stereo3d{number}) unstable;'), entry[:60]
    p.write_text(entry.rstrip('\n') + '\n\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + date + '\n\n' + p.read_text())
CHANGELOG
head -24 debian/changelog
cd ..
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" t
dpkg-source -b t >/dev/null
rm -rf t
ls
mkdir -p /work/lc && cd /work/lc
cp ../s1/boot-repair_$base+stereo3d2.dsc ../s1/boot-repair_$base+stereo3d2.tar.xz .
dpkg-source -x boot-repair_$base+stereo3d2.dsc /work/lc/source >/dev/null
cd /work/lc/source
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/lc/source $base+stereo3d2+lc1 --toolkit /toolkit
apt-get -y update >/dev/null 2>&1
apt-get -y --no-install-recommends build-dep /work/lc/source >/work/build-dep.log 2>&1
apt-get -y --no-install-recommends install bubblewrap >>/work/build-dep.log 2>&1
dpkg-query -W -f '${Package} ${Version}\n' debhelper dpkg-dev >/work/build-toolchain.txt
mkdir -p "$SPARKY_LC_SCRATCH"
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
useradd --create-home --uid 1000 builder
chown -R builder:builder /work
cd /work/lc/source
bash /run/as-build-user.sh builder env SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" dpkg-buildpackage -us -uc -j4
cd /work/lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*+lc1_*.deb
