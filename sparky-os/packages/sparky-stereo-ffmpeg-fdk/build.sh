#!/bin/bash
#
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/08
# Copyright 2026 under the GNU GPL3 License
# Builds the retired sparky-stereo-ffmpeg-fdk: an empty package whose upgrade takes away what the helper of that name placed
# on a computer. The helper compiled the edition's FFmpeg with Fraunhofer's AAC encoder on the person's computer; since
# ffmpeg-dmo 10:9.1-dmo1+stereo3d19 the packages in the repository have that encoder.
#   preinst    waits for a local build that is running, and stops the upgrade when it does not end
#   postinst   removes the pin, the state, the log, the lock and the build folders of the helper, each only where the helper
#              wrote it (name and content or kind), and names what it leaves by its path
#   the apt hook /etc/apt/apt.conf.d/99sparky-stereo-ffmpeg-fdk is a conffile of the helper: dpkg-maintscript-helper removes it
#   (a copy the person edited stays beside it as .dpkg-bak, which apt does not read)
# Without the pin apt's next full-upgrade installs the repository's FFmpeg over the local build.
# Needs dpkg-deb. Usage: build.sh   (output goes to $OUT, default ${SPARKY_REPO_DIR})
# Workstation paths come from the local configuration: sparky-os/config/build.conf.example.
# Last update 2026/12/26
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-${SPARKY_REPO_DIR:?}}
VERSION=${VERSION:-20261226.2~sparky9~0+lc1}
PKG=sparky-stereo-ffmpeg-fdk
W=$(mktemp -d "${TMPDIR:-${SPARKY_SCRATCH:?}}/fdk-build.XXXXXX")
trap 'rm -rf "${W:?}"' EXIT
python3 "$HERE/../../../tools/copy-recipe.py" "$HERE" "$W/recipe"
TOOLKIT=$(cd "$HERE/../.." && pwd)
HERE=$W/recipe
D=$W/$PKG
mkdir -p "$D/DEBIAN" "$D/usr/share/doc/$PKG"
for s in preinst postinst postrm; do
	sed "s/@VERSION@/$VERSION/g" "$HERE/$s.in" >"$D/DEBIAN/$s"
	chmod 755 "$D/DEBIAN/$s"
	sh -n "$D/DEBIAN/$s"
done

cat >"$D/usr/share/doc/$PKG/copyright" <<'EOS'
Sparky Stereo OS, Daniel Ramos's (Capitain Jack) edition of SparkyLinux (https://sparkylinux.org, by Paweł "pavroo" Pijanowski).

Upstream Author(s):
    Paweł "pavroo" Pijanowski
    Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>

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
gzip -9n -c "$HERE/CHANGELOG" >"$D/usr/share/doc/$PKG/changelog.gz"
chmod 644 "$D/usr/share/doc/$PKG/changelog.gz" "$D/usr/share/doc/$PKG/copyright"
find "$D" -type d -exec chmod 755 {} +

SIZE=$(du -sk --exclude=DEBIAN "$D" | cut -f1)
cat >"$D/DEBIAN/control" <<EOS
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Installed-Size: $SIZE
Section: oldlibs
Priority: optional
Homepage: https://sparkylinux.org
Bugs: https://github.com/Sparky-OS/sparky-stereo-os/issues
Description: empty package, can be removed (FFmpeg has Fraunhofer's AAC encoder)
 This package used to build Sparky Stereo OS's FFmpeg on your own computer with
 Fraunhofer's AAC encoder (libfdk_aac). The edition's FFmpeg has that encoder
 now, so nothing is built any more. The upgrade to this version takes away what
 the program placed on the computer, and the package is empty: it can be
 removed.
EOS
(cd "$D" && find . -path ./DEBIAN -prune -o -type f -print | sed 's|^\./||' | sort | tr '\n' '\0' | xargs -0 md5sum >DEBIAN/md5sums)
mkdir -p "$OUT"
PYTHONPATH="$TOOLKIT${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone "$D" "$OUT" --authoring "$HERE"
PYTHONPATH="$TOOLKIT${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.release check-identity "$OUT/${PKG}"*"_${VERSION}_all.deb"
echo "built $OUT/${PKG}_${VERSION}_all.deb"
