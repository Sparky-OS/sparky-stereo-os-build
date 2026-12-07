#!/bin/sh
# SPDX-License-Identifier: MIT
# A video no GPU of this computer decodes is said, naming its codec, and told apart from a choice the person made
# (0.2.6): the query prints "no-gpu" after its software result; a hardware decoder that did not start is said (0.2.8,
# --not-started). QUERY is media-gpu-route-query.
# Every computer: a 14-bit H.264 video, which no GPU decodes; copying back turned off is a choice, not that fact.
# With GPUs visible and none of them decoding AV1 (AV1=1): an AV1 video; skipped (77) where a GPU decodes it.
set -u
QUERY=${1:?media-gpu-route-query}
pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got '$2', expected '$3'"; fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
q() { env -u MEDIA_GPU_ROUTE_OTHER_GPU XDG_CONFIG_DIRS=/nonexistent XDG_CONFIG_HOME=/nonexistent LANGUAGE=en "$@" 2>"$T/err"; }
check "14-bit H.264: software, no GPU decodes it" "$(q MEDIA_GPU_ROUTE_COPY_BACK=true "$QUERY" --decoder h264 100 14 1920x1080 copy)" "result=software no-gpu"
check "14-bit H.264: said, with the codec" "$(grep -c 'No GPU of this computer can decode this H.264 video in hardware' "$T/err")" 1
check "14-bit H.264, an importing caller: the same" "$(q "$QUERY" --decoder h264 100 14 1920x1080 import)" "result=software no-gpu"
check "copying back turned off: software, a choice, nothing about the computer" "$(q MEDIA_GPU_ROUTE_COPY_BACK=false "$QUERY" --decoder h264 100 14 1920x1080 copy):$(cat "$T/err")" "result=software:"
check "Polish" "$(q LANGUAGE=pl MEDIA_GPU_ROUTE_COPY_BACK=true "$QUERY" --decoder h264 100 14 1920x1080 copy >/dev/null; grep -c 'Żaden procesor graficzny tego komputera' "$T/err")" 1
# a hardware decoder that did not start (0.2.8): named, and without a name
check "not started, named" "$(q "$QUERY" --not-started 'NVIDIA GeForce RTX 3060')" "The hardware decoder chosen for this video, on NVIDIA GeForce RTX 3060, did not start, so it is decoded in software."
check "not started, no name" "$(q "$QUERY" --not-started)" "The hardware decoder chosen for this video did not start, so it is decoded in software."
check "not started, German" "$(q LANGUAGE=de "$QUERY" --not-started X | grep -c 'Hardware-Decoder auf X ist nicht gestartet')" 1
if [ "${AV1:-}" = 1 ]; then
	answer=$(q MEDIA_GPU_ROUTE_COPY_BACK=true "$QUERY" --decoder av1 0 8 1920x1080 copy)
	case $answer in
	result=hardware*) echo "SKIP: a GPU here decodes AV1 ($answer)"; [ "$fail" = 0 ] || exit 1; exit 77 ;;
	esac
	check "AV1, no GPU here decodes it: software, no GPU decodes it" "$answer" "result=software no-gpu"
	check "AV1, no GPU here decodes it: said, with the codec" "$(grep -c 'decode this AV1 video in hardware' "$T/err")" 1
fi
echo "no-gpu: $pass passed, $fail failed"
[ "$fail" = 0 ]
