#!/bin/bash
# Row 681, in the guest as root, started before the person logs in at SDDM: when the session starts, when the desktop
# is usable (the loading screen, ksplashqml, has ended and plasmashell answers on its bus), and when each "Mount again
# at login" unit is active, failed or still starting; then the notifications the mounts sent.
#   login-watch.sh LABEL [SECONDS]      (writes /tmp/login-LABEL.txt)
set -u
. /kit/guest/lib.sh
L=${1:?label}; T=${2:-240}
O=/tmp/login-$L.txt; : >"$O"
ms() { date +%s%3N; }
log() { echo "$(now) $*" >>"$O"; }
log "watching, $T s"
t0=$(ms); s=""; splash=0; desk=""; declare -A unit_state
while [ $(( $(ms) - t0 )) -lt $(( T * 1000 )) ]; do
	if [ -z "$s" ]; then
		s=$(loginctl list-sessions --no-legend | awk '$3=="person" && $4=="seat0"{print $1}' | head -n1)
		if [ -n "$s" ]; then
			ts=$(ms); log "session $s started"
			for _ in $(seq 1 40); do [ -S /run/user/1000/bus ] && break; sleep 0.25; done
			P timeout "$T" dbus-monitor "interface='org.freedesktop.Notifications',member='Notify'" >"/tmp/login-$L.notify" 2>&1 &
		fi
	else
		if [ -z "$desk" ]; then
			pidof ksplashqml >/dev/null && splash=1
			if [ $splash = 1 ] && ! pidof ksplashqml >/dev/null && P timeout 2 qdbus6 org.kde.plasmashell /PlasmaShell >/dev/null 2>&1; then
				desk=$(ms); log "desktop usable $(( desk - ts )) ms after the session started"
			fi
		fi
		while read -r u state sub; do
			[ -n "$u" ] || continue
			if [ "${unit_state[$u]:-}" != "$state/$sub" ]; then
				unit_state[$u]="$state/$sub"
				log "$u $state/$sub at $(( $(ms) - ts )) ms; status: $(systemctl --user -M person@ show -P StatusText "$u" 2>/dev/null)"
			fi
		done < <(systemctl --user -M person@ list-units --all --plain --no-legend 'kio-mount-folder*' 2>/dev/null | awk '{print $1, $3, $4}')
	fi
	sleep 0.25
done
log "notifications (summary and body of each Notify call):"
grep -A6 'member=Notify' "/tmp/login-$L.notify" 2>/dev/null | grep '^   string' | grep -v '"folder-remote"\|"Network folders"\|"desktop-entry"\|"org.kde.dolphin"' | cut -c1-220 >>"$O"
log "done"
