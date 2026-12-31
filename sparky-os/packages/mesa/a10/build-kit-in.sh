#!/bin/bash
# build-kit-in.sh OUT: the programs of the hardware rows, built in a container with the edition's development packages, so that
# rows.sh runs on an installed edition with no build tools. /recipe is this recipe, read-only. OUT gets a folder ready to copy.
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
set -euo pipefail
[ -e /.dockerenv ] || { echo "build-kit-in.sh runs only inside its container" >&2; exit 2; }
out=$1; mkdir -p "$out/bin"; cd "$(mktemp -d)"
xml=$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml
wayland-scanner client-header "$xml" xdg-shell-client-protocol.h
wayland-scanner private-code "$xml" xdg-shell-protocol.c
C="cc -O2 -Wall -Wextra -Werror -I. -I/recipe/tests"
$C -o "$out/bin/modifier-lists" /recipe/tools/modifier-lists.c $(pkg-config --cflags libdrm) -lvulkan -lEGL -ldrm
$C -o "$out/bin/window" /recipe/a10/window.c xdg-shell-protocol.c $(pkg-config --cflags --libs wayland-client wayland-egl egl gl x11)
$C -Wno-unused-parameter -Wno-missing-field-initializers -o "$out/bin/vk-views" /recipe/tests/vk-views.c xdg-shell-protocol.c \
  -lvulkan -lwayland-client -lxcb
$C -o "$out/bin/shot" /recipe/a10/shot.c $(pkg-config --cflags --libs libsystemd) -lpthread -lm
# a film of ten seconds, half side by side and marked so in its H.264 stream: film.h's picture, 8 bits and 4:2:0 as a disc has it,
# with so little loss that a pixel out of place is the machine's doing
$C -o film /recipe/a10/film.c; ./film > frame.rgb
ffmpeg -v error -y -f rawvideo -pix_fmt rgb24 -s 1920x1080 -r 24 -i frame.rgb -vf "loop=loop=239:size=1,scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_inp+bicubic,format=yuv420p" \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -c:v libx264 -profile:v high -qp 2 -x264-params frame-packing=3 "$out/film.mkv"
cp /recipe/a10/rows.sh /recipe/a10/judge-list.sh /recipe/a10/judge-covered.sh /recipe/a10/journal.sh /recipe/a10/LOOK.md /recipe/a10/README.md /recipe/a10/test-shot.py /recipe/a10/test-journal.sh /recipe/a10/test-lists.sh /recipe/a10/test-rows.sh "$out/"
(cd "$out" && sha256sum bin/* film.mkv ./*.sh ./*.md ./*.py > SHA256SUMS)
echo "kit in $out"
