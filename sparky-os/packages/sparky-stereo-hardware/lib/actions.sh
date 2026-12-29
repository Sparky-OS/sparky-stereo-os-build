#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/03
# Copyright 2026 under the GNU GPL3 License
# Last update 2026/11/03
# Nothing here falls back to something else on its own: a step that cannot do what it is for says what failed, why and
# what to do on an ERROR line and returns non-zero, and another path (nouveau for an NVIDIA card) is only ever the
# person's own choice.

log() { printf '%s\n' "$*"; }

# The error messages are LOCAL29 to LOCAL60 of the language files, numbered, with %s for their arguments; @NOUVEAU@ stands
# for LOCAL29 (the choice of nouveau) and @BUTTON@ in it for LOCAL4 (the plan window's button), in the same language. An ID
# written ID@N puts LOCALN in the place of LOCAL29: the NVIDIA 580 path's errors name LOCAL58, since nouveau on those cards
# keeps the edition's HDMI 3D, which NVIDIA's 580 driver does not have.
# render_message ID[@N] ARG...: message ID in the strings now loaded, its arguments put in
render_message() {
	local id=$1 v text nouveau tail=29
	shift
	if [[ $id == *@* ]]; then
		tail=${id#*@}
		id=${id%@*}
	fi
	v=LOCAL$id
	text=${!v:-}
	if [[ -z $text ]]; then
		printf 'message %s: %s\n' "$id" "$*"
		return 0
	fi
	v=LOCAL$tail
	nouveau=${!v:-}
	nouveau=${nouveau//@BUTTON@/${LOCAL4:-}}
	text=${text//@NOUVEAU@/$nouveau}
	# shellcheck disable=SC2059
	printf "$text\n" "$@"
}

# The plan as the person reads it, in the plan window. The plan file stays as the planner wrote it, in English, for the log
# and the code that reads it. Each line's kind is shown as a word of the person's language (PLAN_KIND), and a line the
# planner followed with "say<TAB>KEY<TAB>FIELD<TAB>ARG..." (lib/detect.py) shows that field of its value as the key's
# message (PLAN_SAY), its arguments put in; names, identifiers and values stay as they are. The NVIDIA cards' sentence is
# made of one sentence per card, each given as "KEY|ARG|ARG". A key or kind with no message shows the planner's English.
declare -gA PLAN_KIND=([found]=125 [fact]=126 [package]=127 [action]=128 [note]=129 [partner]=130 [choice]=131 [candidate]=132
	[licence]=133 [owner]=134 [offer]=168 [entry]=253)
declare -gA PLAN_SAY=([laptop]=135 [desktop]=136 [cpu]=137 [no-cpu]=138 [firmware]=139 [nvidia]=140 [nvidia-580]=141
	[nvidia-unsupported]=142 [nvidia-cards]=143 [nvidia-reason-open]=144 [nvidia-reason-580]=145 [nvidia-reason-older]=146
	[nvidia-reason-none]=147 [no-nvidia]=148 [xbox-usb]=149 [pad]=150 [no-pad]=151 [v3-base]=152 [v3]=153 [lact]=154
	[drives]=155 [smbus]=156 [network]=157 [partner-ollama]=158 [choice-580]=159 [choice-nouveau]=160 [candidate-rig]=161
	[candidate-broadcom]=162 [owner-not]=163 [logitech]=167 [personal-tool]=176)
# plan_for_person PLAN: the plan as the window shows it
plan_for_person() {
	local -a lines fields args parts reasons
	local i line kind value next key field joined reason word
	mapfile -t lines <"$1"
	for ((i = 0; i < ${#lines[@]}; i++)); do
		line=${lines[i]}
		kind=${line%%$'\t'*}
		[[ $kind != say ]] || continue
		value=
		[[ $line != *$'\t'* ]] || value=${line#*$'\t'}
		next=${lines[i + 1]:-}
		if [[ $next == say$'\t'* ]]; then
			IFS=$'\t' read -r -a args <<<"${next#say$'\t'}"
			key=${args[0]:-} field=${args[1]:-1}
			args=("${args[@]:2}")
			if [[ -n $key && -n ${PLAN_SAY[$key]:-} && $field =~ ^[1-9][0-9]*$ ]]; then
				if [[ $key == nvidia-cards ]]; then
					reasons=()
					for reason in "${args[@]}"; do
						IFS='|' read -r -a parts <<<"$reason"
						if [[ -n ${PLAN_SAY[${parts[0]}]:-} ]]; then
							reasons+=("$(render_message "${PLAN_SAY[${parts[0]}]}" "${parts[@]:1}")")
						fi
					done
					joined=$(printf '%s; ' "${reasons[@]}")
					args=("${joined%; }")
				fi
				IFS=$'\t' read -r -a fields <<<"$value"
				fields[field - 1]=$(render_message "${PLAN_SAY[$key]}" "${args[@]}")
				value=$(IFS=$'\t'; printf '%s' "${fields[*]}")
			fi
		fi
		word=LOCAL${PLAN_KIND[$kind]:-}
		printf '%s\t%s\n' "${!word:-$kind}" "$value"
	done
}

# render_errors FILE: each error kept in FILE (its ID and arguments) in the strings now loaded, one per line
render_errors() {
	local line
	local -a parts
	[[ -s $1 ]] || return 0
	while IFS= read -r line; do
		IFS=$'\x1f' read -r -a parts <<<"$line"
		render_message "${parts[@]}"
	done <"$1"
}

# err ID ARG...: an ERROR line, in English in the output and the run's log (for support), and its ID and arguments kept in
# WORK/errors, so the end of the run shows it in the person's language
err() {
	local text
	text=$(if [[ -r ${SHARE:-}/en ]]; then source "$SHARE/en"; fi; render_message "$@")
	log "ERROR $text"
	if [[ -n ${WORK:-} && -d $WORK ]]; then
		(IFS=$'\x1f'; printf '%s\n' "$*") >>"$WORK/errors"
	fi
}

# window_language: the code of the language the window speaks (Paweł's way: the whole LANG of /etc/default/locale first, then
# the bare language; English otherwise). This is the one source of the plan window's language: its strings (load_strings), the
# notes it takes from other programs (the app center's download size) and a run's problem sentences read the same file, so a
# window never mixes two languages. The language of the person's own session is not read: this window is drawn for the
# computer, by a program run as root, and says everything in the computer's language.
window_language() {
	local locale_code
	locale_code=$(sed -nE 's/^LANG=["\x27]?([a-z]{2}_[A-Z]{2})(\.[^"\x27]*)?["\x27]?$/\1/p' "${LOCALE_FILE:-/etc/default/locale}" 2>/dev/null || true)
	case "$locale_code" in
		pl_PL) echo pl ;;
		pt_BR) echo pt_BR ;;
		zh_CN) echo zh_CN ;;
		zh_TW) echo zh_TW ;;
		fr_*) echo fr ;;
		de_*) echo de ;;
		es_*) echo es ;;
		ja_*) echo ja ;;
		ko_*) echo ko ;;
		*) echo en ;;
	esac
}

