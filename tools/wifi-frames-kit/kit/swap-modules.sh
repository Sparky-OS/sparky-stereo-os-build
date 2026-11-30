#!/bin/bash
# swap-modules.sh SET_DIR [IFACE]
# Unload the running copies of the modules a candidate set holds and load the set's own files in their place, with no
# reboot and no kernel build. SET_DIR holds the .ko files, MANIFEST (load order, one module per line) and SHA256SUMS.
# The shipped modules stay on disk untouched; restore-modules.sh unloads the set and loads them again.
# Bluetooth (btusb, btmtk) is not in any set and is never touched.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

set_dir=$(cd -- "${1:?usage: swap-modules.sh SET_DIR [IFACE]}" && pwd)
iface=${2:-}
state="$KIT_STATE_DIR/modules.state"
[ ! -e "$state" ] || die "a set is already loaded ($(head -n1 "$state")): run restore-modules.sh first"

say "set: $(basename -- "$set_dir")"
(cd -- "$set_dir" && sha256sum --quiet -c SHA256SUMS) || die "the set's SHA256SUMS do not verify"
say "set files verified against SHA256SUMS"

mapfile -t mods < <(awk -F'\t' '!/^#/ && NF >= 2 {print $1}' "$set_dir/MANIFEST")
mapfile -t files < <(awk -F'\t' '!/^#/ && NF >= 2 {print $2}' "$set_dir/MANIFEST")
[ ${#mods[@]} -gt 0 ] || die "MANIFEST lists no module"
release=$(uname -r)
for i in "${!mods[@]}"; do
	vm=$(modinfo -F vermagic "$set_dir/${files[$i]}")
	[ "${vm%% *}" = "$release" ] || die "${files[$i]} was built for ${vm%% *}, this kernel is $release"
done

# Modules the set needs and does not carry (mac80211, cfg80211, ...) are the shipped ones: load them first, since insmod
# resolves nothing by itself (on the station they are already loaded under the shipped driver; this matters when it is not)
mapfile -t outside < <(for f in "${files[@]}"; do modinfo -F depends "$set_dir/$f"; done | tr ',' '\n' | sed '/^$/d' | sort -u |
	grep -vxF -f <(printf '%s\n' "${mods[@]}" | tr - _; printf '%s\n' "${mods[@]}" | tr _ -) || true)
for d in "${outside[@]}"; do
	[ -d "/sys/module/${d//-/_}" ] && continue
	modprobe -- "$d" || die "the set needs $d, which modprobe could not load"
	say "loaded the shipped $d, which the set needs"
done

# A module outside the set that holds one of the set's modules would keep it loaded: refuse rather than force.
for m in "${mods[@]}"; do
	[ -d "/sys/module/$m/holders" ] || continue
	for h in /sys/module/"$m"/holders/*; do
		[ -e "$h" ] || continue
		hn=$(basename -- "$h")
		printf '%s\n' "${mods[@]}" | grep -qx -- "$hn" || die "$hn uses $m and is not part of the set: not unloading"
	done
done

kit_state_init
{
	printf '%s\n' "$set_dir"
	for m in "${mods[@]}"; do
		shipped=$(modinfo -n "$m" 2>/dev/null || echo "(none)")
		printf '%s\t%s\t%s\t%s\n' "$m" "$( [ -d "/sys/module/$m" ] && echo loaded || echo absent)" \
			"$(mod_taint "$m")" "$shipped"
	done
} >"$state.new"
mv -- "$state.new" "$state"
kit_journal "do modules $set_dir"

unload() {
	local i m
	for ((i = ${#mods[@]} - 1; i >= 0; i--)); do
		m=${mods[$i]}
		[ -d "/sys/module/$m" ] || continue
		rmmod -- "$m" || return 1
	done
}

say "unloading: $(printf '%s ' "${mods[@]}" | tac -s' ')"
if ! unload; then
	say "unload failed: loading the shipped modules again"
	for m in "${mods[@]}"; do modprobe -- "$m" || true; done
	rm -f -- "$state"
	kit_journal "undo modules $set_dir"
	die "could not unload the running modules; nothing was swapped"
fi

# insmod reads no /etc/modprobe.d: each module gets the options modprobe would give the shipped one
for i in "${!mods[@]}"; do
	read -r -a opts <<<"$(mod_options "${mods[$i]}")"
	[ ${#opts[@]} -eq 0 ] || say "${mods[$i]}: options from modprobe.d: ${opts[*]}"
	if ! insmod "$set_dir/${files[$i]}" "${opts[@]}"; then
		say "insmod ${files[$i]} failed: putting the shipped modules back"
		unload || true
		for m in "${mods[@]}"; do modprobe -- "$m" || true; done
		rm -f -- "$state"
		kit_journal "undo modules $set_dir"
		die "the set did not load; the shipped modules are back"
	fi
done

for m in "${mods[@]}"; do
	t=$(mod_taint "$m")
	case $t in *O*) say "loaded from the set: $m (taint $t)" ;; *) die "$m reports taint '$t': not the set's file" ;; esac
done

if [ -n "$iface" ]; then
	for _ in $(seq 1 40); do [ -e "/sys/class/net/$iface" ] && break; sleep 0.5; done
	[ -e "/sys/class/net/$iface" ] && say "$iface is back (driver $(iface_driver "$iface"))" ||
		say "$iface has not appeared after 20 s"
fi
say "swap done; undo with restore-modules.sh"
