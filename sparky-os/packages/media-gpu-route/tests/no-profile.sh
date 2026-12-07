#!/bin/bash
# SPDX-License-Identifier: MIT
# A video no hardware profile of the GPU's interface matches (an MPEG-4 Part 2 Core profile header, MPEG-1, H.264
# High 4:2:2 and AV1's Professional profile on VA-API, as FFmpeg's VA-API decoder maps profiles) is a fact of the
# computer, said once in a session with its codec, never as a driver that did not answer (0.2.11; 0.2.10 answered
# "unknown" and players said "... could not be asked what it decodes: its VA-API or NVDEC driver did not answer"). No driver is asked, so Mesa's amdgpu drm-shim stands in for the GPU: the
# kernel's list (sysfs through libdrm) holds one Renoir, which a fake sparky-stereo-gpu-env names for players.
# Skipped (77) without the shim or where a real render node is present.
# Usage: no-profile.sh QUERY [SHIM_LIBRARY]
set -u
QUERY=${1:?media-gpu-route-query}
SHIM=${2:-/usr/lib/x86_64-linux-gnu/libamdgpu_noop_drm_shim.so}
if [ ! -e "$SHIM" ] || [ -e /dev/dri/renderD128 ]; then echo "SKIP: needs Mesa's amdgpu drm-shim and no render node"; exit 77; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/bin/sh\ncase "$*" in *"--print gpu"*) echo "AMD Renoir (shim)"; exit 0 ;; esac\necho /dev/dri/renderD128\n' >"$T/bin/sparky-stereo-gpu-env"
chmod +x "$T/bin/sparky-stereo-gpu-env"
pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got '$2', expected '$3'"; fi; }
# PATH holds only the fake page: the machine's own page is never asked (QUERY is an absolute path)
q() { env -u MEDIA_GPU_ROUTE_OTHER_GPU PATH="$T/bin" XDG_CONFIG_DIRS="$T/none" XDG_CONFIG_HOME="$T/none" LANGUAGE=en \
	AMDGPU_GPU_ID=renoir LD_PRELOAD="$SHIM" MEDIA_GPU_ROUTE_COPY_BACK=true "$@" 2>"$T/err"; }
check "the shim's GPU is the players'" "$(q "$QUERY" --players | sed -n 's/^players=\([^ ]*\) .*/\1/p')" /dev/dri/renderD128
for video in "mpeg4 2:MPEG-4 Part 2" "mpeg1 0:MPEG-1" "h264 122:H.264" "av1 2:AV1"; do
	args=${video%%:*} name=${video#*:}
	check "$name ($args): software, no GPU decodes it" "$(q "$QUERY" --decoder $args 8 1920x1080 copy)" "result=software no-gpu"
	check "$name ($args): said as the fact, with the codec" "$(grep -c "No GPU of this computer can decode this $name video in hardware, so it is decoded in software." "$T/err")" 1
	check "$name ($args): no driver blamed" "$(grep -c 'did not answer' "$T/err")" 0
	check "$name ($args), an importing caller: the same" "$(q "$QUERY" --decoder $args 8 1920x1080 import)" "result=software no-gpu"
done
check "MPEG-4 Part 2 Core, Decode on another GPU off: the players' GPU cannot decode it" \
	"$(q MEDIA_GPU_ROUTE_OTHER_GPU=false "$QUERY" --decoder mpeg4 2 8 1920x1080 copy):$(grep -c 'The GPU chosen for players, AMD Renoir (shim), cannot decode this video in hardware' "$T/err")" "result=software:1"
check "MPEG-4 Part 2 Core, German" "$(q LANGUAGE=de "$QUERY" --decoder mpeg4 2 8 1920x1080 copy >/dev/null; grep -c 'MPEG-4 Part 2' "$T/err")" 1
echo "no-profile: $pass passed, $fail failed"
[ "$fail" = 0 ]