# load_strings: the window strings in the window's language (window_language), from SHARE
load_strings() {
	local code
	source "$SHARE/en"
	code=$(window_language)
	[[ $code == en ]] || source "$SHARE/$code"
}

# plan_answer CODE: what the plan window's exit code means. yad gives the number of the button pressed (0 install, 2
# install but keep nouveau, 4 ask about wl again, 6 use Broadcom's wl, 8 back to the kernel's Wi-Fi driver, 10 and 12 turn a
# known machine's correction off or on, 1 Cancel) and 252
# for a closed window; any other code is the window's own failure, never an
# answer of the person's.
plan_answer() {
	case $1 in
		0) echo edition ;;
		2) echo nouveau ;;
		4) echo wl-again ;;
		6) echo wl-swap ;;
		8) echo wl-back ;;
		10) echo known-off ;;
		12) echo known-on ;;
		1|252) echo cancel ;;
		*) echo window-failed ;;
	esac
}

# finish_run LOG FAILED: the end of a run. No errors, or the list of the run's ERROR lines (WORK/errors), and the same list in a window
# when the menu started the run (SPARKY_STEREO_HARDWARE_GUI=1 and a display), before its terminal closes. Returns the
# run's exit status: 0, or 1 with errors.
finish_run() {
	if (("$2" == 0)); then
		log 'Hardware Setup finished with no errors. Firmware and driver changes may need a reboot.'
		return 0
	fi
	log 'Hardware Setup finished with errors: these steps were not done, and nothing was put in their place:'
	[[ -s $WORK/errors ]] || err 51 "${1:-}"
	(if [[ -r ${SHARE:-}/en ]]; then source "$SHARE/en"; fi; render_errors "$WORK/errors") | sed 's/^/ERROR /'
	if [[ ${SPARKY_STEREO_HARDWARE_GUI:-} == 1 && ( -n ${DISPLAY:-} || -n ${WAYLAND_DISPLAY:-} ) ]]; then
		load_strings
		{ printf '%s\n\n' "$LOCAL6"; render_errors "$WORK/errors"; } >"$WORK/errors-window"
		yad --text-info --wrap --title="$LOCAL5" --filename="$WORK/errors-window" --width=760 --height=420 --button="$LOCAL7:0" ||
			log "NOTE the window with these errors could not be shown; they are above and in $1"
	fi
	return 1
}
run() { printf 'RUN'; printf ' %q' "$@"; printf '\n'; "$@"; }
apt_install() { run env DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-suggests install "$@"; }

