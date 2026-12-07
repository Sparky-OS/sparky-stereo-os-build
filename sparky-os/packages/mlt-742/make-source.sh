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
  "$image" bash -c '
set -euo pipefail
cd /tmp && mkdir w && cd w
dpkg-source -x /debsrc/mlt_7.42.0-1.dsc tree > /dev/null
tar -xJOf "/predecessor/$PREDECESSOR.debian.tar.xz" debian/changelog > published.changelog
cd tree
patch -p1 -F0 --no-backup-if-mismatch < /recipe/edition-debian.patch
mkdir debian/patches
cp /recipe/patches/*.patch /recipe/patches/series debian/patches/
python3 - debian/changelog /tmp/w/published.changelog <<"CHANGELOG"
import os, re, sys
sys.path.insert(0, "/toolkit/repo")
import reproducible
debian, published = (open(p).read() for p in sys.argv[1:3])
def stanzas(text):
    return re.split(r"(?m)^(?=\S)", text)
ours = [s for s in stanzas(published) if s]
mine = [s for s in stanzas(debian) if s]
assert mine[0].startswith("mlt (7.42.0-1) "), mine[0][:40]
# the edition entries of the published source sit above Debian 7.40.0-1, and the rest is Debian history both share
cut = next(i for i, s in enumerate(ours) if s.startswith("mlt (7.40.0-1) "))
assert "".join(ours[cut:]) == "".join(mine[1:]), "the published history below 7.40.0-1 differs from Debian 7.42.0-1"
assert all("+stereo3d" in s.split("\n", 1)[0] for s in ours[:cut])
entry = ("mlt (7.42.0-1+stereo3d1) unstable; urgency=medium\n\n"
         "  * Rebase the edition series onto Debian 7.42.0-1: Debian testing replaced\n"
         "    libsox-ng3 with libsox-ng5 and rebuilt its mlt 7.42.0-1, so 7.40.0-1+stereo3d13\n"
         "    could no longer be installed (row 1121). Every patch of +stereo3d13 is kept\n"
         "    but 0001 (build the consumer against FFmpeg 8 and later), which upstream\n"
         "    carries in 7.42.0 as 06c4785f by Dan Dennedy (Fix #1280 support for FFmpeg\n"
         "    9); 0014 refreshed for upstream's new log line beside it. The edition's build\n"
         "    dependencies, libmlt7's Depends and the Perl and Ruby bindings are kept.\n\n"
         " -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  "
         + reproducible.rfc2822(os.environ["SOURCE_DATE_EPOCH"]) + "\n\n")
open(sys.argv[1], "w").write(entry + mine[0] + "".join(ours[:cut]) + "".join(mine[1:]))
CHANGELOG
test "$(dpkg-parsechangelog -S Version)" = 7.42.0-1+stereo3d1
PYTHONPATH=/toolkit python3 -m lean.debian_prepare . 7.42.0-1+stereo3d1+lc1
cd ..
python3 -c "import sys; sys.path.insert(0, \"/toolkit/repo\"); import reproducible, os, subprocess; reproducible.pack(\".\", \"tree\", int(os.environ[\"SOURCE_DATE_EPOCH\"]), stdout=subprocess.DEVNULL)"
cp mlt_7.42.0-1+stereo3d1+lc1.dsc mlt_7.42.0-1+stereo3d1+lc1.debian.tar.xz /out/
')
trap 'docker rm "$name" >/dev/null' EXIT
if [[ -n ${SPARKY_CONTAINER_IDS:-} ]]; then printf '%s\n' "$container_id" >> "$SPARKY_CONTAINER_IDS"; fi
docker start -a "$name"
test "$(docker inspect -f '{{.State.ExitCode}}' "$name")" = 0
cp "$debsrc/mlt_7.42.0.orig.tar.gz" "$output/"
