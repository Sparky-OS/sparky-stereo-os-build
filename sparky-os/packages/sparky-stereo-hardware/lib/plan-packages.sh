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

# The entries of the app center this plan installs (row 793; Daniel, 2026-12-17: "yes, include in our aptus, and enable auto
# install with the hardware setup"): a plan line "entry<TAB>ID<TAB>..." runs the entry's own action, the one implementation of
# the maker's verified download (Stereo APTus: the maker's current release, its signature checked, nothing pinned here), and
# the step is then read back like a package: installed, or named as failed and kept as a problem that the next run plans again.
APP_CENTER_ENTRY=/usr/lib/sparky-aptus-stereo-appcenter/actions/entry

# plan_metered: whether the connection is metered, as NetworkManager says it (Metered: 1 yes, 3 guess-yes; 2 no, 4 guess-no).
# Status 0 metered, 1 not metered, 2 it could not be told (the reason in metered_why, in the words the app center's reader uses,
# so the log says what Stereo APTus says). A fixture says it in its file "metered" (yes, no, unknown); a fixture without that file
# is read as a real computer is, so the same code runs in a test. At an unattended start NetworkManager may not have said yet
# what the connection is: wait for it, a minute at most (as the Cooling page's first step does)
# shellcheck disable=SC2034
plan_metered() {
	local value why
	metered_why=
	if [[ -n ${fixture:-} && -r $FACTS/metered ]]; then
		case $(cat "$FACTS/metered") in
			yes) return 0 ;;
			no) return 1 ;;
			*) metered_why='the fixture does not say'; return 2 ;;
		esac
	fi
	if command -v nm-online >/dev/null 2>&1; then nm-online -q -t 60 >/dev/null 2>&1 || true; fi
	if ! command -v busctl >/dev/null 2>&1; then
		metered_why='busctl is not installed'
		return 2
	fi
	if ! value=$(timeout 5 busctl --system get-property org.freedesktop.NetworkManager /org/freedesktop/NetworkManager org.freedesktop.NetworkManager Metered 2>"$WORK/metered.err"); then
		why=$(grep -v '^[[:space:]]*$' "$WORK/metered.err" 2>/dev/null | head -n 1 | cut -c1-200 || true)
		metered_why="NetworkManager did not answer: ${why:-busctl failed}"
		return 2
	fi
	case $value in
		'u 1' | 'u 3') return 0 ;;
		'u 2' | 'u 4') return 1 ;;
		'u 0') metered_why='NetworkManager does not know (unknown)' ;;
		*) metered_why="NetworkManager answered \"$value\"" ;;
	esac
	return 2
}

# plan_entry_read ID: what the entry's own action says it will download, read from the maker now, in the language of the plan
# window (window_language: the system's, as the rest of the window), into $WORK/ID-size.out (the size sentence and the
# metered notice) or, when it cannot be read, the reason into $WORK/ID-size.err; status 0 when it was read. A fixture may carry
# the answer in its file ID-size (the first line is the size sentence).
plan_entry_read() {
	local id=$1 code
	if [[ -n ${fixture:-} && -r $FACTS/$id-size ]]; then
		cp "$FACTS/$id-size" "$WORK/$id-size.out"
		return 0
	fi
	code=$(window_language)
	if [[ -x $APP_CENTER_ENTRY ]] && env LC_ALL="$code.UTF-8" LANGUAGE= timeout 90 "$APP_CENTER_ENTRY" size "$id" >"$WORK/$id-size.out" 2>"$WORK/$id-size.err"; then
		return 0
	fi
	[[ -x $APP_CENTER_ENTRY ]] || echo "$APP_CENTER_ENTRY is not installed" >"$WORK/$id-size.err"
	return 1
}

# plan_entry_readback ID: what the entry made is there (the package is installed and its command can be run)
plan_entry_readback() {
	case "$1" in
		openlogi) plan_installed openlogi && [[ -x /usr/bin/openlogi-desktop ]] ;;
		*) return 1 ;;
	esac
}

