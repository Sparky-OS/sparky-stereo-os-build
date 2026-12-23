#!/bin/bash
# This entry point runs in the disposable container created by build.sh.
set -euo pipefail
REPRO=/run/reproducible.py
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: export SOURCE_DATE_EPOCH (python3 sparky-os/repo/reproducible.py epoch RECIPE_DIR) or run through build-provenance.sh}"
export SOURCE_DATE_EPOCH
export DEBIAN_FRONTEND=noninteractive
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
# nocheck: PipeWire's test suite is not run in this build (row 682, continuation 9). It compiles Debian's PipeWire source
# without the edition's patch 0005 (pwtest's core limit of 1), so each run of the suite left three SIGABRT records of
# test-spa's expected aborts in the build host's crash list. The plugin is the one file this package ships, and its
# function is proved by tests/aac-codec/run.sh: PipeWire's Bluetooth monitor loads it beside the PipeWire it is pinned to,
# a 1 kHz tone survives its encode and decode, and its decoder refuses a buffer smaller than a frame. PipeWire's own
# recipe (../pipewire-stereo-61) still runs the suite, with patch 0005.
export DEB_BUILD_OPTIONS='parallel=4 nocheck'

sed -i 's/^Types: deb$/Types: deb deb-src/; s/^Components: main$/Components: main contrib non-free non-free-firmware/' \
    /etc/apt/sources.list.d/debian.sources
apt-get -q update
apt-get -y --no-install-recommends install build-essential debhelper devscripts \
    debian-keyring gnupg python3
# the edition's FDK AAC is deb-multimedia's (libfdk-aac2 1:3.0.0-dmo1 on an installed edition): the plugin links that one
# library, so only fdk-aac comes from deb-multimedia and everything else from Debian
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /archive/deb-multimedia-keyring.pgp\n' \
    >/etc/apt/sources.list.d/deb-multimedia.sources
printf 'Package: *\nPin: origin www.deb-multimedia.org\nPin-Priority: 100\n\nPackage: fdk-aac libfdk-aac-dev libfdk-aac2\nPin: origin www.deb-multimedia.org\nPin-Priority: 990\n' \
    >/etc/apt/preferences.d/fdk-aac-from-deb-multimedia
apt-get -q update
# python3 exists only from here on in a bare debian:testing image
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_RFC2822
cd /work      # a volume: the build user's container (repo/as-build-user.sh) shares the mounts and nothing else
DSC=pipewire_${DEBV#*:}.dsc
if [ -n "${PIPEWIRE_DIR:-}" ]; then
    # a PipeWire Debian's archive does not carry (the edition's own): its .dsc and the files it names, checksums verified
    cp "$PIPEWIRE_DIR/$DSC" .
    sed -n '/^Files:/,/^[^ ]/s/^ [0-9a-f]* [0-9]* //p' "$DSC" | while read -r file; do cp "$PIPEWIRE_DIR/$file" .; done
    dscverify --no-sig-check "$DSC"
    # the plugin's exact Depends names that PipeWire's libspa-0.2-bluetooth: the link gate solves it from its packages
    find "$PIPEWIRE_DIR" -maxdepth 1 \( -name "*_${DEBV#*:}_amd64.deb" ! -name '*-dbgsym_*' -o \
        -name "*_${DEBV#*:}_all.deb" \) | sort >/work/pipewire-siblings.txt
    grep -q "/libspa-0.2-bluetooth_${DEBV#*:}_amd64.deb\$" /work/pipewire-siblings.txt
    export SPARKY_LC_SIBLINGS_FILE=/work/pipewire-siblings.txt
else
    apt-get source --download-only --only-source "pipewire=$DEBV"
    dscverify --keyring /usr/share/keyrings/debian-keyring.gpg "$DSC"
fi
sha256sum "$DSC" >/out/pipewire-source.sha256
mkdir source
python3 - <<'PY'
from pathlib import Path
import os, re, shutil, tarfile
root = Path('/work')
upstream = os.environ['PWV']
archives = list(root.glob(f'pipewire_{upstream}.orig.tar.*'))
assert len(archives) == 1
archive = archives[0]
unpack = root / 'upstream'
unpack.mkdir()
with tarfile.open(archive) as stream:
    stream.extractall(unpack, filter='data')
entries = list(unpack.iterdir())
assert len(entries) == 1 and entries[0].is_dir()
for entry in entries[0].iterdir():
    shutil.move(entry, root / 'source' / entry.name)
shutil.copytree('/recipe/debian', root / 'source/debian')
control = root / 'source/debian/control'
text = control.read_text()
pins = re.findall(r'libspa-0\.2-bluetooth \(= [^)]+\)', text)
named = re.findall(r'AAC codec plugin for PipeWire [0-9][0-9.]*,', text)
assert len(pins) == 1 and len(named) == 1, (pins, named)
text = text.replace(pins[0], f"libspa-0.2-bluetooth (= {os.environ['DEBV']})")
control.write_text(text.replace(named[0], f'AAC codec plugin for PipeWire {upstream},'))
shutil.copy2(archive, root / archive.name.replace('pipewire_', 'pipewire-bluez5-codec-aac_', 1))
shutil.copy2(root / f"pipewire_{os.environ['DEBV'].split(':')[-1]}.dsc",
             root / 'source/debian/upstream-source.dsc')
PY
cd source
if [ "$(dpkg-parsechangelog -S Version)" != "${CODECV:?}" ]; then
    dch --date "$SOURCE_DATE_RFC2822" --newversion "$CODECV" --distribution UNRELEASED \
        "Rebuild the AAC plugin against PipeWire $DEBV."
fi
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . "$CODECV+lc1" --toolkit /toolkit
apt-get -y --no-install-recommends build-dep /work/source
# the link and start gate of lean.debhelper runs in a bubblewrap root
apt-get -y --no-install-recommends install bubblewrap
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
useradd --create-home --uid 1000 builder
mkdir -p "${SPARKY_LC_SCRATCH:?}"
chown -R builder:builder /work
bash /run/as-build-user.sh builder env SPARKY_LC_ARCHIVE_CONFIG="${SPARKY_LC_ARCHIVE_CONFIG:?}" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" \
    ${SPARKY_LC_PREVIOUS_DIR:+SPARKY_LC_PREVIOUS_DIR="$SPARKY_LC_PREVIOUS_DIR"} \
    ${SPARKY_LC_SIBLINGS_FILE:+SPARKY_LC_SIBLINGS_FILE="$SPARKY_LC_SIBLINGS_FILE"} dpkg-buildpackage -us -uc -j4
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_*.deb
cp .sparky-lc/source.json /out/native-source.json
tar -cJf /out/native-authored-evidence.tar.xz .sparky-lc
[ ! -e /work/pipewire-siblings.txt ] || cp /work/pipewire-siblings.txt /out/
cp /work/pipewire-bluez5-codec-aac_*.dsc /work/pipewire-bluez5-codec-aac_*.tar.* \
    /work/*+lc1_*.deb /work/*+lc1_*.buildinfo /work/*+lc1_*.changes /work/*+lc1_*.sparky-build.json /out/
chown -R "$HOSTID" /out
