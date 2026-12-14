#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License

# One dispatch table for the package records. A firmware name discovered by
# isenkram belongs to its group unless an explicit step already owns the name.
plan_package_step() {
	case "$1" in
		power-profiles-daemon|thermald|linux-image-sparky-stereo-v3|linux-headers-sparky-stereo-v3) echo early ;;
		firmware-atheros|firmware-iwlwifi|firmware-mediatek|firmware-realtek) echo firmware ;;
		amd64-microcode|intel-microcode) echo cpu ;;
		firmware-nvidia-graphics) echo nvidia ;;
		firmware-creative-stereo) echo creative ;;
		evdi-dkms|xpadneo-dkms|steam-devices|sparky-sim-hidraw|openrgb|i2c-tools|solaar|ratbagd|piper|liquidctl|g810-led|openrazer-daemon|coolercontrol) echo peripherals ;;
		sparky-stereo-lights|sparky-stereo-graphics-card|sparky-stereo-cooling) echo peripherals ;;
		hid-tmff2-dkms|hid-fanatecff-dkms|new-lg4ff-dkms|openrazer-driver-dkms) echo 'peripherals dkms' ;;
		lact) echo 'peripherals service lactd.service' ;;
		coolercontrold) echo 'peripherals service coolercontrold.service' ;;
		openlinkhub) echo 'peripherals service OpenLinkHub.service' ;;
		headsetcontrol) echo 'peripherals rule 70-headsets.rules' ;;
		sparky-stereo-headset) echo 'peripherals rule 72-sparky-stereo-headset-battery.rules' ;;
		*) plan_isenkram_names | grep -Fx "$1" >/dev/null && echo firmware ;;
	esac
}

plan_isenkram_names() {
	awk '{for (i = 1; i <= NF; i++) print $i}' "$FACTS/firmware-packages"
}

plan_installed() {
	[[ $(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null) == installed ]]
}

plan_has_candidate() {
	local policy
	policy=$(apt-cache policy "$1") || return 2
	awk '$1 == "Candidate:" && $2 != "(none)" { found=1 } END { exit !found }' <<<"$policy"
}

plan_problem() {
	local id=$1 pkg=$2
	shift 2
	err "$id" "$pkg" "$@"
	if ! sparky-stereo-problems keep --repair '["sparky-stereo-hardware","--auto"]' \
		sparky-stereo-hardware "plan-$pkg" "LOCAL$id" "$pkg" "$@" >/dev/null; then
		err 175 "$pkg"
	fi
	return 1
}

plan_require_candidate() {
	local status=0
	plan_installed "$1" && return 0
	plan_has_candidate "$1" || status=$?
	case $status in
		0) return 0 ;;
		1) plan_problem 170 "$1" ;;
		*) plan_problem 171 "$1" ;;
	esac
}

plan_lact_readback() {
	local package=$1 deadline=$((SECONDS + 45)) remaining output='' slot missing=''
	local -a slots
	# LACT 0.10.1 prints an index and a hardware ID ending in the PCI address.
	# Match the address to tell two cards of the same model apart.
	mapfile -t slots < <(awk -F '\t' '$1 == "fact" && $2 == "lact-pci" {print $3}' "$WORK/plan")
	# The daemon can wait 25s for PPD activation and retry GPU discovery for 15s.
	while (( (remaining = deadline - SECONDS) > 0 )); do
		if output=$(timeout "$remaining" lact cli list-gpus 2>&1); then
			printf '%s\n' "$output"
			missing=
			for slot in "${slots[@]}"; do
				if ! awk -v slot="$slot" 'tolower($2) ~ /^1002:/ {
				    n = split(tolower($2), id, "-"); if (id[n] == slot) matched=1
				} END {exit !matched}' <<<"$output"; then
					missing+=" $slot"
				fi
			done
			if ((${#slots[@]})) && [[ -z $missing ]]; then return 0; fi
			missing=${missing# }
			plan_problem 174 "$package" "${missing:-AMD}"
			return 1
		fi
		sleep 1
	done
	printf '%s\n' "$output"
	plan_problem 173 "$package" 'lact cli list-gpus'
}

plan_finish_package() {
	local pkg=$1 kind=$2 parameter=$3
	plan_installed "$pkg" || { plan_problem 172 "$pkg"; return 1; }
	case "$kind" in
		service)
			if ! run systemctl enable --now "$parameter" || ! run systemctl is-active --quiet "$parameter"; then
				run systemctl status --no-pager "$parameter" || true
				plan_problem 173 "$pkg" "$parameter"
				return 1
			fi
			if [[ $parameter == lactd.service ]]; then plan_lact_readback "$pkg" || return 1; fi ;;
		rule)
			if [[ ! -r /usr/lib/udev/rules.d/$parameter ]] || ! run udevadm control --reload-rules; then
				plan_problem 173 "$pkg" "$parameter"
				return 1
			fi ;;
	esac
	if ! sparky-stereo-problems clear sparky-stereo-hardware "plan-$pkg" >/dev/null; then
		err 175 "$pkg"
		return 1
	fi
}

plan_apply_package() {
	local pkg=$1 phase=$2 kind=$3 parameter=$4
	plan_require_candidate "$pkg" || return 1
	if [[ $phase == firmware ]] && plan_isenkram_names | grep -Fx "$pkg" >/dev/null; then
		# isenkram ran once for the whole group. Read each answer individually.
		:
	elif [[ $kind == dkms ]]; then
		setup_rig_driver "$pkg" || return 1
	elif ! apt_install --no-remove "$pkg"; then
		plan_problem 171 "$pkg"
		return 1
	fi
	plan_finish_package "$pkg" "$kind" "$parameter"
}

# The main runner owns these arrays and the run status.
# shellcheck disable=SC2154,SC2034
plan_apply_phase() {
	local wanted=$1 pkg phase kind parameter
	for pkg in "${packages[@]}"; do
		read -r phase kind parameter <<<"${package_steps[$pkg]}"
		if [[ $phase == "$wanted" ]]; then
			plan_apply_package "$pkg" "$phase" "$kind" "$parameter" || failed=1
		fi
	done
}
