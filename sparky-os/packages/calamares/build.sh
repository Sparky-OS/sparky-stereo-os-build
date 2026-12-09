#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(realpath "$here/../..")
published=${CALAMARES_SOURCE:?directory containing the published Calamares source closure}
out=$(realpath "${OUT:?empty output directory}")
# The published +stereo3d4 source already carries patches/automatic-swap.patch (this recipe's +stereo3d4 step);
# +stereo3d5 adds patches/sudo-without-password.patch (queue row 659).
base=3.4.3~sparky9~4-1+stereo3d4+lc1
version=3.4.3~sparky9~4-1+stereo3d5+lc1
dsc="$published/calamares_$base.dsc"
test -z "$(ls -A "$out")"
printf '%s  %s\n' b608d01fae39ddd87178c6c162745e625e729453c7fcc792e81eea4e7b32372d "$dsc" | sha256sum -c
cd "$out"
dpkg-source -x "$dsc" source
cd source
install -m644 "$here/patches/sudo-without-password.patch" debian/patches/
echo sudo-without-password.patch >> debian/patches/series
mv debian/changelog debian/changelog.previous
cat > debian/changelog <<EOF
calamares ($version) unstable; urgency=medium

  * Users page: a box for sudo without the password for the new user
    (queue row 659), unticked by default. The summary page says whether sudo
    will ask the user for the password; when ticked, the rule for that one
    user goes to /etc/sudoers.d/20-installer-nopasswd only after visudo has
    accepted it, and every failure stops the installation with its reason.

 -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ${SOURCE_DATE_RFC2822:?source date from the recipe}

EOF
cat debian/changelog.previous >> debian/changelog
rm debian/changelog.previous
dpkg-source --before-build .
export DEB_BUILD_OPTIONS="parallel=${BUILD_JOBS:-4}"
dpkg-buildpackage -us -uc -sa "-j${BUILD_JOBS:-4}"
cd "$out"
PYTHONPATH="$toolkit" python3 -m lean.release check-debs ./*.deb
