#!/bin/bash
# Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT
# The Graphics page names the GPU players use (sparky-stereo-gpu-env --category players). A caller that
# copies its decoded pictures back decodes there, and on another GPU that can unless the person turned that off
# ([Decoding] OtherGpu, MEDIA_GPU_ROUTE_OTHER_GPU); a page that fails, answers nothing or names a GPU that
# is not here is said and nothing decodes on another GPU (ORDER 346a). A caller that imports decoded
# surfaces, and media_gpu_route_default, keep the graphics stack's order: the renderer draws on the GPU
# the program was started on. Needs two GPUs that decode H.264 in the container; a fake
# sparky-stereo-gpu-env stands in for the page. With AV1=1, one of them must decode AV1 and the other not.
# Usage: graphics-page.sh PATH-TO-media-gpu-route-query
set -u
QUERY=${1:?}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got '$2', expected '$3'"; fi; }
fake() { # fake HELPER-BODY: a sparky-stereo-gpu-env that answers as the page would, and notes what it was asked; it
	# names any GPU "named by the page" (--print gpu, 0.2.5), and HELPER-BODY answers which GPU players use
	mkdir -p "$T/bin"
	printf '#!/bin/sh\necho "$*" >>"%s/asked"\ncase "$*" in *"--print gpu"*) echo "named by the page"; exit 0 ;; esac\n%s\n' "$T" "$1" >"$T/bin/sparky-stereo-gpu-env"
	chmod +x "$T/bin/sparky-stereo-gpu-env"
	rm -f "$T/asked"
}
# PATH holds only the fake: a page installed in the test machine is never asked (QUERY is an absolute path)
run() { env PATH="$T/bin" XDG_CONFIG_HOME="$T/none" XDG_CONFIG_DIRS="$T/none" "$@"; }
copy() { run MEDIA_GPU_ROUTE_COPY_BACK=true "$@" "$QUERY" --decoder h264 100 8 1920x1080 copy | sed -n 's/^result=hardware .* gpu=//p'; }
import() { run "$@" "$QUERY" --decoder h264 100 8 1920x1080 import | sed -n 's/^result=hardware .* gpu=//p'; }
copydev() { run MEDIA_GPU_ROUTE_COPY_BACK=true "$@" "$QUERY" --decoder h264 100 8 1920x1080 copy | sed -n 's/^result=hardware .* device=\([^ ]*\) .*/\1/p'; }
choice_asked() { cat "$T/asked" 2>/dev/null | grep -c -- '--category players --print render-node'; }
# the GPU files the query opened while it answered that are not NODE's GPU's (0.2.5: answering opens no other GPU);
# read with strace, so these cases are skipped where it is not installed
STRACE=$(command -v strace || true)
others_opened() { local node=$1 answer; shift; answer=$(run MEDIA_GPU_ROUTE_COPY_BACK=true "$STRACE" -f -qq -e trace=openat -o "$T/trace" "$@" 2>/dev/null)
	grep -q -E '^(players|result|gpus)=' <<<"$answer" || { echo "no answer"; return; }
	grep -v ENOENT "$T/trace" | grep -o -E '"/dev/(nvidia[a-z0-9-]*|dri/renderD[0-9]+)"' | tr -d '"' | sort -u | while read -r f; do
	if [ "$f" = "$node" ]; then continue; fi
	case $f in /dev/nvidia*) [ "$(vendor_of "$node")" = 10de ] && continue ;; esac
	echo "$f"; done | tr '\n' ' '; }
