#!/bin/bash
# Make the tools image the guest is built and run with: QEMU, e2fsprogs, busybox-static, cpio, kmod, xz-utils, zstd.
# usage: tools-image.sh   (settings: BASE_IMAGE, a debian:testing image pinned by its amd64 digest; TOOLS_IMAGE, the
# name:tag to make; PREFIX for the container name; CONTAINER_IDS, a file that collects container IDs; DOCKER_HOST)
# Sparky Stereo OS, row 671.
set -euo pipefail
L=$(cd "$(dirname "$0")" && pwd)
: "${BASE_IMAGE:?a debian:testing image pinned by its amd64 digest}"
: "${TOOLS_IMAGE:?the name:tag to make}"
PREFIX=${PREFIX:-wired-link}
IDS=${CONTAINER_IDS:-/dev/null}
HTTPS_ONLY_APT=${HTTPS_ONLY_APT:-$L/../../tools/https-only-apt.sh}
name=${PREFIX}-toolsimg
cleanup() {
	if docker inspect "$name" >/dev/null 2>&1; then
		docker inspect -f '{{.Id}}' "$name" >>"$IDS"
		docker rm -f "$name" >/dev/null
	fi
}
trap cleanup EXIT
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --platform linux/amd64 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v "$HTTPS_ONLY_APT":/run/https-only-apt.sh:ro \
	"$BASE_IMAGE" sh -c '
set -e
sh /run/https-only-apt.sh
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends qemu-system-x86 e2fsprogs busybox-static \
  cpio kmod xz-utils zstd >/var/tmp/apt.log 2>&1 || { tail -20 /var/tmp/apt.log; exit 1; }
dpkg-query -W -f="\${Package} \${Version}\n" qemu-system-x86 e2fsprogs busybox-static
apt-get clean; rm -rf /var/lib/apt/lists/*'
docker commit "$name" "$TOOLS_IMAGE" >/dev/null
docker image inspect -f '{{.Id}}' "$TOOLS_IMAGE"
