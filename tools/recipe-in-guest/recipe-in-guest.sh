#!/bin/bash
# Row 1016: a per-package recipe (sparky-os/packages/NAME/build.sh that takes SOURCE_DSC, BUILD_ROOT, OUT, LEAN_TOOLKIT,
# SPARKY_LC_ARCHIVE_CONFIG and SPARKY_LC_SCRATCH, as kf6-networkmanager-qt's and network-manager's do) run in the build
# guest, for the same reason as catalogue-in-guest.sh: its Lean Code gate needs bubblewrap, which a confined container
# cannot give. The guest installs the source's build dependencies and bubblewrap, then runs the recipe as an ordinary
# user with SOURCE_DATE_EPOCH from reproducible.py epoch RECIPE_DIR and the build provenance of build-provenance.sh.
# usage: recipe-in-guest.sh RECIPE_DIR WORK SOURCE_DIR DSC
#   RECIPE_DIR: the recipe's folder in this tree; WORK: an empty folder that receives OUT (out/), the logs and
#   exit-status; SOURCE_DIR: the folder of the unmodified .dsc and the files it names; DSC: that .dsc's file name.
# Settings as catalogue-in-guest.sh: DOCKER_HOST, PREFIX, CONTAINER_IDS, SCRATCH (holding buildguest/), SPARKY_PUBLISHED_TREE
# (the signed published tree, read only, at /repo: the link gate's archive list names file:/repo),
# SPARKY_LC_ARCHIVE_DIR (mounted at /archive), SPARKY_BUILD_IMAGE, TOOLS_IMAGE; SIBLINGS_DIR (optional); EDITION_SOURCE=1
# (optional): the published tree is also the guest's apt source, pinned at 1001 as build-dh-lean-inner.sh pins it, so the build
# dependencies are the edition's own builds (its Qt, KDE Frameworks and Plasma) and not Debian's, with deb-multimedia beside it
# as there (the edition's media stack sits on it: its libheif plugin needs deb-multimedia's libx265) (row 602).
set -euo pipefail
: "${DOCKER_HOST:?the Docker socket to use}"; export DOCKER_HOST
PREFIX=${PREFIX:-recipeguest}
CONTAINER_IDS=${CONTAINER_IDS:-/dev/null}
T=$(cd "$(dirname "$0")/../.." && pwd)
S=${SCRATCH:?a scratch folder holding buildguest/}
BG=$S/buildguest
. "$T/sparky-os/repo/build-provenance.sh"
: "${SPARKY_LC_ARCHIVE_DIR:?the folder of the link gate, mounted at /archive}"
: "${SPARKY_BUILD_IMAGE:?the image the root of the build guest was made from}"
: "${SPARKY_PUBLISHED_TREE:?the signed published tree, read only, for the link gate at /repo}"
[ $# -eq 4 ] || { sed -n '/^# usage/p' "$0" >&2; exit 2; }
RECIPE=$(cd "$1" && pwd)
WORK=$(mkdir -p "$2" && cd "$2" && pwd)
SRC=$(cd "$3" && pwd)
DSC=$4
[ -f "$RECIPE/build.sh" ] || { echo "no build.sh in $RECIPE" >&2; exit 1; }
# the recipe runs from the toolkit share at its own place, so its paths into sparky-os (../../repo) hold
case $RECIPE in "$T/sparky-os/"*) RECIPE_REL=${RECIPE#"$T/sparky-os/"} ;; *) echo "$RECIPE is not under $T/sparky-os" >&2; exit 1 ;; esac
[ -f "$SRC/$DSC" ] || { echo "no $DSC in $SRC" >&2; exit 1; }
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
sparky_provenance_init "$SPARKY_BUILD_IMAGE" "$RECIPE"
IN=$S/recipeguest-in; RUN=$S/recipeguest-run
rm -rf "$IN" "$RUN"; mkdir -p "$IN" "$RUN"
printf '(no entry: a per-package recipe writes its own changelog entry)\n' >"$IN/entry"
cp "$T/sparky-os/repo/reproducible.py" "$IN/reproducible.py"
cp "$T/tools/https-only-apt.sh" "$IN/https-only-apt.sh"
cp /etc/ssl/certs/ca-certificates.crt "$IN/host-ca.crt"
{
	printf 'export %q\n' "DSC=$DSC" "RECIPE_REL=$RECIPE_REL" SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/work/link-scratch \
		"EDITION_SOURCE=${EDITION_SOURCE:-}"
	n=${#SPARKY_PROV_ARGS[@]}
	for ((i = 0; i < n; i++)); do
		[ "${SPARKY_PROV_ARGS[$i]}" = -e ] && printf 'export %q\n' "${SPARKY_PROV_ARGS[$((i + 1))]}"
	done
} >"$IN/env"
cat >"$IN/run.sh" <<'RUN'
set -euo pipefail
# standard input is the guest's serial console here: a prompt (dch's "Press RETURN to continue" for a distribution
# it does not know) would wait for ever, where a container's empty input lets it go on
exec </dev/null
export DEBIAN_FRONTEND=noninteractive
# no IPv6 route here: an IPv6 connect fails at once, so every client (the gate's fetches too) takes IPv4
sysctl -qw net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1 || true
# IPv4 only (QEMU's user networking behind Docker's bridge has no IPv6 route, and a mirror's IPv6 address hung the fetch);
# a stalled fetch ends with its log instead of an idle guest
APT="-o Acquire::ForceIPv4=true -o Acquire::http::Timeout=60 -o Acquire::https::Timeout=60 -o Acquire::Retries=3"
if [ "${EDITION_SOURCE:-}" = 1 ]; then
	cp /repo/sparky-stereo-repo.asc /usr/share/keyrings/sparky-stereo-repo.asc
	printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /usr/share/keyrings/sparky-stereo-repo.asc\n" >/etc/apt/sources.list.d/sparky-stereo.sources
	printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/sparky-stereo
	timeout 1200 apt-get $APT -y update >/work/apt-update.log 2>&1 || { tail -20 /work/apt-update.log; exit 1; }
	timeout 1200 apt-get $APT -y --no-install-recommends install deb-multimedia-keyring >>/work/apt-update.log 2>&1 || { tail -20 /work/apt-update.log; exit 1; }
	printf "deb [signed-by=/usr/share/keyrings/deb-multimedia-keyring.pgp] https://www.deb-multimedia.org forky main non-free\n" >/etc/apt/sources.list.d/multimedia.list
fi
timeout 1200 apt-get $APT -y update >/work/apt-update.log 2>&1 || { tail -20 /work/apt-update.log; exit 1; }
timeout 3600 apt-get $APT -y --no-install-recommends build-dep "/src/$DSC" >/work/build-dep.log 2>&1 || { tail -40 /work/build-dep.log; exit 1; }
# and what Lean Code's source preparation adds to every source it prepares (lean/debian_prepare.py, its fixed list),
# which dpkg-buildpackage checks on the prepared source
timeout 1200 apt-get $APT -y --no-install-recommends install bubblewrap devscripts gcc node-acorn nodejs perl python3 python3-yaml \
	>>/work/build-dep.log 2>&1
dpkg-query -W -f='${Package}\t${Version}\n' >/work/build-environment.tsv
id -u builder >/dev/null 2>&1 || useradd --create-home --uid 1000 builder
mkdir -p /work/build-root /work/out "$SPARKY_LC_SCRATCH"
SIB=
if compgen -G '/siblings/*.deb' >/dev/null; then ls /siblings/*.deb >/work/siblings.txt; SIB=/work/siblings.txt; fi
chown -R builder:builder /work
rmdir /work/build-root /work/out
runuser -u builder -- env SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" SOURCE_DSC="/src/$DSC" BUILD_ROOT=/work/build-root OUT=/work/out \
	LEAN_TOOLKIT=/toolkit SPARKY_LC_ARCHIVE_CONFIG="$SPARKY_LC_ARCHIVE_CONFIG" SPARKY_LC_SCRATCH="$SPARKY_LC_SCRATCH" \
	SPARKY_LC_SIBLINGS_FILE="$SIB" bash "/toolkit/$RECIPE_REL/build.sh" >/work/recipe.log 2>&1 || { tail -60 /work/recipe.log; exit 1; }
cp /work/build-root/*.build /work/out/build.log 2>/dev/null || cp /work/recipe.log /work/out/build.log
RUN
cp --sparse=always "$BG/root.ext4" "$RUN/root.ext4"
SIB=${SIBLINGS_DIR:-$RUN/no-siblings}; mkdir -p "$SIB"; SIB=$(cd "$SIB" && pwd)
mkdir -p "$RUN/no-prev"
kvm_gid=$(stat -c %g /dev/kvm)
name=${PREFIX}-recipeguest
docker rm -f "$name" >/dev/null 2>&1 || true
docker run -d --name "$name" --pull=never --ulimit core=1 --cpus 4 --user "$(id -u):$(id -g)" --group-add "$kvm_gid" --device /dev/kvm \
	-v "$BG":/g:ro -v "$RUN":/r -v "$IN":/in:ro -v "$WORK":/out -v "$SRC":/src:ro -v "$RUN/no-prev":/prev:ro \
	-v "$T/sparky-os":/toolkit:ro -v "$RECIPE":/tools:ro -v "$(readlink -f "$SPARKY_LC_ARCHIVE_DIR")":/archive:ro \
	-v "$(readlink -f "$SPARKY_PUBLISHED_TREE")":/repo:ro -v "$SIB":/siblings:ro \
	${TOOLS_IMAGE:?an image with qemu-system-x86} qemu-system-x86_64 -enable-kvm -cpu host -m 8192 -smp 4 -nographic -no-reboot \
	-kernel /g/vmlinuz -initrd /g/initrd.gz -append "console=ttyS0 root=/dev/vda rw panic=-1" \
	-drive file=/r/root.ext4,if=virtio,format=raw \
	-netdev user,id=n0,ipv6=off -device virtio-net-pci,netdev=n0 \
	-virtfs local,path=/in,mount_tag=in,security_model=none,readonly=on \
	-virtfs local,path=/out,mount_tag=out,security_model=none \
	-virtfs local,path=/src,mount_tag=src,security_model=none,readonly=on \
	-virtfs local,path=/prev,mount_tag=prev,security_model=none,readonly=on \
	-virtfs local,path=/toolkit,mount_tag=toolkit,security_model=none,readonly=on \
	-virtfs local,path=/tools,mount_tag=tools,security_model=none,readonly=on \
	-virtfs local,path=/archive,mount_tag=archive,security_model=none,readonly=on \
	-virtfs local,path=/repo,mount_tag=repo,security_model=none,readonly=on \
	-virtfs local,path=/siblings,mount_tag=siblings,security_model=none,readonly=on >/dev/null
t0=$(date +%s)
if ! timeout 10800 docker wait "$name" >/dev/null; then
	echo "recipe-in-guest: still running after three hours: stopping it"; docker kill "$name" >/dev/null 2>&1 || true
fi
docker logs "$name" >"$WORK/console.log" 2>&1 || true
docker inspect -f '{{.Id}}' "$name" >>"$CONTAINER_IDS"
docker rm "$name" >/dev/null
rm -f "$RUN/root.ext4"
echo "recipe-in-guest: $(($(date +%s) - t0)) s; $(grep -a BUILDGUEST-END "$WORK/console.log" | tail -n1)"
st=$(cat "$WORK/exit-status" 2>/dev/null || echo none)
[ "$st" = 0 ] || { tail -40 "$WORK/container.log" 2>/dev/null; exit 1; }
