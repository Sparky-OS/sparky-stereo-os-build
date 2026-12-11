#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/11. Copyright 2026 under the GNU GPL3 License.
# Sparky Stereo OS, queue row 692: Debian testing's dreamchess 0.3.0-3 source, the base of the edition's DreamChess.
# Usage: prepare-source.sh OUT_DIR   (an empty folder; HTTPS only, from Debian's own archive)
# The three files are checked against source.sha256 (the .dsc's own Checksums-Sha256 lines name the other two, and apt
# verified the .dsc against testing's signed Sources when it was first read, 2026-12-11).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "${1:?the output folder}" && cd "$1" && pwd)
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 1; }
POOL=https://deb.debian.org/debian/pool/main/d/dreamchess
for f in dreamchess_0.3.0-3.dsc dreamchess_0.3.0-3.debian.tar.xz dreamchess_0.3.0.orig.tar.gz; do
	curl -4 --fail --silent --show-error --proto '=https' -o "$OUT/$f" "$POOL/$f"
done
(cd "$OUT" && sha256sum --check --quiet "$HERE/source.sha256")
echo "$OUT: Debian's dreamchess 0.3.0-3, checked"
