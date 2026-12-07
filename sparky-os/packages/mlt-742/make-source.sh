#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/07. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS: MLT 7.42.0-1+stereo3d1+lc1 (queue row 1121), the edition's MLT rebased onto Debian testing's 7.42.0-1.
# Debian testing replaced libsox-ng3 with libsox-ng5 and rebuilt its mlt 7.42.0-1 (7.42.0-1+b1), so the published
# 7.40.0-1+stereo3d13+lc1 could no longer be installed. The source is Debian's mlt_7.42.0-1 (source.sha256), the edition's
# packaging changes over it (edition-debian.patch: the edition's build dependencies, libmlt7's Depends, the Perl and Ruby
# bindings of +stereo3d6), the published series rebased onto 7.42.0 (patches/: every patch of +stereo3d13 but 0001, which
# upstream's 06c4785f carries in 7.42.0), and the published changelog's edition entries kept under Debian's 7.42.0-1 entry.
# Usage: make-source.sh DEBIAN_SOURCE_DIR PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   DEBIAN_SOURCE_DIR: Debian's mlt_7.42.0-1.dsc, its debian.tar.xz and mlt_7.42.0.orig.tar.gz (source.sha256 names them)
#   PUBLISHED.dsc: the published mlt_7.40.0-1+stereo3d13+lc1.dsc (checked by its sum), whose changelog entries are carried
#   IMAGE: an amd64 Debian testing image with python3, dpkg-dev and devscripts. Build the result with release/build-from-lc-dsc.sh.
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
debsrc=$(realpath "${1:?Debian mlt_7.42.0-1 source folder}")
predecessor=$(realpath "${2:?the published mlt_7.40.0-1+stereo3d13+lc1.dsc}")
output=$(realpath -m "${3:?new output directory}")
image=${4:?build image}
(cd "$debsrc" && sha256sum --check --quiet "$recipe/source.sha256")
printf '%s  %s\n' "$(cat "$recipe/predecessor.sha256")" "$predecessor" | sha256sum --check --quiet
printf '%s  %s\n' faeb2536215c158f3a1b249e5f987a4dab5a1627a37448bbb103b3e04868f3ae "${predecessor%.dsc}.debian.tar.xz" | sha256sum --check --quiet
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
name="${SPARKY_CONTAINER_PREFIX:-mlt}-mlt-742-source"
container_id=$(docker create --pull=never --ulimit core=1 --network none --cpus "${SPARKY_SOURCE_CPUS:-4}" --platform linux/amd64 \
  --name "$name" --user "$(id -u):$(id -g)" -e HOME=/tmp -e SOURCE_DATE_EPOCH="$epoch" \
  -e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
  -v "$debsrc":/debsrc:ro -v "$(dirname "$predecessor")":/predecessor:ro -e PREDECESSOR="$(basename "${predecessor%.dsc}")" \
  -v "$recipe":/recipe:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
  "$image" bash /recipe/make-source-in-container.sh)
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$debsrc/mlt_7.42.0.orig.tar.gz" "$output/"
