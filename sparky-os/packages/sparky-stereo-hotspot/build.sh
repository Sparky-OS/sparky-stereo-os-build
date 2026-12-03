#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/30
# Copyright 2026 under the GNU GPL3 License
# Builds sparky-stereo-hotspot (row 1016): the hotspot that comes up where devices can join it, shares the internet and
# tells the person when it cannot. The core is Zig (cgm-zig, Daniel's Zig; ZIG names it, `zig` by default), built twice
# from the same source: the command and pkexec's restricted entry. Messages are the package's Sparky language files,
# built into journal catalogs by the problems engine, which also renders them. Needs zig, libsystemd-dev,
# sparky-stereo-problems (its library and header), dpkg-dev and python3.
# Last update 2026/12/01
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPRO="$HERE/../../repo/reproducible.py"
OUT=${OUT:?Set OUT to the workspace output directory}
ZIG=${ZIG:-zig}
PACKAGE=sparky-stereo-hotspot
VERSION=$(sed -n '2s/^  Version \([^ ]*\) .*/\1/p' "$HERE/CHANGELOG")
MULTIARCH=x86_64-linux-gnu
SSP=/usr/lib/$MULTIARCH/sparky-stereo-problems
[ -f "$SSP/libsparky-stereo-problems.so" ] || { echo "sparky-stereo-problems (its library in $SSP) is needed to build" >&2; exit 1; }
mkdir -p "$OUT"
WORK=$(mktemp -d "$OUT/.hotspot.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
D=$WORK/$PACKAGE
mkdir -p "$WORK/bin" "$D/usr/bin" "$D/usr/libexec/$PACKAGE" "$D/usr/lib/NetworkManager/dispatcher.d" \
	"$D/usr/lib/systemd/system" "$D/usr/lib/systemd/catalog" "$D/usr/lib/tmpfiles.d" "$D/usr/share/polkit-1/actions" \
	"$D/usr/share/doc/$PACKAGE"
JOBS=${JOBS:-4}
# the channel rule's own tests first: a build whose rule fails its measured cases is not made
(cd "$HERE/src" && "$ZIG" test rule.zig -j"$JOBS") 2>&1 | grep -v '^info: threads'
# -mcpu=baseline, as the problems engine: an older processor must run what a newer one built (ORDER 658);
# an explicit target, so Zig links its own glibc startup files and the program is the same whatever the build image
# holds (a native target took libc6-dev's when it was installed: .init and .fini and another ABI tag, 320 bytes apart)
for entry in main:$PACKAGE pkexec-hotspot:pkexec-hotspot; do
	(cd "$HERE/src" && "$ZIG" build-exe "${entry%%:*}.zig" -lc -lsystemd -L"$SSP" -lsparky-stereo-problems -rpath "$SSP" \
		-target x86_64-linux-gnu.2.36 -L/usr/lib/$MULTIARCH -O ReleaseSafe -mcpu=baseline -j"$JOBS" --name "${entry#*:}" \
		-femit-bin="$WORK/bin/${entry#*:}") 2>&1 | grep -v '^info: threads' || :
	[ -x "$WORK/bin/${entry#*:}" ] || { echo "the Zig build of ${entry%%:*}.zig failed" >&2; exit 1; }
done
python3 "$HERE/../../repo/cpu-baseline.py" "$WORK/bin/$PACKAGE" "$WORK/bin/pkexec-hotspot" >/dev/null
install -m 755 "$WORK/bin/$PACKAGE" "$D/usr/bin/$PACKAGE"
install -m 755 "$WORK/bin/pkexec-hotspot" "$D/usr/libexec/$PACKAGE/pkexec-hotspot"
strip --strip-unneeded "$D/usr/bin/$PACKAGE" "$D/usr/libexec/$PACKAGE/pkexec-hotspot"
# the messages, in the ten languages, as journal catalogs (the engine renders them in the person's language)
sparky-stereo-problems catalog $PACKAGE "$HERE/lang" "$D/usr/lib/systemd/catalog" --subject LOCAL17
install -m 755 "$HERE/dispatcher/90-sparky-stereo-hotspot" "$D/usr/lib/NetworkManager/dispatcher.d/"
install -m 644 "$HERE/systemd/sparky-stereo-hotspot@.service" "$HERE/systemd/sparky-stereo-hotspot-return@.service" "$D/usr/lib/systemd/system/"
install -D -m 644 "$HERE/systemd/NetworkManager.service.d/sparky-stereo-hotspot.conf" "$D/usr/lib/systemd/system/NetworkManager.service.d/sparky-stereo-hotspot.conf"
install -D -m 755 "$HERE/system-sleep/sparky-stereo-hotspot" "$D/usr/lib/systemd/system-sleep/sparky-stereo-hotspot"
install -m 644 "$HERE/tmpfiles/$PACKAGE.conf" "$D/usr/lib/tmpfiles.d/"
install -m 644 "$HERE/polkit/org.sparkylinux.sparkystereo.hotspot.policy" "$D/usr/share/polkit-1/actions/"
install -m 644 "$HERE/copyright" "$D/usr/share/doc/$PACKAGE/copyright"
install -m 644 "$HERE/README.md" "$D/usr/share/doc/$PACKAGE/README.md"
mkdir -p "$D/DEBIAN" "$WORK/shlibs/debian"
printf 'Source: %s\n\nPackage: %s\nArchitecture: amd64\n' "$PACKAGE" "$PACKAGE" >"$WORK/shlibs/debian/control"
# the engine's library is private (its own folder, no shlibs file): dpkg-shlibdeps is told to pass over it, and the
# package names sparky-stereo-problems itself below
SHLIBS=$(cd "$WORK/shlibs" && dpkg-shlibdeps --ignore-missing-info -l"$SSP" -O "$D/usr/bin/$PACKAGE" "$D/usr/libexec/$PACKAGE/pkexec-hotspot" 2>/dev/null | sed -n 's/^shlibs:Depends=//p')
[ -n "$SHLIBS" ] || { echo "dpkg-shlibdeps found no dependencies" >&2; exit 1; }
# NetworkManager 1.50 has the access point's channel width (nm-settings-nmcli(5), 802-11-wireless.channel-width);
# pkexec carries the start from the person's session; the engine renders and keeps the messages
DEPENDS="$SHLIBS, sparky-stereo-problems (>= 0.2.4), network-manager (>= 1.50), pkexec, systemd"
SIZE=$(du -sk --exclude=DEBIAN "$D" | cut -f1)
cat >"$D/DEBIAN/control" <<EOS
Package: $PACKAGE
Version: $VERSION
Architecture: amd64
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Installed-Size: $SIZE
Depends: $DEPENDS
Section: net
Priority: optional
Homepage: https://sparkylinux.org
Description: a hotspot that comes up where devices can join it
  The Sparky Stereo OS edition's hotspot: at each start it measures the Wi-Fi
  channels with the card itself and takes the highest one no other network
  covers, as wide as stays free; it never waits for a password window; it
  shares the computer's internet also where Docker drops forwarded traffic,
  for exactly the time it is up; it checks itself by a device joining, moves
  to the next measured channel when none can, and says plainly, in the
  person's language, when it cannot do what it is for. When NetworkManager
  restarts (its own upgrade does it) a hotspot that was up comes back by
  itself with the same choice, and says so.
EOS
cat >"$D/DEBIAN/postinst" <<'EOS'
#!/bin/sh
# postinst script
set -e
if [ "$1" = "configure" ] && [ -d /run/systemd/system ]; then
	sparky-stereo-problems run --machine sparky-stereo-hotspot tmpfiles LOCAL28 -- systemd-tmpfiles --create sparky-stereo-hotspot.conf || :
	sparky-stereo-problems run --machine sparky-stereo-hotspot systemd-reload LOCAL28 -- systemctl daemon-reload || :
	# an upgrade: the life of every hotspot that is up starts again on the new program (found on the station, 0.1.3:
	# the unit kept the old process until restarted by hand)
	if [ -n "$2" ]; then
		sparky-stereo-problems run --machine sparky-stereo-hotspot restart-lives LOCAL28 -- systemctl try-restart 'sparky-stereo-hotspot@*.service' || :
	fi
fi
exit 0
EOS
cat >"$D/DEBIAN/prerm" <<'EOS'
#!/bin/sh
# prerm script: on removal the hotspots' lives end first, so their Docker rules go while the program that removes
# them is still here
set -e
if [ "$1" = "remove" ] && [ -d /run/systemd/system ]; then
	systemctl stop 'sparky-stereo-hotspot@*.service' || echo "sparky-stereo-hotspot: a hotspot's life did not stop; its Docker rules stay until the next restart" >&2
fi
exit 0
EOS
cat >"$D/DEBIAN/postrm" <<'EOS'
#!/bin/sh
# postrm script
set -e
if [ "$1" = "remove" ]; then
	if command -v sparky-stereo-problems >/dev/null 2>&1; then sparky-stereo-problems clear --all sparky-stereo-hotspot || :; fi
	[ -d /run/systemd/system ] && systemctl daemon-reload || :
fi
if [ "$1" = "purge" ]; then
	rm -rf /run/sparky-stereo-hotspot /var/lib/sparky-stereo-hotspot
fi
exit 0
EOS
chmod 755 "$D/DEBIAN/postinst" "$D/DEBIAN/prerm" "$D/DEBIAN/postrm"
(cd "$D" && find usr -type f -print0 | sort -z | xargs -0 md5sum >DEBIAN/md5sums)

S=$WORK/$PACKAGE-$VERSION
mkdir -p "$S/debian/source"
cp -a "$HERE/." "$S/"
cat >"$S/debian/control" <<EOS
Source: $PACKAGE
Section: net
Priority: optional
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Standards-Version: 4.7.3
Build-Depends: cgm-zig, libsystemd-dev, sparky-stereo-problems (>= 0.2.4), dpkg-dev, python3, binutils
Rules-Requires-Root: no
Homepage: https://sparkylinux.org

Package: $PACKAGE
Architecture: amd64
Depends: \${shlibs:Depends}, sparky-stereo-problems (>= 0.2.4), network-manager (>= 1.50), pkexec, systemd
Description: a hotspot that comes up where devices can join it
 The edition's hotspot: the highest free channel measured at each start, no
 password window, the internet shared also past Docker's drop policy, a join
 as its own check, and a plain sentence when it cannot.
EOS
{
	printf '%s (%s) unstable; urgency=medium\n\n' "$PACKAGE" "$VERSION"
	sed -n '4,/^---/p' "$HERE/CHANGELOG" | grep -v '^---' | sed 's/^  \*/  */'
	printf '\n -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  Mon, 30 Nov 2026 20:00:00 -0300\n'
} >"$S/debian/changelog"
cp "$HERE/copyright" "$S/debian/copyright"
echo '3.0 (native)' >"$S/debian/source/format"
cat >"$S/debian/rules" <<'EOS'
#!/usr/bin/make -f
binary:
	OUT=$(CURDIR)/.. bash ./build.sh
	for deb in $(CURDIR)/../$$(dpkg-parsechangelog -S Source)*_$$(dpkg-parsechangelog -S Version)_*.deb; do dpkg-distaddfile "$${deb##*/}" net optional; done
clean:
build:
EOS
chmod +x "$S/debian/rules"
# A native package is dated by its own newest changelog entry (ORDER 421b); the tree is normalized
SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(python3 "$REPRO" changelog "$S/debian/changelog")}
export SOURCE_DATE_EPOCH
python3 "$REPRO" normalize "$SOURCE_DATE_EPOCH" "$S"
(cd "$WORK" && dpkg-source -b "$S" >/dev/null)
cp "$WORK/${PACKAGE}_${VERSION}.dsc" "$WORK/${PACKAGE}_${VERSION}.tar.xz" "$OUT/"

"$HERE/../../repo/provenance.sh" --tree "$D"
# Lean Code reads Zig with Zig's own tokenizer: the same compiler as the build (ORDER 352a)
LEAN_ZIG=${LEAN_ZIG:-$ZIG} PYTHONPATH="$HERE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.release build-tree "$D" "$OUT"
sync
