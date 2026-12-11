#!/bin/bash
# Check a built pipewire-bluez5-codec-aac against the PipeWire it is pinned to, without a Bluetooth device (rows 944, 935):
# the codec installs with apt beside that libspa-0.2-bluetooth, PipeWire's Bluetooth monitor loads it, a 1 kHz tone
# survives the codec's encode and decode, and the decoder refuses a buffer smaller than a frame (codec-check.c). The
# same monitor and tone checks run on PipeWire's own SBC and SBC-XQ, so nothing of the Bluetooth set goes unseen.
# With a predecessor .deb as well, apt's answer to it and the same three checks on its plugin are printed beside them.
# Usage: run.sh OUT NEW.deb [PREDECESSOR.deb]
# Environment: DMO_KEYRING (required: deb-multimedia's public keyring; the codec links deb-multimedia's libfdk-aac2, the
#   edition's FDK AAC, and only fdk-aac is taken from there, as the recipe does), DOCKER_HOST (the caller's socket),
#   PIPEWIRE_DIR (optional: a PipeWire build Debian's archive does not carry, the edition's own, as its build or stage
#   leaves it: its amd64 and all packages are offered from a local index and win by version, and its .dsc gives the codec
#   header; without it Debian testing's PipeWire is installed), NAME_PREFIX (containers and the image, default
#   aac-codec-check-), BASE (default debian:testing), CONTAINER_IDS (a file each container's id is appended to before it
#   is removed), EDITION_REPO and EDITION_KEYRING (the edition's published tree and the key its Release is signed with:
#   needed with a PipeWire built with its FFmpeg converter, +stereo3d5 and later, whose libspa-0.2-modules links the
#   edition's FFmpeg; the tree is an apt source of the preparation, below the PipeWire under test).
# Exit 0 only when every check of NEW and of SBC and SBC-XQ passes; the predecessor's rows are facts for the reader, never
# the verdict.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tree=$(cd "$here/../.." && pwd)
OUT=${1:?usage: run.sh OUT NEW.deb [PREDECESSOR.deb]}
NEW=${2:?usage: run.sh OUT NEW.deb [PREDECESSOR.deb]}
OLD=${3:-}
PREFIX=${NAME_PREFIX:-aac-codec-check-}
BASE=${BASE:-debian:testing}
DMO_KEYRING=$(realpath "${DMO_KEYRING:?the public keyring of deb-multimedia (deb-multimedia-keyring.pgp)}")
[[ $PREFIX =~ ^[a-z0-9][a-z0-9_.-]*$ ]] || { echo "NAME_PREFIX must be a plain container name prefix" >&2; exit 2; }
edition=()
if [ -n "${EDITION_REPO:-}" ]; then
	edition=(--mount "type=bind,src=$(realpath "$EDITION_REPO"),dst=/repo,readonly"
		--mount "type=bind,src=$(realpath "${EDITION_KEYRING:?the key that signs the edition tree}"),dst=/run/edition-keyring.gpg,readonly")
fi
pipewire=()
if [ -n "${PIPEWIRE_DIR:-}" ]; then
	PIPEWIRE_DIR=$(realpath "$PIPEWIRE_DIR")
	ls "$PIPEWIRE_DIR"/libspa-0.2-bluetooth_*_amd64.deb "$PIPEWIRE_DIR"/pipewire_*.dsc >/dev/null ||
		{ echo "$PIPEWIRE_DIR has no libspa-0.2-bluetooth amd64 package or no pipewire .dsc" >&2; exit 2; }
	pipewire=(--mount "type=bind,src=$PIPEWIRE_DIR,dst=/pipewire,readonly")
fi
mkdir -p "$OUT"
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 2; }
OUT=$(realpath "$OUT")
mkdir "$OUT/debs"
cp "$NEW" "$OUT/debs/new.deb"
[ -z "$OLD" ] || cp "$OLD" "$OUT/debs/old.deb"
forget() {
	[ -z "${CONTAINER_IDS:-}" ] || docker inspect -f '{{.Id}}' "$1" >>"$CONTAINER_IDS"
	docker rm "$1" >/dev/null
}
prep=${PREFIX}prep image=${PREFIX}image:1 check=${PREFIX}run
date -u +%FT%TZ >"$OUT/started.txt"
# 1. the PipeWire under test (Debian's, or PIPEWIRE_DIR's), the matching source's codec header, the check built, the
# codec installed by apt (network on)
docker run --name "$prep" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$tree/tools/https-only-apt.sh,dst=/run/https-only-apt.sh,readonly" \
	--mount "type=bind,src=$DMO_KEYRING,dst=/run/deb-multimedia-keyring.pgp,readonly" "${pipewire[@]}" "${edition[@]}" \
	--mount "type=bind,src=$here,dst=/check,readonly" --mount "type=bind,src=$OUT,dst=/out" \
	-e HOSTID="$(id -u):$(id -g)" "$BASE" bash -c '
set -euo pipefail
trap "chown -R \"\$HOSTID\" /out" EXIT
sh /run/https-only-apt.sh
export DEBIAN_FRONTEND=noninteractive
sed -i "s/^Types: deb$/Types: deb deb-src/; s/^Components: main$/Components: main contrib non-free non-free-firmware/" \
	/etc/apt/sources.list.d/debian.sources
printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /run/deb-multimedia-keyring.pgp\n" \
	>/etc/apt/sources.list.d/deb-multimedia.sources
printf "Package: *\nPin: origin www.deb-multimedia.org\nPin-Priority: 100\n\nPackage: fdk-aac libfdk-aac-dev libfdk-aac2\nPin: origin www.deb-multimedia.org\nPin-Priority: 990\n" \
	>/etc/apt/preferences.d/fdk-aac-from-deb-multimedia
if [ -d /repo/dists ]; then
	# the edition'"'"'s tree, for the FFmpeg that PipeWire'"'"'s converter links (+stereo3d5 and later), pinned as an installed
	# edition pins it (1001); deb-multimedia then at its default, as on an installed edition, since the edition'"'"'s FFmpeg
	# links deb-multimedia'"'"'s libraries (libaom3 1:3.15.3-dmo1); fdk-aac still from deb-multimedia only
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /run/edition-keyring.gpg\n" \
		>/etc/apt/sources.list.d/edition.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n\nPackage: fdk-aac libfdk-aac-dev libfdk-aac2\nPin: origin www.deb-multimedia.org\nPin-Priority: 990\n" \
		>/etc/apt/preferences.d/fdk-aac-from-deb-multimedia
fi
apt-get -q update >/out/prep-update.log 2>&1
grep -h -E "^(Date|Valid-Until):" /var/lib/apt/lists/*_dists_testing_InRelease >/out/debian-index.txt || true
if [ -d /pipewire ]; then
	# the PipeWire under test from a local index of its own packages: they sort above Debian'"'"'s, so apt takes them
	apt-get -y -q --no-install-recommends install dpkg-dev >/out/prep-pipewire.log 2>&1
	mkdir /opt/pipewire-repo
	for deb in /pipewire/*_amd64.deb /pipewire/*_all.deb; do
		case $deb in *-dbgsym_*) ;; *) ln -s "$deb" /opt/pipewire-repo/ ;; esac
	done
	(cd /opt/pipewire-repo && dpkg-scanpackages --multiversion . >Packages 2>>/out/prep-pipewire.log)
	printf "Types: deb\nURIs: file:/opt/pipewire-repo\nSuites: ./\nTrusted: yes\n" >/etc/apt/sources.list.d/pipewire-under-test.sources
	# above the edition'"'"'s pinned tree, which carries an earlier PipeWire
	[ ! -d /repo/dists ] || printf "Package: *\nPin: origin \"\"\nPin-Priority: 1002\n" >/etc/apt/preferences.d/pipewire-under-test
	apt-get -q update >>/out/prep-update.log 2>&1
fi
apt-get -y -q --no-install-recommends install pipewire libspa-0.2-bluetooth libpipewire-0.3-dev gcc libc6-dev pkgconf \
	dpkg-dev gdb >/out/prep-install.log 2>&1
version=$(dpkg-query -W -f="\${Version}" libspa-0.2-bluetooth)
mkdir /opt/src && cd /opt/src
if [ -d /pipewire ]; then
	test "$version" = "$(dpkg-deb -f /pipewire/libspa-0.2-bluetooth_*_amd64.deb Version)"
	dpkg-source -x "/pipewire/pipewire_${version#*:}.dsc" pw >/out/prep-source.log 2>&1
else
	apt-get source -q --download-only --only-source "pipewire=$version" >/out/prep-source.log 2>&1
	dpkg-source -x pipewire_*.dsc pw >>/out/prep-source.log 2>&1
fi
# the plugin is built with PipeWire'"'"'s own SPA_AUDIO_MAX_CHANNELS (meson.build); struct spa_audio_info must match it
channels=$(sed -n "s/.*-DSPA_AUDIO_MAX_CHANNELS=\([0-9]*\)u.*/\1/p" /opt/src/pw/meson.build | head -1)
cc -O1 -g -Wall -DSPA_AUDIO_MAX_CHANNELS="${channels:?}u" /check/codec-check.c -I /opt/src/pw/spa/plugins/bluez5 $(pkg-config --cflags --libs libpipewire-0.3) -lm \
	-o /opt/codec-check >/out/prep-compile.log 2>&1
rc=0; apt-get -y -q install /out/debs/new.deb >/out/install-new.log 2>&1 || rc=$?; echo "$rc" >/out/install-new.rc
if [ -e /out/debs/old.deb ]; then
	rc=0; apt-get -s -q install /out/debs/old.deb >/out/install-old.log 2>&1 || rc=$?; echo "$rc" >/out/install-old.rc
	dpkg-deb -x /out/debs/old.deb /opt/old
	cp -a /usr/lib/x86_64-linux-gnu/spa-0.2 /opt/spa-old
	cp /opt/old/usr/lib/x86_64-linux-gnu/spa-0.2/bluez5/libspa-codec-bluez5-aac.so /opt/spa-old/bluez5/
