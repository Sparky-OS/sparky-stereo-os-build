#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
HTTPS_ONLY_APT_CONF=/tmp/https.conf sh /run/https-only-apt.sh
export APT_CONFIG=/tmp/https.conf HOME=/tmp/builder LC_ALL=C.UTF-8
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=4
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
[[ ${SPARKY_BUILD_DIRTY:?} == 0 ]] || { echo 'Build from a clean recipe commit.' >&2; exit 1; }
mkdir -p "$HOME" /work/lc "$SPARKY_LC_SCRATCH"
cd /work/lc
args=()
if [[ ${SPARKY_KWIN_RESUME:-0} == 1 ]]; then
    sha256sum -c source-closure.sha256
    # Discard previously marked package trees only. Keep the compilation and its stamp.
    (
        cd source
        for p in $(dh_listpackages); do
            rm -rf -- "debian/$p" "debian/$p.debhelper.log" "debian/$p.substvars"
        done
        rm -rf -- debian/.debhelper debian/tmp debian/files
    )
    args=(-nc)
else
    cp /src/kwin_6.7.4-2+stereo3d82+lc1.{dsc,debian.tar.xz} /src/kwin_6.7.4.orig.tar.xz{,.asc} .
    sha256sum kwin_* >source-closure.sha256
    dpkg-source -x kwin_6.7.4-2+stereo3d82+lc1.dsc source
fi
cd source
[[ $(dpkg-parsechangelog -S Version) == 4:6.7.4-2+stereo3d82+lc1 ]]
dpkg-checkbuilddeps
dpkg-query -W qt6-base-dev libkf6coreaddons-dev plasma-wayland-protocols
dpkg-buildpackage -b "${args[@]}" -us -uc -j4
cd ..
sha256sum -c source-closure.sha256
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/lc/*.deb