default() { run "$@" "$QUERY" | sed -n 's/^.* node=\([^ ]*\) .*/\1/p'; }
rm -rf "$T/bin"
caps=$(run "$QUERY" --capabilities)
echo "$caps"
nodes=$(sed -n 's/^gpu=[0-9]* .* node=\([^ ]*\) .*/\1/p' <<<"$caps")
count=$(wc -w <<<"$nodes")
if [ "$count" -lt 2 ]; then echo "SKIP: needs two GPUs"; exit 77; fi
[ -n "$STRACE" ] || echo "SKIP: no strace, the cases of the GPU files opened"
name_of() { sed -n "s|^gpu=[0-9]* .* node=$1 .* name=||p" <<<"$caps"; }
vendor_of() { sed -n "s|^gpu=[0-9]* vendor=\([0-9a-f]*\) .* node=$1 .*|\1|p" <<<"$caps"; }
copy0=$(copy)
import0=$(import)
default0=$(default)
[ -n "$copy0" ] && [ -n "$import0" ] || { echo "SKIP: no hardware H.264 decoder"; exit 77; }
check "no page: the copy caller decodes on the first GPU" "$copy0" "$(name_of "${nodes%%$'\n'*}")"
for node in $nodes; do
	fake "echo $node"
	check "page names $node: a copy caller decodes there, named as the page names it" "$(copy)" "named by the page"
	if [ "$(vendor_of "$node")" = 10de ]; then
		check "page names $node: a copy caller decodes on that GPU (NVDEC)" "$(run MEDIA_GPU_ROUTE_COPY_BACK=true "$QUERY" --decoder h264 100 8 1920x1080 copy | grep -c 'backend=cuda')" 1
	else
		check "page names $node: a copy caller decodes on that GPU" "$(copydev)" "$node"
	fi
	check "page names $node: the page was asked" "$( [ "$(choice_asked)" -ge 1 ] && echo yes)" yes
	check "page names $node: the players' query names it" "$(run "$QUERY" --players | sed -n 's/^players=\([^ ]*\) .*/\1/p')" "$node"
	if [ -n "$STRACE" ]; then
		check "page names $node: the players' query opens no GPU" "$(others_opened "" "$QUERY" --players | tr -d ' ')" ""
		check "page names $node: decoding there opens no other GPU" "$(others_opened "$node" "$QUERY" --decoder h264 100 8 1920x1080 copy)" ""
	fi
	# 0.2.7: an importing caller's renderer is on the players' GPU, so it is asked first, as a copying caller is
	check "page names $node: an importing caller decodes there, named as the page names it" "$(import)" "named by the page"
	if [ -n "$STRACE" ]; then
		check "page names $node: an importing caller opens no other GPU" "$(others_opened "$node" "$QUERY" --decoder h264 100 8 1920x1080 import)" ""
		check "page names $node: counting the GPUs opens no GPU" "$(others_opened "" "$QUERY" --gpus 0 | tr -d ' ')" ""
	fi
	check "page names $node: the default stays the graphics stack's" "$(default)" "$default0"
done
last=$(tail -1 <<<"$nodes")
unresolved() { run MEDIA_GPU_ROUTE_COPY_BACK=true "$@" "$QUERY" --decoder h264 100 8 1920x1080 copy 2>/dev/null; }
fake "echo /dev/dri/renderD999"
check "page names a GPU that is not here: said, no other GPU" "$(unresolved)" "result=unresolved"
fake "exit 4"
check "page cannot use the chosen GPU: said, no other GPU" "$(unresolved)" "result=unresolved"
fake ":"
check "page answers nothing: said, no other GPU" "$(unresolved)" "result=unresolved"
if [ "${AV1:-}" = 1 ]; then
	# AV1: the GPU that cannot decode it is named for players; another GPU that can decodes it, unless the person turned
	# Decode on another GPU off for this test; Daniel's default is on (2026-11-02); then software. Both are said.
	av1() { run MEDIA_GPU_ROUTE_COPY_BACK=true "$@" "$QUERY" --decoder av1 0 8 1920x1080 copy 2>"$T/av1-err"; }
	rm -rf "$T/bin"
	able=$(av1 | sed -n 's/^result=hardware .* gpu=//p')
	unable=
	for node in $nodes; do [ "$(name_of "$node")" = "$able" ] || unable=$node; done
	[ -n "$able" ] && [ -n "$unable" ] || { echo "SKIP: no pair of GPUs where one decodes AV1 and one not"; exit 77; }
	fake "echo $unable"
	check "AV1, the players' GPU cannot decode it: another GPU that can, by default" "$(av1 | sed -n 's/^result=hardware .* gpu=//p')" "$able"
	check "AV1, another GPU by default: said" "$(grep -c 'as Decode on another GPU allows' "$T/av1-err")" 1
	check "AV1, Decode on another GPU off: software" "$(av1 MEDIA_GPU_ROUTE_OTHER_GPU=false)" "result=software"
	check "AV1, Decode on another GPU off: said" "$(grep -c 'cannot decode this video in hardware' "$T/av1-err")" 1
