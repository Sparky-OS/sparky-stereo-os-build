#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
# Red and green for the GStreamer adapter's format code, without a build of the package: tests/multiview-format.c and
# upstream's own src/gst/test-gstpipewireformat.c are compiled with the adapter's gstpipewireformat.c from two source
# trees, upstream's as Debian ships it (STOCK) and ours with the series applied (PATCHED).
# Expected: multiview-format red on STOCK (exit 1), green on PATCHED (exit 0); every case upstream's meson.build lists
# for its test green on both.
# Usage: format-red-green.sh STOCK PATCHED OUT
# Needs: gcc, pkgconf, libpipewire-0.3-dev, libgstreamer1.0-dev, libgstreamer-plugins-base1.0-dev (Debian's, at the
# version the trees are; the adapter is compiled from the tree, the libraries are the system's).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
stock=${1:?upstream source tree as Debian ships it} patched=${2:?the tree with our series applied} out=${3:?output folder}
mkdir -p "$out"
version=$(sed -n "s/^ *version *: *'\([0-9.]*\)'.*/\1/p" "$patched/meson.build" | head -1)
cat >"$out/config.h" <<CONF
#define PACKAGE "pipewire"
#define PACKAGE_VERSION "$version"
#define HAVE_GSTREAMER_DEVICE_PROVIDER 1
#define HAVE_GSTREAMER_DMA_DRM 1
#define HAVE_GSTREAMER_SHM_ALLOCATOR 1
CONF
flags=$(pkg-config --cflags libpipewire-0.3 gstreamer-video-1.0 gstreamer-audio-1.0 gstreamer-allocators-1.0)
libs=$(pkg-config --libs libpipewire-0.3 gstreamer-video-1.0 gstreamer-audio-1.0 gstreamer-allocators-1.0)
# upstream's cases, as its meson.build lists them (the dmabuf-list case is added there when GStreamer has DMA DRM)
mapfile -t cases < <(sed -n "/^  format_cases = \[/,/^  \]/s/^ *'\([a-z0-9-]*\)',\$/\1/p" "$patched/src/gst/meson.build")
cases+=(dmabuf-list)
[ "${#cases[@]}" -gt 1 ] || { echo "no upstream cases read from $patched/src/gst/meson.build" >&2; exit 1; }
status=0
printf 'tree\ttest\texpected\tfound\n' >"$out/rows.tsv"
for tree in stock patched; do
	src=$stock; [ "$tree" = patched ] && src=$patched
	# shellcheck disable=SC2086
	cc -O2 -Wall -I"$out" -I"$src/src/gst" $flags "$HERE/multiview-format.c" "$src/src/gst/gstpipewireformat.c" \
		-o "$out/multiview-$tree" $libs -lm
	# shellcheck disable=SC2086
	cc -O2 -Wall -I"$out" -I"$src/src/gst" $flags "$patched/src/gst/test-gstpipewireformat.c" "$src/src/gst/gstpipewireformat.c" \
		-o "$out/upstream-$tree" $libs -lm
	found=0; "$out/multiview-$tree" >"$out/multiview-$tree.txt" 2>&1 || found=$?
	expected=0; [ "$tree" = stock ] && expected=1
	printf '%s\tmultiview-format\t%s\t%s\n' "$tree" "$expected" "$found" | tee -a "$out/rows.tsv"
	[ "$found" = "$expected" ] || status=1
	for case in "${cases[@]}"; do
		found=0; G_DEBUG=fatal-criticals "$out/upstream-$tree" "$case" >>"$out/upstream-$tree.txt" 2>&1 || found=$?
		printf '%s\tgst-format-%s\t0\t%s\n' "$tree" "$case" "$found" | tee -a "$out/rows.tsv"
		[ "$found" = 0 ] || status=1
	done
done
tail -n1 "$out/multiview-stock.txt" "$out/multiview-patched.txt"
exit "$status"
