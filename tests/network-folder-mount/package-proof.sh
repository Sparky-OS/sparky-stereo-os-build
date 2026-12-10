#!/bin/bash
# Row 681: the staged kio-extras against the published set. In a throwaway container (Debian testing, the published tree
# pinned 1001, deb-multimedia): the published kio-extras with what the image already carries for the action (Dolphin,
# fuse3, pkexec, cifs-utils, nfs-common), then the stage as a second signed-free file repository with the edition's
# Origin, apt's plan for the upgrade (every Inst and Remv line), the sizes of what arrives, and the upgrade itself.
#   package-proof.sh STAGE_DIR EVIDENCE_DIR      (STAGE_DIR: the folder with the new .deb files)
set -euo pipefail
: "${DOCKER_HOST:?the lane socket}" "${LANE:?the lane folder}"
stage=$(readlink -f "${1:?stage}"); ev=$(readlink -f "${2:?evidence}")
tree=${EDITION_TREE:-/var/lib/sparky-lanes/sparky-repo-r1208a}
mkdir -p "$ev"
name=mf681-plan
docker rm -f "$name" >/dev/null 2>&1 || true
rc=0
docker run --name "$name" --pull=never --ulimit core=1 --cpus 4 --add-host repo.sparkyos.org:127.0.0.1 \
	-v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
	-v "$tree":/repo:ro -v "$stage":/stage:ro mf681-base:testing-20261123 bash -c '
set -euo pipefail
sh /run/https-only-apt.sh >/dev/null
printf "Types: deb\nURIs: file:/repo\nSuites: mashtabba\nComponents: main\nSigned-By: /repo/sparky-stereo-repo.asc\n" >/etc/apt/sources.list.d/edition.sources
printf "Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n" >/etc/apt/preferences.d/edition
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends deb-multimedia-keyring apt-utils >/dev/null
k=$(ls /usr/share/keyrings/deb-multimedia-keyring.* | head -n1)
printf "Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: %s\n" "$k" >/etc/apt/sources.list.d/multimedia.sources
apt-get update -q >/dev/null
echo "== the published set: kio-extras and what the image carries for the action"
DEBIAN_FRONTEND=noninteractive apt-get -y -q install kio-extras dolphin fuse3 pkexec cifs-utils nfs-common >/var/tmp/base.log 2>&1 || { tail -20 /var/tmp/base.log; exit 1; }
dpkg-query -W -f="\${Package} \${Version}\n" kio-extras kio-extras-data fuse3 pkexec cifs-utils nfs-common rclone 2>&1 || true
echo "== the stage as a repository with the edition Origin"
mkdir -p /var/tmp/st && cp /stage/*.deb /var/tmp/st/
cd /var/tmp/st && apt-ftparchive packages . >Packages && apt-ftparchive -o APT::FTPArchive::Release::Origin="Sparky Stereo OS" release . >Release
printf "deb [trusted=yes] file:/var/tmp/st ./\n" >/etc/apt/sources.list.d/stage.list
apt-get update -q >/dev/null
apt-cache policy kio-extras | sed -n 1,4p
echo "== apt-get -s upgrade (every Inst and Remv line)"
apt-get -s -q upgrade | grep -E "^(Inst|Remv|Conf)|newly installed|not upgraded" || true
echo "== apt-get -s dist-upgrade"
apt-get -s -q dist-upgrade | grep -E "^(Inst|Remv)|newly installed|not upgraded" || true
echo "== what arrives"
for p in rclone; do apt-cache show "$p" | grep -E "^(Package|Version|Size|Installed-Size)" | head -4; done
echo "== the upgrade"
DEBIAN_FRONTEND=noninteractive apt-get -y -q install kio-extras >/var/tmp/up.log 2>&1 || { tail -20 /var/tmp/up.log; exit 1; }
grep -E "^(Get|Setting up|Unpacking)" /var/tmp/up.log | cut -c1-120
dpkg-query -W -f="\${Package} \${Version}\n" kio-extras kio-extras-data rclone fuse3 pkexec cifs-utils nfs-common
echo "== installed files of the action"
dpkg -L kio-extras | grep -E "mount-folder|mountfolder|polkit-1" | sort
pkexec --version 2>&1 | head -1
echo "== dpkg --verify kio-extras: $(dpkg --verify kio-extras | wc -l) differences"
echo MF681-PLAN-OK' >"$ev/apt-plan.txt" 2>&1 || rc=$?
docker inspect -f '{{.Id}}' "$name" >>"$LANE/.container-ids"; docker rm "$name" >/dev/null
tail -3 "$ev/apt-plan.txt"
exit $rc