fi
# Players on NVIDIA as the page launches them (0.2.11): the launch environment selects NVIDIA's Vulkan driver alone, so
# the graphics stack's list holds no other GPU, and the other GPUs come from the kernel's list. A video the NVIDIA GPU
# cannot decode opens the other GPU to ask it (0.2.10 never asked it); one it decodes opens no other GPU.
nv= other=
for node in $nodes; do if [ "$(vendor_of "$node")" = 10de ]; then nv=$node; else other=$node; fi; done
if [ -n "$nv" ] && [ -n "$other" ] && [ -n "$STRACE" ]; then
	launched=(/usr/bin/env 'VK_LOADER_DRIVERS_SELECT=*nvidia*' __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia)
	rm -rf "$T/bin"
	fake "echo $nv"
	unable=
	for video in "h264 110 10" "hevc 1 12" "vp9 2 12"; do
		if [ "$(run MEDIA_GPU_ROUTE_COPY_BACK=true MEDIA_GPU_ROUTE_OTHER_GPU=false "${launched[@]}" "$QUERY" --decoder $video 1920x1080 copy 2>/dev/null)" = result=software ]; then
			unable=$video
			break
		fi
	done
	check "players on NVIDIA as launched: a video it decodes opens no other GPU" "$(others_opened "$nv" "${launched[@]}" "$QUERY" --decoder h264 100 8 1920x1080 copy)" ""
	if [ -n "$unable" ]; then
		check "players on NVIDIA as launched: a video it cannot decode ($unable) asks $other" "$(others_opened "$nv" "${launched[@]}" "$QUERY" --decoder $unable 1920x1080 copy)" "$other "
		check "players on NVIDIA as launched: that video is answered, never unknown" "$(run MEDIA_GPU_ROUTE_COPY_BACK=true "${launched[@]}" "$QUERY" --decoder $unable 1920x1080 copy 2>/dev/null | grep -c -E '^result=(software no-gpu|hardware .*)$')" 1
	else
		echo "SKIP: no video the NVIDIA GPU here cannot decode among the cases"
	fi
fi
fake "echo $last"
check "copying back not allowed: software, and the page is not asked" "$(run MEDIA_GPU_ROUTE_COPY_BACK=false "$QUERY" --decoder h264 100 8 1920x1080 copy):$(cat "$T/asked" 2>/dev/null)" "result=software:"
# a GPU chosen at launch is more specific than the page: the page is not asked which GPU players use (it may be asked
# for the name, 0.2.5); DRI_PRIME=1 names no single GPU, so Mesa's order decides
for assignment in DRI_PRIME=1 MESA_VK_DEVICE_SELECT=1002:1638; do
	rm -rf "$T/bin"
	expected=$(copydev "$assignment")
	fake "echo $last"
	check "$assignment set at launch: the page is not asked for the GPU" "$(copydev "$assignment"):$(choice_asked)" "$expected:0"
done
rm -rf "$T/bin"
check "every GPU is counted" "$(run "$QUERY" --gpus 0)" "gpus=$count"
check "the GPUs of one vendor are counted" "$(run "$QUERY" --gpus "$(vendor_of "$last")" | sed -n 's/^gpus=//p')" "$(grep -c "vendor=$(vendor_of "$last") " <<<"$caps")"
check "no GPU of an absent vendor" "$(run "$QUERY" --gpus ffff)" "gpus=0"
echo "graphics-page: $pass passed, $fail failed"
[ "$fail" = 0 ]
