#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/15
# Copyright 2026 under the GNU GPL3 License
# Builds calamares-settings-sparky-stereo: the edition's Calamares settings in /etc/calamares, which
# Calamares reads before SparkyLinux's in /usr/share/calamares (the way Debian ships
# calamares-settings-debian). Needs only dpkg-deb.
# Last update 2026/10/16
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-${SPARKY_REPO_DIR:?}}
PKG=calamares-settings-sparky-stereo
VERSION=$(sed -n '2s/^  Version \([^ ]*\) .*/\1/p' "$HERE/CHANGELOG")
VERSION=${VERSION}+lc1
W=$(mktemp -d "${TMPDIR:-/tmp}/cal-settings.XXXXXX")
trap 'rm -rf "$W"' EXIT
RECIPE=$HERE
COPY="$RECIPE/../../../tools/copy-recipe.py"
python3 "$COPY" "$RECIPE" "$W/authoring"
mkdir -p "$W/authoring/build-tools"
cp "$COPY" "$W/authoring/build-tools/"
# the downloads installed by default on the person's machine: one list for the image, the installer and the desktop
# meta (lists/install-downloads.list, queue row 748), kept in the source beside the recipe
cp "$RECIPE/../../lists/install-downloads.list" "$W/authoring/install-downloads.list"
HERE=$W/authoring
D=$W/$PKG
mkdir -p "$D/DEBIAN" "$D/etc/calamares/modules" "$D/usr/lib/$PKG" "$D/usr/share/doc/$PKG"
install -m 644 "$HERE/etc/settings.conf" "$D/etc/calamares/settings.conf"
install -m 644 "$HERE"/etc/modules/*.conf "$D/etc/calamares/modules/"
install -m 644 "$HERE/lib/installer-common" "$D/usr/lib/$PKG/"
install -m 644 "$HERE/install-downloads.list" "$D/usr/lib/$PKG/install-downloads.list"
DOWNLOADS=$(grep -v '^#' "$HERE/install-downloads.list" | grep . | paste -sd, | sed 's/,/, /g')
cp -r "$HERE/lib/lang" "$D/usr/lib/$PKG/"
install -m 755 "$HERE/lib/dual-boot" "$HERE/lib/efi-fallback" "$HERE/lib/grub-language" "$HERE/lib/language-packs" "$HERE/lib/offline-packages" "$HERE/lib/core-fonts" "$HERE/lib/core-fonts-contrib" "$HERE/lib/core-fonts-window" "$HERE/lib/install-downloads" "$HERE/lib/install-downloads-window" "$D/usr/lib/$PKG/"
(cd "$D" && find etc -type f | sed 's|^|/|' | sort) >"$D/DEBIAN/conffiles"
cat >"$D/usr/share/doc/$PKG/copyright" <<'EOS'
Sparky Stereo OS, Daniel Ramos's (Capitain Jack) edition of SparkyLinux (https://sparkylinux.org, by Paweł "pavroo" Pijanowski).

Upstream Author(s):
    Paweł "pavroo" Pijanowski
    Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>

Files: etc/calamares/settings.conf
    Calamares' settings as SparkyLinux ships them (SPDX-License-Identifier: CC0-1.0),
    with the dual-boot, offline package, EFI fallback and GRUB language steps

Files: etc/calamares/modules/bootloader.conf
    Calamares' bootloader settings as SparkyLinux ships them (SPDX-License-Identifier: CC0-1.0),
    with the EFI folder named and Calamares' own fallback copy off

Files: *
    Copyright (C) 2026 Paweł "pavroo" Pijanowski, Daniel Ramos (Capitain Jack)
    License: GPL-3

License:

    This package is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 3 of the License, or
    (at your option) any later version.

    This package is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this package; if not, see <http://www.gnu.org/licenses/>.

On Debian systems, the complete text of the GNU General
Public License can be found in `/usr/share/common-licenses/GPL-3'.
EOS
chmod 644 "$D/usr/share/doc/$PKG/copyright"
SIZE=$(du -sk --exclude=DEBIAN "$D" | cut -f1)
cat >"$D/DEBIAN/control" <<EOS
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Installed-Size: $SIZE
Depends: dash, sparky-stereo-language-tasks (>= 1.0.6), calamares (>= 3.4.3~sparky9~4-1+stereo3d4+lc1), os-prober, util-linux, e2fsprogs, initramfs-tools, sparky-stereo-kernel-settings (>= 20261111.1~sparky9~0), sparky-stereo-cushion-swap (>= 0.3.6+lc1), debconf-i18n, python3, python3-pyqt6, qt6-wayland, sparky-core-fonts-dialog (>= 1.0), sparky-stereo-apt (>= 20261104.3), sparky-stereo-calamares-branding (>= 20261125~sparky9~0+lc1), sparky-stereo-storage-kcm (>= 0.1.1+lc1)
Sparky-Install-Download-Requires: ttf-mscorefonts-installer, $DOWNLOADS
Section: System
Priority: optional
Homepage: https://sparkylinux.org
Description: Sparky Stereo installer settings
  SparkyLinux's Calamares settings with two steps added. Installed beside
  Windows, the hardware clock is kept in local time so both systems show the
  right time, and Windows is listed in the boot menu. The EFI fallback path
  gets the signed chain (shim, GRUB, MokManager) on a machine with no other
  system, and Windows' own fallback loader is left as it is. SparkyLinux's
  apt steps find GRUB's EFI packages in the image without a network.
  The Storage Cleanup page records the period chosen for the computer
  and the account created by the installer.
EOS
(cd "$D" && find . -path ./DEBIAN -prune -o -type f -print | sed 's|^\./||' | sort | tr '\n' '\0' | xargs -0 md5sum >DEBIAN/md5sums)
mkdir -p "$OUT"
PYTHONPATH="$RECIPE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone \
    "$D" "$OUT" --authoring "$HERE"
echo "built $OUT/${PKG}_${VERSION}_all.deb"
