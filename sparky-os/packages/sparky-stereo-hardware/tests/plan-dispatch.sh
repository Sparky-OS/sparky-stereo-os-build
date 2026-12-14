#!/bin/bash
# Check the shipped dispatch table against synthetic and retained detection facts.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
source "$here/lib/plan-packages.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

check_plan() {
	local kind name _detail
	while IFS=$'\t' read -r kind name _detail; do
		[[ $kind == package ]] || continue
		if ! plan_package_step "$name" >/dev/null; then
			printf 'No install step for %s\n' "$name" >&2
			return 1
		fi
	done
}

for FACTS in "$here"/tests/fixtures/*; do
	python3 "$here/lib/detect.py" "$FACTS" "$here/share" | check_plan
done

FACTS=$work
cp "$here/tests/fixtures/baseline-cpu/"* "$FACTS/"
printf '0\n' >"$FACTS/laptop"
printf '0000:01:00.0 VGA compatible controller [0300]: AMD [1002:67df]\n0000:02:00.0 Network controller [0280]: Intel [8086:1234]\n' >"$FACTS/lspci"
printf '00:00\n' >"$FACTS/ldso-help"
printf 'nct6798\t2\n' >"$FACTS/hwmon-fans"
printf 'firmware-test-published-database\n' >"$FACTS/firmware-packages"
awk '/^[0-9a-f]{4}:[0-9a-f]{4}/ {printf "Bus 001 Device 003: ID %s\n", $1}' "$here"/share/peripherals/*.ids >"$FACTS/lsusb"
python3 "$here/lib/detect.py" "$FACTS" "$here/share" >"$work/plan"
check_plan <"$work/plan"
for name in lact sparky-stereo-graphics-card openrgb sparky-stereo-lights sparky-stereo-cooling coolercontrold openlinkhub headsetcontrol sparky-stereo-headset firmware-test-published-database firmware-iwlwifi; do
	grep -Fx "$(printf 'package\t%s' "$name")" "$work/plan"
done
if grep -Fxq $'package\ttask-laptop' "$work/plan"; then exit 1; fi
if check_plan 2>/dev/null <<< $'package\tunknown-planned-package'; then
	echo 'The dispatch check accepted a package with no step' >&2
	exit 1
fi