plan_apply_entry() {
	local id=$1 out status=0 last held=0 size
	case "$id" in
		openlogi) ;;
		*) err 169 "$id"; return 1 ;;
	esac
	if plan_entry_readback "$id"; then
		log "$id is already installed; nothing to do"
		sparky-stereo-problems clear sparky-stereo-hardware "plan-$id" >/dev/null 2>&1 || true
		return 0
	fi
	# Stereo APTus first: without its entry program there is nothing to read the size from and nothing to run, on a metered
	# connection too; the person removed it (Hardware Setup only recommends it), so the sentence says what to install
	if [[ ! -x $APP_CENTER_ENTRY ]]; then
		plan_problem 255 "$id"
		return 1
	fi
	# started by the menu the person saw the plan with the download's size and the metered notice and pressed Install; an
	# unattended run (a Repair of an older problem, a start no person made) downloads nothing from the maker's site on a
	# metered connection: it keeps a problem whose Repair downloads it now (--metered-ok), as the Cooling page does. When the
	# state cannot be read the run says so, in the app center's own sentence, and goes on (as the app center does)
	if [[ ${SPARKY_STEREO_HARDWARE_GUI:-} != 1 && -z ${metered_ok:-} ]]; then
		plan_metered || held=$?
		case $held in
			0) held=1 ;;
			1) held=0 ;;
			*) log "NOTE $(source "$SHARE/$(window_language)"; render_message 256 "$metered_why")"; held=0 ;;
		esac
		if ((held)); then
			# what the Repair will download, read from the maker now, or that it could not be read
			if plan_entry_read "$id"; then
				size=$(head -n 1 "$WORK/$id-size.out")
				err 250 "$size"
				plan_keep_held 250 "$id" "$size"
			else
				size=$(grep -v '^[[:space:]]*$' "$WORK/$id-size.err" 2>/dev/null | tail -n 1 | cut -c1-300 || true)
				err 257 "${size:-$APP_CENTER_ENTRY}"
				plan_keep_held 257 "$id" "${size:-$APP_CENTER_ENTRY}"
			fi
			return 1
		fi
	fi
	out=$WORK/entry-$id.out
	run "$APP_CENTER_ENTRY" "$id" install >"$out" 2>&1 || status=$?
	cat "$out"
	if ((status)); then
		# the entry's own sentence (the maker's host, the signature, apt), not the engine's closing line about the action
		last=$(grep -v -e '^[[:space:]]*$' -e '^sparky-aptus-stereo-appcenter: Changing' -e '^sparky-stereo-problems:' "$out" | tail -n 1 | cut -c1-300 || true)
		plan_problem 254 "$id" "${last:-exit $status}"
		return 1
	fi
	if ! plan_entry_readback "$id"; then
		plan_problem 172 "$id"
		return 1
	fi
	if ! sparky-stereo-problems clear sparky-stereo-hardware "plan-$id" >/dev/null; then
		err 175 "$id"
		return 1
	fi
	log "$id installed through its app center entry and read back"
}

# plan_keep_held MESSAGE ID SENTENCE: the problem of a download held on a metered connection, with its Repair (--metered-ok);
# the message names the program itself and takes the sentence (the size read from the maker, or why it could not be read)
plan_keep_held() {
	local message=$1 id=$2
	shift 2
	if ! sparky-stereo-problems keep --repair '["sparky-stereo-hardware","--auto","--metered-ok"]' \
		sparky-stereo-hardware "plan-$id" "LOCAL$message" "$@" >/dev/null; then
		err 175 "$id"
	fi
}

# The main runner owns these.
# shellcheck disable=SC2154
plan_apply_entries() {
	local kind id rest
	while IFS=$'\t' read -r kind id rest; do
		[[ $kind == entry ]] || continue
		plan_apply_entry "$id" || failed=1
	done <"$WORK/plan"
	# a kept problem of an entry that this plan no longer has is over: the program was installed from the app center's own button,
	# the device was unplugged, or a Solaar is there (the plan offers OpenLogi then, it does not install it)
	for id in openlogi; do
		grep -q $'^entry\t'"$id"$'\t' "$WORK/plan" && continue
		if sparky-stereo-problems list 2>/dev/null | grep -q "sparky-stereo-hardware.*plan-$id"; then
			if sparky-stereo-problems clear sparky-stereo-hardware "plan-$id" >/dev/null; then
				log "$id: the earlier problem is cleared, this plan no longer installs it"
			else
				err 175 "$id"
				failed=1
			fi
		fi
	done
}

# plan_entry_note ID: the plan window's sentence for an entry of the plan, with what the entry itself says it will download
# (its size read from the maker now, and the metered notice, in the person's language), or why that could not be read
plan_entry_note() {
	local id=$1 reason
	if plan_entry_read "$id"; then
		render_message 251 "$(paste -sd' ' "$WORK/$id-size.out")"
	else
		reason=$(grep -v '^[[:space:]]*$' "$WORK/$id-size.err" 2>/dev/null | tail -n 1 | cut -c1-300 || true)
		render_message 252 "${reason:-$APP_CENTER_ENTRY}"
	fi
}
