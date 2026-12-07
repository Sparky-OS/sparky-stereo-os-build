#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# run.sh IMAGE REPO_DIR NEW_DEBS OUT FILE...: red and green for libkdcraw's CR3 preview in one throwaway container of IMAGE (the
# edition's rig image or any Debian testing image): cr3-preview is built against Debian's libkdcrawqt6-dev (the archive's
# 26.04.0-1+b1), run on each FILE (red), then the edition's libkdcrawqt6-5 and -dev from NEW_DEBS are installed with dpkg and
# the same binary runs again (green). FILEs are mounted read only. Prints both exit codes; exits 0 only for red 1 and green 0.
# REPO_DIR is the edition's published tree (file:/repo in the image's sources). The container runs apt over HTTPS only.
set -euo pipefail
IMG=${1:?image}; REPO=$(cd "${2:?repo}" && pwd); NEW=$(cd "${3:?new debs}" && pwd); OUT=${4:?out}; shift 4
[ $# -gt 0 ] || { echo "no file given" >&2; exit 2; }
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
: "${HTTPS_ONLY_APT:?the https-only apt helper}"
files=(); mounts=()
for f in "$@"; do
	f=$(readlink -f "$f"); [ -f "$f" ] || { echo "not a file: $f" >&2; exit 2; }
	mounts+=(--mount "type=bind,src=$f,dst=/files/$(basename "$f"),readonly"); files+=("/files/$(basename "$f")")
done
docker run --rm --name "${NAME_PREFIX:-kdcraw-test}-cr3-$$" --pull=never --ulimit core=1 --platform linux/amd64 --cpus 4 \
	--add-host repo.sparkyos.org:127.0.0.1 \
	--mount type=bind,src=/etc/ssl/certs/ca-certificates.crt,dst=/run/host-ca.crt,readonly \
	--mount "type=bind,src=$HTTPS_ONLY_APT,dst=/run/https-only-apt.sh,readonly" \
	--mount "type=bind,src=$REPO,dst=/repo,readonly" --mount "type=bind,src=$NEW,dst=/new,readonly" \
	--mount "type=bind,src=$HERE,dst=/src,readonly" --mount "type=bind,src=$OUT,dst=/out" "${mounts[@]}" \
	"$IMG" bash -c '
set -uo pipefail; export DEBIAN_FRONTEND=noninteractive QT_QPA_PLATFORM=offscreen
trap "chown -R 1000:1000 /out" EXIT
sh /run/https-only-apt.sh > /dev/null; rm -f /etc/apt/sources.list.d/sparky-stereo.sources
apt-get update > /out/update.txt 2>&1
apt-get -y --no-install-recommends install cmake g++ make qt6-base-dev libkdcrawqt6-dev=26.04.0-1+b1 libkdcrawqt6-5=26.04.0-1+b1 > /out/install.txt 2>&1 || { tail -30 /out/install.txt; exit 3; }
cmake -S /src -B /tmp/b > /out/cmake.txt 2>&1 && cmake --build /tmp/b -j4 > /out/build.txt 2>&1 || { tail -30 /out/cmake.txt /out/build.txt; exit 3; }
dpkg-query -W -f "\${Package}\t\${Version}\n" libkdcrawqt6-5 libraw25 > /out/red-versions.tsv
setpriv --reuid=1000 --regid=1000 --clear-groups /tmp/b/cr3-preview "$@" > /out/red.txt 2>&1; red=$?
dpkg -i /new/libkdcrawqt6-5_*_amd64.deb /new/libkdcrawqt6-dev_*_amd64.deb > /out/green-install.txt 2>&1 || { tail -20 /out/green-install.txt; exit 3; }
dpkg-query -W -f "\${Package}\t\${Version}\n" libkdcrawqt6-5 libraw25 > /out/green-versions.tsv
setpriv --reuid=1000 --regid=1000 --clear-groups /tmp/b/cr3-preview "$@" > /out/green.txt 2>&1; green=$?
printf "red=%s green=%s\n" "$red" "$green" | tee /out/result.txt
[ "$red" = 1 ] && [ "$green" = 0 ]' bash "${files[@]}"
