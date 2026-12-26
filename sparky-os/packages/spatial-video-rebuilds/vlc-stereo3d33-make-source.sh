#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
# vlc 3.0.24-1+stereo3d33+lc1: the published +stereo3d32+lc1 with one changelog entry, to be built against shine 4.
# Debian testing replaced libshine3 by libshine4 (shine 4.0.1-1), so the published vlc-stereo cannot be installed on a new
# system; an installed one keeps its library. No patch is added, so the source is made by repo/lc-successor.py --in-place,
# which stops on any difference but the changelog and the Lean Code toolkit; the -build.sh and -run.sh pairs of the
# earlier numbers make the source plain again first, which only a changed patch series needs.
# Usage: vlc-stereo3d33-make-source.sh PUBLISHED.dsc NEW_OUTPUT_DIR IMAGE
#   PUBLISHED.dsc  vlc_3.0.24-1+stereo3d32+lc1.dsc (checked by its sum), the files it names beside it
# Then build it for amd64, the one architecture the edition publishes, with release/build-from-lc-dsc.sh and
#   SPARKY_LC_ARCHIVE_DIR            a folder with packages/ffmpeg-dmo/archive-sources.json as sources.json
#   SPARKY_LC_SIBLINGS_DIR           the ffmpeg-dmo +stereo3d19 libraries and their -dev packages, and
#   SPARKY_LC_INSTALL_SIBLINGS=1     while the repository still serves an FFmpeg that needs libshine3
#   SPARKY_LC_PREVIOUS_DIR           the published vlc packages
#   SPARKY_LC_PREVIOUS_SIBLINGS_DIR  libshine3 3.1.1-4, which the published packages need
set -euo pipefail
recipe=$(cd -- "$(dirname -- "$0")" && pwd)
toolkit=$(cd "$recipe/../.." && pwd)
predecessor=$(realpath "${1:?the published vlc_3.0.24-1+stereo3d32+lc1.dsc}")
output=$(realpath -m "${2:?new output directory}")
image=${3:?build image}
printf '%s  %s\n' 1a586c351785ff4d14ce5ec7d74fde545a7ea5fc58e23eb8ec49c4e1b99e434a "$predecessor" | sha256sum --check --quiet
epoch=$(python3 "$toolkit/repo/reproducible.py" epoch "$recipe")
mkdir "$output"
docker run --rm --pull=never --ulimit core=1 --network none --cpus 1 --platform linux/amd64 \
	--name "${SPARKY_CONTAINER_PREFIX:-vlc}-vlc33-source" --user "$(id -u):$(id -g)" -e HOME=/tmp -e LC_ALL=C.UTF-8 \
	-e DEBFULLNAME="Daniel Ramos (Capitain Jack)" -e DEBEMAIL=Capitain_Jack@yahoo.com \
	-v "$(dirname "$predecessor")":/predecessor:ro -v "$toolkit":/toolkit:ro -v "$output":/out \
	"$image" python3 /toolkit/repo/lc-successor.py --in-place \
	--work /tmp --source-date-epoch "$epoch" --next 3.0.24-1+stereo3d33 \
	--item "Rebuild against shine 4 (libshine4): Debian testing replaced libshine3, so vlc-stereo of +stereo3d32 could not be installed on a new system any more. No source change; VLC's shine encoder builds unchanged on shine's 3.x names." \
	"/predecessor/$(basename "$predecessor")" /out
cp "$(dirname "$predecessor")"/vlc_3.0.24.orig.tar.xz "$(dirname "$predecessor")"/vlc_3.0.24.orig.tar.xz.asc "$output/"
