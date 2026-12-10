#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# Builds the successor of the published +stereo3d14 with the two patches of overlay-stereo3d15 (rows 679 and 680), then
# builds libtaskmanager's tests from the same patched tree (Debian's build turns tests off) and runs tasksmodeltest.
set -euo pipefail
trap 'chown -R 1000:1000 /work' EXIT
: "${SOURCE_DATE_EPOCH:?}" "${SOURCE_DATE_RFC2822:?}"
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4
export DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME='Daniel Ramos (Capitain Jack)'

version=4:6.7.4-2+stereo3d15
descriptor=plasma-workspace_6.7.4-2+stereo3d14+lc1.dsc
overlay=/toolkit/packages/plasma-workspace/overlay-stereo3d15

cd /work
printf '%s  %s\n' 2e34e53d46bf63d4c83f1534001c12bf18e9dc95ea537674bbac09ef13e219fe "/predecessor/$descriptor" | sha256sum -c
python3 - "/predecessor/$descriptor" <<'PY'
import hashlib
from pathlib import Path
import shutil
import sys

descriptor = Path(sys.argv[1])
shutil.copy2(descriptor, descriptor.name)
for row in descriptor.read_text().split("Checksums-Sha256:\n", 1)[1].splitlines():
    if not row.startswith(" "):
        break
    digest, size, name = row.split()
    source = descriptor.parent / name
    if source.stat().st_size != int(size):
        raise SystemExit(f"Size mismatch: {source}")
    with source.open("rb") as handle:
        if hashlib.file_digest(handle, "sha256").hexdigest() != digest:
            raise SystemExit(f"SHA-256 mismatch: {source}")
    shutil.copy2(source, name)
PY
dpkg-source --no-check -x "$descriptor" source
python3 /toolkit/repo/plain-from-lc.py --save-plan /work/published-preserve.json source
cp "$overlay/launchers-of-missing-programs.patch" "$overlay/browser-default-stereo-browser.patch" source/debian/patches/
printf '%s\n' launchers-of-missing-programs.patch browser-default-stereo-browser.patch >>source/debian/patches/series

(
    cd source
    dpkg-source --before-build .
    dch --date "$SOURCE_DATE_RFC2822" --newversion "$version" --distribution unstable \
        'Hide a pinned launcher whose program is not installed, and let the Default Applications page select the Stereo Browser as the default browser (rows 679 and 680).'
    cp debian/sparky-provenance-files /work/previous-provenance
    python3 /toolkit/repo/provenance-files.py . 'launchers-of-missing-programs.patch' 'browser-default-stereo-browser.patch'
    while IFS= read -r line; do
        [[ -z $line || $line == '#'* ]] && continue
        grep -Fxq -- "$line" debian/sparky-provenance-files || printf '%s\n' "$line" >>debian/sparky-provenance-files
    done </work/previous-provenance
)
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" source
dpkg-source -b source
PYTHONPATH=/toolkit python3 -m lean.debian_prepare /work/source "$version+lc1" --toolkit /toolkit --preserve-plan /work/published-preserve.json

cp /archive/sparky-stereo-repo.asc /usr/share/keyrings/sparky-stereo-repo.asc
cp /archive/deb-multimedia-keyring.pgp /usr/share/keyrings/deb-multimedia-keyring.pgp
printf 'Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n' >/etc/apt/sources.list.d/sparky.sources
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /usr/share/keyrings/deb-multimedia-keyring.pgp\n' >/etc/apt/sources.list.d/multimedia.sources
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
apt-get --error-on=any update >/work/apt-update.log 2>&1
apt-get -y --allow-downgrades --no-install-recommends build-dep /work/source >/work/build-dep.log 2>&1
apt-get -y --no-install-recommends install bubblewrap >>/work/build-dep.log 2>&1
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
mkdir /work/link-scratch
printf '%s\n' /siblings/*.deb >/work/siblings.txt
chown -R builder:builder /work
python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/source
cd /work/source
# the predecessor (+stereo3d14, published in r1208a) is qualified against the same edition set it was published with: without
# SPARKY_LC_PREVIOUS_SIBLINGS_FILE the gate qualifies it with no sibling at all, and its Depends on sparky-stereo-screensavers
# has no choice (measured on the first run of this job, 2026-12-10)
runuser -u builder -- env SPARKY_LC_PREVIOUS_DIR=/previous SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json \
    SPARKY_LC_SCRATCH=/work/link-scratch SPARKY_LC_SIBLINGS_FILE=/work/siblings.txt \
    SPARKY_LC_PREVIOUS_SIBLINGS_FILE=/work/siblings.txt dpkg-buildpackage -us -uc -j4 >/work/build.log 2>&1
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_*.deb

# libtaskmanager's tests, from the patched tree the packages were built from (Debian builds with BUILD_TESTING=OFF);
# dpkg-buildpackage's --after-build may have unapplied the patches, so they are applied again and the two changes checked
apt-get -y --no-install-recommends install xauth xvfb >>/work/build-dep.log 2>&1
(cd /work/source && runuser -u builder -- dpkg-source --before-build . >/work/test-patches.log 2>&1)
grep -q launcherProgramMissing /work/source/libtaskmanager/tasksmodel.cpp
grep -q test_hideLaunchersOfMissingPrograms /work/source/libtaskmanager/autotests/tasksmodeltest.cpp
grep -q sparky-stereo-browser.desktop /work/source/kcms/componentchooser/components/componentchooserbrowser.cpp
runuser -u builder -- cmake -S /work/source -B /work/test-build -DBUILD_TESTING=ON -DWITH_X11=ON -DQT_QML_NO_CACHEGEN=ON \
    >/work/test-configure.log 2>&1
runuser -u builder -- cmake --build /work/test-build -j4 --target tasksmodeltest launchertasksmodeltest tasktoolstest \
    >/work/test-build.log 2>&1
cd /work/test-build
# each test's exit status in tests.tsv; the job's own status is tasksmodeltest's, which holds the hidden-launcher test
for t in tasksmodeltest launchertasksmodeltest tasktoolstest; do
    set +e
    runuser -u builder -- env QT_QPA_PLATFORM=offscreen "bin/$t" >"/work/$t.log" 2>&1
    printf '%s\t%s\n' "$t" "$?" >>/work/tests.tsv
    set -e
done
cat /work/tests.tsv
grep -qx $'tasksmodeltest\t0' /work/tests.tsv
