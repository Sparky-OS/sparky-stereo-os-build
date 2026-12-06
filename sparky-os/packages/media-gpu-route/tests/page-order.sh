#!/bin/bash
# Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT
# The order the Graphics page's answer gives a list of GPUs, and what it answered, without any GPU: a fake
# sparky-stereo-gpu-env answers. A page that fails, answers nothing or names a GPU that is not here is said, and the
# order is left as it was (the caller then decodes on no other GPU; ORDER 346a). PATH holds only the fake, so a page
# installed on the build machine is never asked.
# Usage: page-order.sh PATH-TO-page-order-test
set -u
TEST=${1:?}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got '$2', expected '$3'"; fi; }
fake() { mkdir -p "$T/bin"; printf '#!/bin/sh\n%s\n' "$1" >"$T/bin/sparky-stereo-gpu-env"; chmod +x "$T/bin/sparky-stereo-gpu-env"; }
run() { env PATH="$T/bin" "$@" "$TEST" /dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 2>/dev/null; }
check "no page installed: unchanged, not asked" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | not-asked"
fake "echo /dev/dri/renderD130"
check "the last named: first, the others keep their order" "$(run)" "/dev/dri/renderD130 /dev/dri/renderD128 /dev/dri/renderD129 | named"
fake "echo /dev/dri/renderD129"
check "the middle named" "$(run)" "/dev/dri/renderD129 /dev/dri/renderD128 /dev/dri/renderD130 | named"
fake "echo /dev/dri/renderD128"
check "the first named: unchanged" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | named"
fake "echo /dev/dri/renderD999"
check "a GPU that is not here: said" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | not-found /dev/dri/renderD999"
fake "echo /dev/dri/renderD130; exit 3"
check "the page fails: said with its status" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | failed 3"
fake "echo 'the chosen GPU is not here' >&2; exit 4"
check "the chosen GPU cannot be used (exit 4): said" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | failed 4"
check "the page's own words reach the program's stderr" "$(env PATH="$T/bin" "$TEST" /dev/dri/renderD128 2>&1 >/dev/null)" "the chosen GPU is not here"
fake ":"
check "the page answers nothing: said" "$(run)" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | failed 0"
check "one GPU: the page is asked too" "$(env PATH="$T/bin" "$TEST" /dev/dri/renderD128 2>/dev/null)" "/dev/dri/renderD128 | failed 0"
fake "echo /dev/dri/renderD130"
for assignment in DRI_PRIME=1 MESA_VK_DEVICE_SELECT=1002:1638 VK_LOADER_DRIVERS_SELECT='*radeon*' __NV_PRIME_RENDER_OFFLOAD=1; do
	check "$assignment set at launch: unchanged, not asked" "$(run "$assignment")" "/dev/dri/renderD128 /dev/dri/renderD129 /dev/dri/renderD130 | not-asked"
done
# media_gpu_route_players over the same list (0.2.4): the page's choice, the launch's, or nothing, said
players() { env PATH="$T/bin" PLAYERS=1 "$@" "$TEST" /dev/dri/renderD128 /dev/dri/renderD129 2>/dev/null; }
fake "echo /dev/dri/renderD129"
check "players: the page's GPU" "$(players)" "1 /dev/dri/renderD129"
check "players: a GPU chosen at launch wins, the page not asked" "$(players DRI_PRIME=1)" "1 /dev/dri/renderD128"
fake "echo /dev/dri/renderD999"
check "players: a GPU that is not here is said, none given" "$(players)" "-2  | said"
fake "exit 4"
check "players: the page fails, said, none given" "$(players)" "-2  | said"
check "players: no GPU" "$(env PATH="$T/bin" PLAYERS=1 "$TEST" 2>/dev/null)" "0 "
mkdir -p "$T/none"
check "players: no page and no launch choice, none chosen (the window system's device)" "$(env PATH="$T/none" PLAYERS=1 "$TEST" /dev/dri/renderD128 /dev/dri/renderD129 2>/dev/null)" "0 "
# 0.2.5: the GPU a launch choice names, among GPUs read from the kernel (no GPU opened); -2 sends it to the graphics
# stack's own order, -1 is no launch choice
unset DRI_PRIME MESA_VK_DEVICE_SELECT VK_LOADER_DRIVERS_SELECT __NV_PRIME_RENDER_OFFLOAD __NV_PRIME_RENDER_OFFLOAD_PROVIDER
launch() { env CARDS=1 "$@" "$TEST" 0000_0c_00_0=1002:1638 0000_01_00_0=10de:2504 2>/dev/null; }
check "launch: none" "$(launch)" "-1"
check "launch: DRI_PRIME names the second by its PCI address" "$(launch DRI_PRIME=pci-0000_01_00_0)" "1"
check "launch: Mesa's trailing ! kept apart" "$(launch DRI_PRIME=pci-0000_01_00_0!)" "1"
check "launch: DRI_PRIME names the first" "$(launch DRI_PRIME=pci-0000_0c_00_0)" "0"
check "launch: DRI_PRIME by vendor and device" "$(launch DRI_PRIME=10de:2504)" "1"
check "launch: DRI_PRIME=1 names no single GPU" "$(launch DRI_PRIME=1)" "-2"
check "launch: DRI_PRIME names a GPU not here" "$(launch DRI_PRIME=pci-0000_05_00_0)" "-2"
check "launch: NVIDIA's offload, one NVIDIA GPU" "$(launch __NV_PRIME_RENDER_OFFLOAD=1)" "1"
check "launch: the page's NVIDIA set" "$(launch __GLX_VENDOR_LIBRARY_NAME=nvidia __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only 'VK_LOADER_DRIVERS_SELECT=*nvidia*')" "1"
check "launch: the page's Mesa set" "$(launch DRI_PRIME=pci-0000_0c_00_0 'VK_LOADER_DRIVERS_SELECT=*radeon*')" "0"
check "launch: NVIDIA's offload to a named provider" "$(launch __NV_PRIME_RENDER_OFFLOAD=1 __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0)" "-2"
check "launch: NVIDIA's offload, two NVIDIA GPUs" "$(env CARDS=1 __NV_PRIME_RENDER_OFFLOAD=1 "$TEST" 0000_01_00_0=10de:2504 0000_02_00_0=10de:2504 2>/dev/null)" "-2"
check "launch: a Vulkan device selection" "$(launch MESA_VK_DEVICE_SELECT=1002:1638!)" "0"
check "launch: a Vulkan driver selection alone names no single GPU" "$(launch 'VK_LOADER_DRIVERS_SELECT=*nvidia*')" "-2"
echo "page-order: $pass passed, $fail failed"
[ "$fail" = 0 ]
