#!/bin/bash
# NetworkManager's own test of the default wired profile's name and setting (src/core/tests/test-wired-defname.c),
# built from a source tree with meson and run, inside a container.
# usage: unit-test.sh SOURCE_TREE LABEL   (settings: BUILD_IMAGE, an image with network-manager's build dependencies
# (make it with BUILD_IMAGE_FROM=BASE_IMAGE: apt-get build-dep network-manager, committed under BUILD_IMAGE);
# PREFIX, CONTAINER_IDS, DOCKER_HOST). The tree is mounted read only; the build happens in the container.
# Sparky Stereo OS, row 671.
set -euo pipefail
L=$(cd "$(dirname "$0")" && pwd)
src=$(cd "${1:?source tree}" && pwd); label=${2:?label}
PREFIX=${PREFIX:-wired-link}
: "${BUILD_IMAGE:?an image with network-manager build dependencies}"
IDS=${CONTAINER_IDS:-/dev/null}
HTTPS_ONLY_APT=${HTTPS_ONLY_APT:-$L/../../tools/https-only-apt.sh}
gone() {
	if docker inspect "$1" >/dev/null 2>&1; then
		docker inspect -f '{{.Id}}' "$1" >>"$IDS"
		docker rm -f "$1" >/dev/null
	fi
}
if ! docker image inspect "$BUILD_IMAGE" >/dev/null 2>&1; then
	: "${BUILD_IMAGE_FROM:?BUILD_IMAGE is missing: set BUILD_IMAGE_FROM to a debian:testing image to make it}"
	trap 'gone ${PREFIX}-nmbuilddeps' EXIT
	docker run --name ${PREFIX}-nmbuilddeps --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
		-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HTTPS_ONLY_APT":/run/https-only-apt.sh:ro \
		"$BUILD_IMAGE_FROM" sh -c '
set -e
sh /run/https-only-apt.sh
sed -i "s/^Types: deb$/Types: deb deb-src/" /etc/apt/sources.list.d/debian.sources
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q build-dep network-manager >/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
apt-get clean; rm -rf /var/lib/apt/lists/*'
	docker commit ${PREFIX}-nmbuilddeps "$BUILD_IMAGE" >/dev/null
	gone ${PREFIX}-nmbuilddeps
	trap - EXIT
fi
name=${PREFIX}-unittest-$label
trap 'gone $name' EXIT
gone "$name"
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --network none -v "$src":/src:ro "$BUILD_IMAGE" sh -c '
set -e
cp -a /src /var/tmp/nm && cd /var/tmp/nm
# debian/rules override_dh_auto_configure, with documentation, introspection, vapi and PPP left out (the test needs none)
meson setup b -Dtests=yes -Druntime_dir=/run -Dppp=false -Ddhcpcd=no -Dudev_dir=/usr/lib/udev \
  -Ddbus_conf_dir=/usr/share/dbus-1/system.d -Dcrypto=gnutls -Dsession_tracking=systemd -Dsuspend_resume=systemd \
  -Dmodem_manager=true -Dnmtui=true -Dnmcli=true -Dselinux=true -Dsystemd_journal=true -Dlibaudit=yes -Dwifi=true \
  -Diwd=true -Dpolkit=true -Dintrospection=false -Ddocs=false -Dconcheck=true -Dteamdctl=true -Dbluez5_dun=true \
  -Dvapi=false -Difupdown=true -Difcfg_rh=false -Dnm_cloud_setup=false -Dmodify_system=false -Dovs=true -Dqt=false \
  -Debpf=false -Dclat=true -Dbpf-compiler=gcc -Dnbft=false -Dofono=true -Dman=false >/var/tmp/setup.log 2>&1 || { tail -30 /var/tmp/setup.log; exit 1; }
ninja -C b -j4 src/core/tests/test-wired-defname >/var/tmp/build.log 2>&1 || { tail -40 /var/tmp/build.log; exit 1; }
echo "built: $(date -u +%FT%TZ)"
set +e
b/src/core/tests/test-wired-defname --tap 2>&1
rc=$?
echo "test-wired-defname exit $rc"
exit $rc'
