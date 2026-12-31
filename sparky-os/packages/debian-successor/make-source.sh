#!/bin/bash
# Sparky Stereo OS: makes the +lc1 source package of a Debian source's successor, twice, and compares the two.
# Created by Daniel Ramos (Capitain Jack) 2026/12/25
# Copyright 2026 under the GNU GPL3 License
# Every architecture is then built from this one .dsc with release/build-from-lc-dsc.sh, so the Multi-Arch: same packages carry
# the same version and changelog. No network: the source needs only Debian's files and the recipe.
# Usage: make-source.sh RECIPE SOURCE_DIR OUT
#   RECIPE      the recipe folder (source-in-container.sh says what it holds), with debian.dsc.sha256: one sha256sum line,
#               the checksum and the name of Debian's .dsc, as Debian's signed Sources index gives them
#   SOURCE_DIR  the folder with that .dsc and every file it names
#   OUT         an empty or new folder; receives the .dsc, its files and SHA256SUMS
# IMAGE (default sparky-lc-migration:20261020): dpkg-dev, devscripts, python3; SPARKY_CONTAINER_PREFIX: container names;
# SPARKY_CONTAINER_IDS: a file that gets the containers' full IDs; CPUS (default 2).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/../../repo/build-provenance.sh"
[ $# -eq 3 ] || { sed -n '/^# Usage/,/^# IMAGE/p' "$0" | sed 's/^# \?//' >&2; exit 2; }
sparky_never_root      # the containers below have the number of whoever starts this
RECIPE=$(cd "$1" && pwd) SRC=$(cd "$2" && pwd) OUT=$(mkdir -p "$3" && cd "$3" && pwd)
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 2; }
IMAGE=${IMAGE:-sparky-lc-migration:20261020}
read -r DSC_SHA256 DSC < "$RECIPE/debian.dsc.sha256"
sparky_provenance_init "$IMAGE" "$RECIPE"
for n in 1 2; do
	mkdir "$OUT/$n"
	docker run --cidfile "$OUT/$n.id" --rm --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}source-${DSC%%_*}-$n" --ulimit core=1 --cpus "${CPUS:-2}" --network none \
		--platform linux/amd64 --user "$(id -u):$(id -g)" "${SPARKY_PROV_ARGS[@]}" -e HOME=/tmp -e TZ=UTC \
		-e DSC="$DSC" -e DSC_SHA256="$DSC_SHA256" -e NAME="${DSC%%_*}" \
		-v "$OUT/$n":/work -v "$SRC":/src:ro -v "$RECIPE":/recipe:ro -v "$HERE/../..":/toolkit:ro -v "$HERE":/tools:ro "$IMAGE" bash -c '
		set -euo pipefail
		bash /tools/source-in-container.sh
		python3 /run/reproducible.py normalize-tree "$SOURCE_DATE_EPOCH" /work/lc/source
		cd /work/lc
		find . -maxdepth 1 -name "*.debian.tar.*" -delete
		find . -maxdepth 1 -name "*.dsc" -delete
		dpkg-source -b source' > "$OUT/$n.log" 2>&1 || { tail -40 "$OUT/$n.log" >&2; echo "the source step failed: $OUT/$n.log" >&2; exit 1; }
	[ -z "${SPARKY_CONTAINER_IDS:-}" ] || { cat "$OUT/$n.id"; echo; } >> "$SPARKY_CONTAINER_IDS"
	rm -rf "$OUT/$n/lc/source" "$OUT/$n/s1" "$OUT/$n.id"
	(cd "$OUT/$n/lc" && sha256sum ./*) > "$OUT/$n.sums"
done
diff "$OUT/1.sums" "$OUT/2.sums" || { echo "two runs of the same recipe gave different sources" >&2; exit 1; }
mv "$OUT"/1/lc/* "$OUT/"
rm -rf "$OUT/1" "$OUT/2"
mv "$OUT/1.sums" "$OUT/SHA256SUMS"; rm "$OUT/2.sums"
(cd "$OUT" && sha256sum -c --quiet SHA256SUMS && ls ./*.dsc)
echo "source made twice, equal: $OUT"