fi
dpkg-query -W pipewire libspa-0.2-bluetooth libpipewire-0.3-0t64 pipewire-bluez5-codec-aac libfdk-aac2 >/out/versions.txt 2>&1 || true
dpkg-deb -f /out/debs/new.deb Version Depends >/out/new-control.txt
[ ! -e /out/debs/old.deb ] || dpkg-deb -f /out/debs/old.deb Version Depends >/out/old-control.txt' >"$OUT/prep.console.log" 2>&1 || { forget "$prep"; echo "prepare failed: $OUT/prep.console.log" >&2; exit 2; }
docker commit "$prep" "$image" >/dev/null
forget "$prep"
# 2. the checks, offline, as the caller's user, each plugin in its own run; SBC and SBC-XQ are the installed PipeWire's
docker run --name "$check" --ulimit core=1 --cpus 4 --network none --pull=never --user "$(id -u):$(id -g)" -e HOME=/tmp \
	--mount "type=bind,src=$OUT,dst=/out" "$image" bash -c '
for which in new old; do
	if [ "$which" = old ]; then [ -d /opt/spa-old ] || continue; export SPA_PLUGIN_DIR=/opt/spa-old; fi
	PIPEWIRE_DEBUG=spa.bluez5.codecs:4 /opt/codec-check monitor >/out/$which-monitor.txt 2>&1; echo $? >/out/$which-monitor.rc
	for mode in codec bounds; do
		/opt/codec-check $mode >/out/$which-$mode.txt 2>&1; rc=$?; echo $rc >/out/$which-$mode.rc
		[ "$rc" -lt 128 ] || gdb -q -batch -ex run -ex bt --args /opt/codec-check $mode >/out/$which-$mode.gdb.txt 2>&1
	done
done
unset SPA_PLUGIN_DIR
for name in sbc sbc_xq; do
	/opt/codec-check codec $name >/out/$name-codec.txt 2>&1; rc=$?; echo $rc >/out/$name-codec.rc
	[ "$rc" -lt 128 ] || gdb -q -batch -ex run -ex bt --args /opt/codec-check codec $name >/out/$name-codec.gdb.txt 2>&1
done' >"$OUT/run.console.log" 2>&1 || true
forget "$check"
docker rmi "$image" >/dev/null
date -u +%FT%TZ >"$OUT/finished.txt"
# 3. the verdict, from the files
fail=0
row() { printf '%-6s %-8s %s\n' "$1" "$2" "$3" | tee -a "$OUT/verdict.txt"; }
[ "$(cat "$OUT/install-new.rc")" = 0 ] && row new install "PASS apt installed it beside $(grep '^libspa-0.2-bluetooth' "$OUT/versions.txt" | cut -f2)" ||
	{ row new install "FAIL apt refused it (install-new.log)"; fail=1; }
loaded() { grep -h -o "loaded media codec $2 from api.codec.bluez5.media.[a-z_-]*" "$OUT/$1-monitor.txt" | head -1; }
if [ -n "$(loaded new aac)" ]; then row new monitor "PASS PipeWire's Bluetooth monitor: $(loaded new aac)"; else row new monitor "FAIL no codec line (new-monitor.txt)"; fail=1; fi
[ "$(cat "$OUT/new-codec.rc")" = 0 ] && row new codec "PASS $(grep -c '^tone: .* ok$' "$OUT/new-codec.txt") channels carry the tone" ||
	{ row new codec "FAIL (new-codec.txt)"; fail=1; }
[ "$(cat "$OUT/new-bounds.rc")" = 0 ] && row new bounds "$(grep '^bounds: PASS' "$OUT/new-bounds.txt")" || { row new bounds "FAIL $(grep '^bounds: buffer' "$OUT/new-bounds.txt")"; fail=1; }
for name in sbc sbc_xq; do
	if [ -n "$(loaded new $name)" ]; then row $name monitor "PASS PipeWire's Bluetooth monitor: $(loaded new $name)"; else row $name monitor "FAIL no codec line (new-monitor.txt)"; fail=1; fi
	[ "$(cat "$OUT/$name-codec.rc")" = 0 ] && row $name codec "PASS $(grep -c '^tone: .* ok$' "$OUT/$name-codec.txt") channels carry the tone ($(grep -m1 '^format: ' "$OUT/$name-codec.txt"))" ||
		{ row $name codec "FAIL ($name-codec.txt)"; fail=1; }
done
if [ -n "$OLD" ]; then
	[ "$(cat "$OUT/install-old.rc")" = 0 ] && row old install "apt would install it" ||
		row old install "apt refuses it: $(grep -m1 -E 'Depends|unmet|broken' "$OUT/install-old.log" | sed 's/^ *//')"
	row old monitor "$( [ -n "$(loaded old aac)" ] && echo "loaded: $(loaded old aac)" || echo "no codec line (old-monitor.txt)")"
	row old codec "$(grep -E '^(codec|interface): ' "$OUT/old-codec.txt" | tail -1)"
	row old bounds "$(grep '^bounds: buffer' "$OUT/old-bounds.txt")"
fi
row all verdict "$([ $fail = 0 ] && echo PASS || echo FAIL)"
exit $fail