setup_rig_driver() {
	local package=$1 kernel headers
	case "$package" in
		hid-tmff2-dkms|hid-fanatecff-dkms|new-lg4ff-dkms|openrazer-driver-dkms) ;;
		*) err 36 "$package"; return 1 ;;
	esac
	kernel=$(uname -r)
	if [[ ! $kernel =~ ^[a-zA-Z0-9][a-zA-Z0-9.+_-]*$ ]]; then
		err 37 "$package" "$kernel"
		return 1
	fi
	headers="linux-headers-$kernel"
	if ! apt_install --simulate "$headers" "$package"; then
		err 38 "$package" "$headers"
		return 1
	fi
	if ! apt_install "$headers" "$package"; then
		err 39 "$package"
		return 1
	fi
}

sensor_modules() {
	awk '/add this to \/etc\/modules:/ {wanted=1; next}
		wanted && /#----cut here----/ {block++; next}
		wanted && block == 1 && /^[a-zA-Z0-9_-]+$/ {print}' "$1" | sort -u
}

setup_sensors() {
	local output module normalized failed=0
	output="$WORK/sensors-detect"
	if ! run sensors-detect --auto >"$output" 2>&1; then
		cat "$output"
		err 30
		return 1
	fi
	cat "$output"
	mapfile -t modules < <(sensor_modules "$output")
	if ((${#modules[@]})); then
		mkdir -p "$ROOT/etc/modules-load.d" || return 1
		printf '%s\n' "${modules[@]}" >"$ROOT/etc/modules-load.d/sparky-stereo-sensors.conf" || return 1
		for module in "${modules[@]}"; do
			grep -Fxq "$module" "$ROOT/etc/modules-load.d/sparky-stereo-sensors.conf" || return 1
			if ! run modprobe "$module"; then failed=1; continue; fi
			normalized=${module//-/_}
			if [[ -d "$ROOT/sys/module/$normalized" ]]; then
				log "VERIFIED sensor module $module persisted and loaded"
			else
				err 31 "$module"
				failed=1
			fi
		done
	else
		log 'No additional sensor modules recommended'
	fi
	if run sensors -u >"$WORK/readings" 2>&1 && grep -Eq '_input: *-?[0-9]+([.][0-9]+)?' "$WORK/readings"; then
		cat "$WORK/readings"
		log 'VERIFIED sensors returned numeric readings'
	else
		cat "$WORK/readings"
		log 'UNVERIFIED no sensor readings; hardware may not expose supported sensors'
		((${#modules[@]} == 0)) || failed=1
	fi
	return "$failed"
}

setup_creative() {
	local firmware
	for firmware in ctefx.bin ctefx-desktop.bin ctefx-r3di.bin ctspeq.bin; do
		[[ -s "$ROOT/usr/lib/firmware/updates/$firmware" ]] || { err 32 "$firmware"; return 1; }
	done
	mkdir -p "$ROOT/etc/modprobe.d" || return 1
	printf '%s\n' 'options snd_hda_intel enable_msi=1' >"$ROOT/etc/modprobe.d/sparky-stereo-creative.conf" || return 1
	log 'Creative firmware verified; snd_hda_intel enable_msi=1 applies after reboot'
}

ppd_action_enabled() {
	awk -v wanted="$1" 'BEGIN { RS=""; FS="\n" }
		{ name=0; enabled=0; for (i=1; i<=NF; i++) {
			if ($i == "Name: " wanted) name=1
			if ($i == "Enabled: True") enabled=1
		} if (name && enabled) found=1 }
		END { exit !found }' "$2"
}

setup_amdgpu() {
	local action failed=0
	if ! run powerprofilesctl list-actions >"$WORK/power-actions"; then
		err 34 "$*"
		return 1
	fi
	for action in "$@"; do
		if ! grep -Fxq "Name: $action" "$WORK/power-actions"; then
			err 35 "$action"
			failed=1
			continue
		fi
		if ! ppd_action_enabled "$action" "$WORK/power-actions"; then
			run powerprofilesctl configure-action "$action" --enable || return 1
		fi
		run powerprofilesctl list-actions >"$WORK/power-actions" || return 1
		ppd_action_enabled "$action" "$WORK/power-actions" || { err 33 "$action"; return 1; }
		log "VERIFIED PPD action $action enabled"
	done
	return "$failed"
}

setup_nvidia_runtime_pm() {
	mkdir -p "$ROOT/etc/modprobe.d" "$ROOT/etc/udev/rules.d" || return 1
	printf '%s\n' 'options nvidia NVreg_DynamicPowerManagement=0x02' >"$ROOT/etc/modprobe.d/sparky-stereo-nvidia-runtime-pm.conf" || return 1
	cat >"$ROOT/etc/udev/rules.d/80-sparky-stereo-nvidia-runtime-pm.rules" <<'EOF' || return 1
ACTION=="bind", SUBSYSTEM=="pci", DRIVER=="nvidia", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="bind", SUBSYSTEM=="pci", DRIVER=="nvidia", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="on"
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="on"
EOF
	log 'NVIDIA laptop runtime PM configured for next driver bind/reboot; actual RTD3 support is hardware-dependent'
}

# Files of apt's sources, other than the one sparky-stereo-cuda-repo ships, that name NVIDIA's CUDA repository (outside a
# comment): a repository the person set up themselves, such as NVIDIA's own cuda-keyring.
cuda_sources_elsewhere() {
	local file own="$ROOT/etc/apt/sources.list.d/sparky-stereo-cuda.sources"
	local -a found=()
	for file in "$ROOT/etc/apt/sources.list" "$ROOT"/etc/apt/sources.list.d/*.list "$ROOT"/etc/apt/sources.list.d/*.sources; do
		[[ -f $file && $file != "$own" ]] || continue
		if sed 's/#.*//' "$file" | grep -Fq "$1"; then found+=("${file#"$ROOT"}"); fi
	done
	printf '%s\n' "${found[*]}"
}

package_installed() {
	[[ $(dpkg-query -W -f '${db:Status-Abbrev}' "$1" 2>/dev/null) == ii* ]]
}

# nvidia_version_of MODULE_VERSION [SUFFIX]: NVIDIA's driver version the edition's module is built for, the module's version
# without our suffix (stereo3d by default, sparky for the 580 module, which carries no patch) and Lean Code's +lc mark after
# it (615.71.09-2+stereo3d7+lc1 -> 615.71.09-2, 580.196.07-1+sparky1+lc1 -> 580.196.07-1), so the two cannot drift; nothing
# for a version without that suffix.
nvidia_version_of() {
	printf '%s\n' "$1" | sed -n "s/^\\(.*\\)+${2:-stereo3d}[0-9]*\\(+lc[0-9]*\\)\\{0,1\\}\$/\\1/p"
}
# programs_version NVIDIA_VERSION SUFFIX: the newest nvidia-driver the sources offer at that NVIDIA version with the edition's
# suffix; nothing when they offer none.
programs_version() {
	local version
	{ apt-cache show nvidia-driver 2>/dev/null || true; } | sed -n 's/^Version: //p' | sort -V | while read -r version; do
		if [[ $(nvidia_version_of "$version" "$2") == "$1" ]]; then printf '%s\n' "$version"; fi
	done | tail -n1
}

# purge_added PACKAGE...: what this run installed for the NVIDIA setup goes again (a removed package's conffiles, the
# CUDA source among them, would stay)
purge_added() {
	(($#)) || return 0
	if ! run dpkg --purge "$@"; then
		err 46 "$*"
		return 1
	fi
}

# An apt plan (apt-get --simulate) is read by every kind of line, never by one kind alone: a purge plan can install (on a
# machine with i386 enabled a Multi-Arch: foreign package another package still needs comes back as its i386 copy), and an
# install plan can remove. plan_removes PLAN and plan_installs PLAN print what it removes and what it installs, each as apt
# names it; an Inst line's architecture is its last word, "(VERSION ORIGIN [ARCH])", and a native name gets it added.
plan_removes() { sed -n 's/^\(Remv\|Purg\) \([^ ]*\).*/\2/p' <<<"$1" | sort -u; }
plan_installs() { awk '$1 == "Inst" {n = $2; a = $NF; gsub(/[][()]/, "", a); if (n !~ /:/) n = n ":" a; print n}' <<<"$1" | sort -u; }
# nvidia_package NAME: a package of NVIDIA's driver by its name, as the card step reads it (nvidia-card)
nvidia_package() {
	local name=${1%%:*}
	[[ $name == sparky-stereo-cuda-repo || $name =~ nvidia || $name =~ ^(libcuda|libnvcuvid|libnvoptix|libnvfbc|libnvjpeg) ]]
}

# foreign_i386: dpkg installs i386 packages beside amd64 ones on this machine (dpkg --add-architecture i386, which Steam's
# and Wine's 32-bit programs need)
foreign_i386() {
	dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386
}

# The NVIDIA driver stack's own packages, whichever stack is installed: the locks, the modules and the driver.
nvidia_stack_roots() {
	local package
	for package in sparky-stereo-nvidia-driver-lock sparky-stereo-nvidia-legacy-580xx-driver-lock nvidia-kernel-open-dkms-stereo3d nvidia-legacy-580xx-kernel-dkms nvidia-driver; do
		package_installed "$package" && printf '%s\n' "$package"
	done
	return 0
}

# nvidia_stack_closure: every installed package the NVIDIA stack's own packages need, one name per line. Of these, only what
# nothing else needs after a switch is the previous stack's leftover.
nvidia_stack_closure() {
	local -a roots
	mapfile -t roots < <(nvidia_stack_roots)
	((${#roots[@]})) || return 0
	LC_ALL=C apt-cache depends --installed --recurse --no-recommends --no-suggests --no-conflicts --no-breaks --no-replaces --no-enhances "${roots[@]}" |
		sed -n 's/^\([^ <|][^ ]*\)$/\1/p' | sort -u
}

# unneeded_packages: the packages apt would autoremove (installed as dependencies, needed by nothing now), by name; this only
# reads the plan, nothing is removed with it
unneeded_packages() {
	LC_ALL=C apt-get --simulate --purge autoremove | sed -n 's/^\(Remv\|Purg\) \([^ ]*\).*/\2/p' | sort -u
}

# remove_previous_stack_leftovers BEFORE CLOSURE: after a switch from one NVIDIA stack to the other, the previous stack's
# leftovers go: the packages that were unneeded by nothing before the switch and are needed by nothing now, among those the
# previous stack's packages needed (firmware-nvidia-gsp 615 after a switch to 580, libnvidia-egl-wayland1 after a switch back).
# Never a general autoremove (system-self-prunes, it would remove what the person installed, such as
# CUDA): a package the person installed, and every unneeded package the NVIDIA stack never needed, stay. The removal is
# simulated first and must remove exactly these and install nothing; what is removed is said.
remove_previous_stack_leftovers() {
	local before=$1 closure=$2 package plan
	local -a leftovers=() planned=()
	mapfile -t leftovers < <(comm -12 <(unneeded_packages) <(printf '%s\n' "$closure") | comm -23 - <(printf '%s\n' "$before"))
	((${#leftovers[@]})) || { log "NVIDIA: the previous driver stack left nothing behind"; return 0; }
	# (a plan apt cannot make removes nothing, so it differs and is said as one that would remove more)
	plan=$(LC_ALL=C apt-get --simulate --purge purge "${leftovers[@]}" 2>&1) || true
	mapfile -t planned < <(plan_removes "$plan")
	if [[ "${planned[*]}" != "$(printf '%s\n' "${leftovers[@]}" | sort -u | tr '\n' ' ' | sed 's/ $//')" || -n $(plan_installs "$plan") ]]; then
		grep -E '^(Inst|Remv|Purg) ' <<<"$plan" || true
		err 60 "${leftovers[*]}"
		return 1
	fi
	if ! run env DEBIAN_FRONTEND=noninteractive apt-get -y purge "${leftovers[@]}"; then
		err 59 "${leftovers[*]}"
		return 1
	fi
	log "NVIDIA: removed the previous driver stack's leftovers: ${leftovers[*]}"
}

# setup_nvidia [open|legacy-580xx]: NVIDIA's driver for the plan's NVIDIA branch. open (the default): the edition's open
# modules with HDMI 3D (Turing and newer) and NVIDIA's user space at their version; legacy-580xx: NVIDIA's 580 driver, the
# last for Maxwell, Pascal and Volta, with the edition's build of its kernel modules. Each branch has its own driver lock,
# installed first. Where dpkg has i386, NVIDIA's i386 libraries come too, at the same version, for Steam's, Wine's and 32-bit
# games' OpenGL, Vulkan and CUDA: nvidia-driver-libs:i386 and libcuda1:i386, which NVIDIA's amd64 nvidia-driver-libs and
# libcuda1 recommend (named, so they come on a downgrade or a reinstall too, when apt adds no new recommendation).
setup_nvidia() {
	local branch=${1:-open}
	local uri=developer.download.nvidia.com/compute/cuda/repos/debian13/x86_64
	local driver decoder nvidia_version userspace found_version other package switching=0 unneeded_before old_stack
	local module=nvidia-kernel-open-dkms-stereo3d suffix=stereo3d missing=40 unsuffixed=41 tail=
	local -a policy=(sparky-stereo-nvidia-driver-lock sparky-stereo-cuda-repo) added=() stale=() options=() i386=()
	if [[ $branch == legacy-580xx ]]; then
		# NVIDIA's 580 user space comes from the edition's repository, NVIDIA's own Debian 12 packages carried at the
		# module's version, under the 580 lock. Its EGL platform libraries come from NVIDIA's CUDA repository, as on the
		# 615 path: nvidia-driver-libs 580 depends on libnvidia-egl-xcb1 and libnvidia-egl-xlib1 (>= 1:1.0.1), NVIDIA's
		# epoch, which Debian's 1.0.3-1 does not have; so the branch takes sparky-stereo-cuda-repo (the repository, its
		# pins and the 615 lock it depends on, which decides nothing while the 580 lock is installed) with its lock. It
		# replaces a newer NVIDIA user space (the image's 615) by the older 580, so apt is allowed to downgrade.
		module=nvidia-legacy-580xx-kernel-dkms suffix=sparky missing=55@58 unsuffixed=56@58 tail=@58
		policy=(sparky-stereo-nvidia-legacy-580xx-driver-lock sparky-stereo-cuda-repo)
		options=(--allow-downgrades)
	else
		# The 580 lock, while installed, decides NVIDIA's packages before the 615 lock (its file sorts first): it goes, with
		# the 580 module that depends on it, before the open modules come.
		for package in sparky-stereo-nvidia-legacy-580xx-driver-lock nvidia-legacy-580xx-kernel-dkms; do
			package_installed "$package" && stale+=("$package")
		done
	fi
	# Nothing is changed when the edition's module is not there: the setup stops and says so.
	# Every version the sources offer, not only apt's candidate: the other stack's lock, while it is installed, pins this module
	# at -1 (never installed), and apt has no candidate for it until that lock is gone, which is the switch this run makes.
	if ! apt-cache show "$module" >"$WORK/nvidia-module" 2>&1 || ! grep -q '^Package:' "$WORK/nvidia-module"; then
		err "$missing" "$module"
		return 1
	fi
	found_version=$(sed -n 's/^Version: //p' "$WORK/nvidia-module" | sort -V | tail -n1)
	nvidia_version=$(nvidia_version_of "$found_version" "$suffix")
	if [[ -z $nvidia_version ]]; then
		err "$unsuffixed" "$found_version"
		return 1
	fi
	# The 615 programs are NVIDIA's own, at NVIDIA's version as it is. The edition carries NVIDIA's 580 programs with its own
	# revision, apart from their module's, so their version is read from the index.
	userspace=$nvidia_version
	if [[ $branch == legacy-580xx ]]; then
		userspace=$(programs_version "$nvidia_version" "$suffix")
		if [[ -z $userspace ]]; then
			err "$missing" "nvidia-driver $nvidia_version"
			return 1
		fi
	fi
	driver=nvidia-driver=$userspace
	decoder=libnvcuvid1=$userspace
	if foreign_i386; then
		i386=("nvidia-driver-libs:i386=$userspace" "libcuda1:i386=$userspace")
	fi
	# NVIDIA's CUDA repository comes from the edition's package sparky-stereo-cuda-repo (its source, NVIDIA's key and the
	# edition's pins: CUDA updates, NVIDIA's driver stays at the module's version, Debian's own tools stay Debian's), with
	# the driver lock it depends on. Both go in a transaction of their own, so the lock and the pins are in force before
	# apt chooses any NVIDIA package; installed together with the driver, the lock came too late for NVIDIA's user space.
	# A source the person set up for NVIDIA's URI is kept: sparky-stereo-cuda-repo then writes none of its own (a second
	# source for it with another key file stops apt) and its pins apply to the person's source, since they go by origin.
	# A switch from the other NVIDIA stack: what its packages needed and nothing needs after it is removed at the end. Recorded
	# now, while that stack is installed, and what was already unneeded is not ours to remove.
	if [[ $branch == legacy-580xx ]]; then
		package_installed sparky-stereo-nvidia-driver-lock && switching=1
	else
		package_installed sparky-stereo-nvidia-legacy-580xx-driver-lock && switching=1
	fi
	if ((switching)); then
		unneeded_before=$(unneeded_packages)
		old_stack=$(nvidia_stack_closure)
	fi
	other=$(cuda_sources_elsewhere "$uri")
	if [[ -n $other ]]; then
		log "NVIDIA's CUDA repository is already configured in $other; sparky-stereo-cuda-repo keeps that source and adds the edition's pins"
	fi
	for package in "${policy[@]}"; do
		package_installed "$package" || added+=("$package")
	done
	# On a failure below, what this run installed is purged (a removed package's conffiles, the source among them, stay).
	if ((${#added[@]})) && ! apt_install "${added[@]}"; then
		purge_added "${added[@]}" || return 1
		err "42$tail" "${added[*]}"
		return 1
	fi
	if ! run env DEBIAN_FRONTEND=noninteractive apt-get -y update; then
		purge_added "${added[@]}" || return 1
		err "43$tail"
		return 1
	fi
	# The previous branch's lock (and the 580 module that depends on it) goes. Its plan may remove only NVIDIA's packages and
	# install nothing: the new branch's lock, which the repository package's "lock | lock" also takes, came in above.
	local plan taken
	if ((${#stale[@]})); then
		plan=$(LC_ALL=C apt-get --simulate --purge purge "${stale[@]}" 2>&1) || true
		taken=$( { plan_removes "$plan" | while read -r package; do nvidia_package "$package" || printf '%s\n' "$package"; done; plan_installs "$plan"; } | paste -sd' ' -)
		if [[ -n $taken ]]; then
			grep -E '^(Inst|Remv|Purg) ' <<<"$plan" || true
			purge_added "${added[@]}" || return 1
			err "124$tail" "$taken"
			return 1
		fi
		if ! run env DEBIAN_FRONTEND=noninteractive apt-get -y purge "${stale[@]}"; then
			err 57 "${stale[*]}"
			return 1
		fi
	fi
	# The driver's plan installs what the driver needs, and may remove only NVIDIA's packages (NVIDIA's nvidia-kernel-support
	# stands in for Debian's nvidia-detect, for one); a plan that would take anything else installs nothing.
	if ! plan=$(run env DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-suggests "${options[@]}" --simulate install "$driver" "$module" "$decoder" nvidia-vaapi-driver "${i386[@]}" 2>&1); then
		printf '%s\n' "$plan"
		purge_added "${added[@]}" || return 1
		err "44$tail" "$userspace"
		return 1
	fi
	printf '%s\n' "$plan"
	taken=$(plan_removes "$plan" | while read -r package; do nvidia_package "$package" || printf '%s\n' "$package"; done | paste -sd' ' -)
	if [[ -n $taken ]]; then
		purge_added "${added[@]}" || return 1
		err "124$tail" "$taken"
		return 1
	fi
	# A download that failed leaves apt and dpkg in order (nothing was unpacked, dpkg --audit is empty) and is said as
	# that; "half done" is said only when dpkg really stopped part way.
	if ! apt_install "${options[@]}" "$driver" "$module" "$decoder" nvidia-vaapi-driver "${i386[@]}" 2>&1 | tee "$WORK/driver-install.out"; then
		if [[ -n $(dpkg --audit 2>/dev/null) ]]; then
			err 45
		elif grep -Eq '^(E: Failed to fetch|E: Unable to fetch some archives)' "$WORK/driver-install.out"; then
			err 122
		else
			err 123
		fi
		return 1
	fi
	if ((switching)) && ! remove_previous_stack_leftovers "$unneeded_before" "$old_stack"; then
		return 1
	fi
	if [[ $branch == open ]] && grep -Fxq $'action\tnvidia-runtime-pm' "$WORK/plan"; then
		setup_nvidia_runtime_pm || return 1
	fi
	((${#i386[@]} == 0)) || log "NVIDIA's i386 libraries $userspace installed, for 32-bit programs"
	if [[ $branch == legacy-580xx ]]; then
		log "NVIDIA $userspace userspace and the edition's build of NVIDIA's 580 kernel modules installed; reboot required"
	else
		log "NVIDIA $userspace userspace and edition open modules installed; reboot required"
	fi
}

# The SMBus of a desktop board, for OpenRGB's motherboard and memory lights: i2c-dev loaded now and at every boot (OpenRGB's own udev rule
# gives the seat's user the access once the module has made /dev/i2c-N).
setup_i2c_dev() {
	local modules module failed=0
	modules=$(awk -F '\t' '$1 == "fact" && $2 == "smbus-modules" {print $3}' "$1")
	[[ -n $modules ]] || modules=i2c-dev
	mkdir -p "$ROOT/etc/modules-load.d" || return 1
	{ printf '# Sparky Stereo OS: the SMBus of the board, for OpenRGB (sparky-stereo-hardware; OpenRGB'"'"'s SMBusAccess.md)\n'; tr ' ' '\n' <<<"$modules"; } >"$ROOT/etc/modules-load.d/sparky-stereo-i2c.conf" || return 1
	for module in $modules; do
		if [[ -z $ROOT ]] && ! run modprobe "$module"; then err 84 "$module" "$module"; failed=1; fi
	done
	((failed == 0)) || return 1
	log "$modules loaded and listed for every boot (/etc/modules-load.d/sparky-stereo-i2c.conf)"
}

# OpenRGB starts with the session, minimized, only on a machine that has a device it drives: the mark is a file the autostart
# entry (/etc/xdg/autostart/sparky-stereo-openrgb.desktop) looks for. A machine whose device is gone loses the mark.
setup_openrgb_session() {
	local plan=$1 mark=$ROOT/var/lib/sparky-stereo-hardware/openrgb-session
	if grep -Fxq $'action\topenrgb-session' "$plan"; then
		mkdir -p "${mark%/*}" || return 1
		: >"$mark" || return 1
		log 'OpenRGB: this machine has a device it drives, so it starts minimized with the session (a program the person started by their own autostart entry is left alone)'
	elif [[ -e $mark ]]; then
		rm -f "$mark" || return 1
		log 'OpenRGB: no device it drives is left on this machine, so it no longer starts with the session'
	fi
}
