#!/bin/bash
# Sparky Stereo OS, queue row 692: build dreamchess 0.3.0-3+stereo3d1 through Lean Code, inside build.sh's container.
# Created by Daniel Ramos (Capitain Jack) 2026/12/11. Copyright 2026 under the GNU GPL3 License.
# /src holds Debian's dreamchess 0.3.0-3 source; /tools this recipe; /toolkit sparky-os; /repo the published edition.
set -euo pipefail
cp /run/host-ca.crt /etc/ssl/certs/ca-certificates.crt
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS XAUTHORITY
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS="parallel=${JOBS:-4} nocheck"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
job=/work
version=0.3.0-3+stereo3d1
trap 'chown -R 1000:1000 "$job"' EXIT
: "${SPARKY_LC_ARCHIVE_CONFIG:?the signed archive configuration}" "${SPARKY_LC_SCRATCH:?the archive gate scratch directory}"
: "${SOURCE_DATE_EPOCH:?the recipe date from build-provenance.sh}"
printf 'deb [signed-by=/etc/apt/trusted.gpg.d/sparky-stereo-repo.asc] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n' > /etc/apt/sources.list.d/multimedia.list
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' > /etc/apt/preferences.d/edition
cp /repo/sparky-stereo-repo.asc /etc/apt/trusted.gpg.d/sparky-stereo-repo.asc
mkdir -p "$job/lc" && cd "$job/lc"
cp /src/dreamchess_0.3.0-3.dsc /src/dreamchess_0.3.0-3.debian.tar.xz /src/dreamchess_0.3.0.orig.tar.gz .
sha256sum --check --quiet /tools/source.sha256
dpkg-source -x dreamchess_0.3.0-3.dsc source > /dev/null
cd source
for p in /tools/patches/*.patch; do
	install -m644 "$p" debian/patches/
	basename "$p" >> debian/patches/series
done
python3 - <<'PY'
from pathlib import Path
c = Path('debian/control').read_text()
old = ' libsdl2-mixer-dev,\n'
assert c.count(old) == 1, 'Debian control changed'
c = c.replace(old, old + ' fonts-dejavu-core,\n fonts-noto-cjk,\n libstereo-declare-dev (>= 1.12.2),\n libx11-dev,\n'
              ' pkgconf,\n python3,\n python3-pil,\n', 1)
# The binary targets run without fakeroot: the Lean Code gate starts the package's programs under bubblewrap, which
# cannot map its user under fakeroot ("bwrap: setting up uid map: Operation not permitted"); Debian's rules change no
# owner and dpkg-deb gives every file root:root as before.
old = 'Standards-Version: 4.7.2\n'
assert c.count(old) == 1, 'Debian control changed'
c = c.replace(old, old + 'Rules-Requires-Root: no\n', 1)
Path('debian/control').write_text(c)
r = Path('debian/rules').read_text()
old = 'override_dh_auto_configure:\n'
assert r.count(old) == 1, 'Debian rules changed'
# The glyphs of the edition's sentences that the game's Latin-1 font lacks (patch 0002), into the data the game installs.
r = r.replace(old, 'execute_before_dh_auto_configure:\n\tpython3 dreamchess/stereo3d/make-glyphs.py dreamchess dreamchess/data/stereo3d\n\n' + old, 1)
Path('debian/rules').write_text(r)
Path('debian/clean').write_text('dreamchess/data/stereo3d/\n')
PY
python3 - debian/changelog <<'CHANGELOG'
import os, pathlib, sys
sys.path.insert(0, '/toolkit/repo')
import reproducible
p = pathlib.Path(sys.argv[1])
date = reproducible.rfc2822(os.environ['SOURCE_DATE_EPOCH'])
p.write_text('dreamchess (0.3.0-3+stereo3d1) unstable; urgency=medium\n\n'
             '  * Sparky Stereo OS (queue row 692): the board in stereo on a screen in a\n'
             '    3D mode, a declared full side-by-side pair through the quad buffer;\n'
             '    two parallel cameras whose separation is the largest that keeps every\n'
             '    pixel inside the person\'s depth limits (libstereo-declare); the stars\n'
             '    at infinity; menus, panels and pointer the same in both eyes; picking\n'
             '    from the camera between the eyes. Enable 3D (on by default) and a\n'
             '    button to the desktop\'s 3D display settings in Configuration.\n'
             '  * The interface reads UTF-8, with the glyphs of the edition\'s sentences in\n'
             '    pl, pt_BR, fr, de, es, ja, ko, zh_CN and zh_TW made at build time.\n'
             '  * Carry upstream\'s c80bc87 (Walter van Niftrik): the colour-picking\n'
             '    framebuffer keeps the window\'s size.\n\n'
             ' -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  ' + date + '\n\n' + p.read_text())
CHANGELOG
apt-get -y update > "$job/apt-update.log" 2>&1
apt-get -y --no-install-recommends install devscripts quilt bubblewrap > "$job/setup.log" 2>&1
apt-get -y --no-install-recommends build-dep "$job/lc/source" > "$job/build-dep.log" 2>&1
dpkg-query -W libstereo-declare-dev libsdl2-dev libglew-dev fonts-noto-cjk fonts-dejavu-core python3-pil > "$job/build-versions.txt"
python3 /toolkit/repo/provenance-files.py . '0002-*.patch' '0003-*.patch'
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . "$version+lc1"
python3 /toolkit/repo/reproducible.py normalize "$SOURCE_DATE_EPOCH" debian
mkdir -p "$SPARKY_LC_SCRATCH"
build_user=$(getent passwd 1000 | cut -d: -f1 || true)
if [ -z "$build_user" ]; then
	useradd --create-home --uid 1000 builder
	build_user=builder
fi
chown -R 1000:1000 "$job" "$SPARKY_LC_SCRATCH"
bash /run/as-build-user.sh "$build_user" env SPARKY_LC_PREVIOUS_SIBLINGS_FILE="$SPARKY_LC_PREVIOUS_SIBLINGS_FILE" \
	SPARKY_LC_SIBLINGS_FILE="$SPARKY_LC_SIBLINGS_FILE" SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" \
	SPARKY_LC_MIN_FREE_GIB="${SPARKY_LC_MIN_FREE_GIB:-1}" \
	dpkg-buildpackage -us -uc -sa "-j${JOBS:-4}"
cd "$job/lc"
PYTHONPATH=/toolkit python3 -m lean.release check-debs ./*0.3.0-3+stereo3d1+lc1*.deb
