# Row 671: helpers for guest/proof.sh (sourced). Sparky Stereo OS.

# ifname MAC: the interface with that address, exit 1 when none
ifname() {
	local d
	for d in /sys/class/net/*; do
		[ "$(cat "$d/address" 2>/dev/null)" = "$1" ] && { basename "$d"; return 0; }
	done
	return 1
}

# dev_wait IF SECONDS: until NetworkManager says the device is connected (state 100)
dev_wait() {
	local s
	for _ in $(seq 1 "$2"); do
		s=$(nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | cut -d' ' -f1)
		[ "$s" = 100 ] && return 0
		sleep 1
	done
	echo "dev_wait: $1 not connected after $2 s (state ${s:-none})"
	return 1
}

nmstate() { nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | cut -d' ' -f1; }

# prof_uuid IF: the profile in use on IF, else a profile bound to IF by name or address
prof_uuid() {
	local u mac
	u=$(nmcli -g GENERAL.CON-UUID device show "$1" 2>/dev/null)
	[ -n "$u" ] && { echo "$u"; return; }
	mac=$(cat "/sys/class/net/$1/address" | tr a-f A-F)
	for u in $(nmcli -g UUID connection show); do
		[ "$(nmcli -g connection.interface-name connection show "$u")" = "$1" ] && { echo "$u"; return; }
		[ "$(nmcli -g 802-3-ethernet.mac-address connection show "$u" 2>/dev/null | tr -d '\\')" = "$mac" ] && { echo "$u"; return; }
	done
}

prof_file() { local u; u=$(prof_uuid "$1"); nmcli -g UUID,FILENAME connection show | grep "^$u:" | cut -d: -f2-; }

# where IF: /run (made by NetworkManager, kept in memory) or /etc (saved)
where() { case $(prof_file "$1") in /run/*) echo /run ;; /etc/*) echo /etc ;; '') echo none ;; *) prof_file "$1" ;; esac; }

# an IF: the profile's auto-negotiate (yes or no); sp IF: its speed and duplex
an() { local u; u=$(prof_uuid "$1"); [ -n "$u" ] && nmcli -g 802-3-ethernet.auto-negotiate connection show "$u" || echo none; }
sp() { local u; u=$(prof_uuid "$1"); nmcli -g 802-3-ethernet.speed,802-3-ethernet.duplex connection show "$u" | tr '\n' ' ' | sed 's/ $//'; }

# el IF: what the driver says about negotiation (ethtool's Auto-negotiation line)
el() { ethtool "$1" 2>/dev/null | sed -n 's/^[[:space:]]*Auto-negotiation: //p'; }

row() {
	local lab=$1 i=$2 u
	u=$(prof_uuid "$i")
	echo "== $lab: $i $(cat "/sys/class/net/$i/address") driver $(basename "$(readlink -f "/sys/class/net/$i/device/driver")") at $(date -u +%FT%TZ)"
	if [ -n "$u" ]; then
		nmcli -f connection.id,connection.uuid,802-3-ethernet.auto-negotiate,802-3-ethernet.speed,802-3-ethernet.duplex connection show "$u"
		echo "stored: $(prof_file "$i")"
	else
		echo "no profile"
	fi
	nmcli -f GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS device show "$i"
	ethtool "$i" 2>&1 | grep -E 'Speed|Duplex|Auto-negotiation|Advertised auto-negotiation|Link detected'
	journalctl -b -u NetworkManager --no-pager -o short-iso-precise 2>/dev/null | grep -F "($i)" | grep -E 'set-link|default wired' | tail -4
}

# linkcount IF: what an activation cost the link in this boot: the driver's link-down and link-up lines (e1000e's
# "NIC Link is Down/Up"; virtio-net prints none) and NetworkManager's first activation start and success, in seconds
# after the boot (journal's monotonic time)
linkcount() {
	local i=$1 j st ok
	j=$(journalctl -b -u NetworkManager -o short-monotonic --no-pager 2>/dev/null)
	st=$(printf '%s\n' "$j" | grep -F "device ($i): Activation: starting" | head -n1 | sed 's/^\[ *\([0-9.]*\)\].*/\1/')
	ok=$(printf '%s\n' "$j" | grep -F "device ($i): Activation: successful" | head -n1 | sed 's/^\[ *\([0-9.]*\)\].*/\1/')
	echo "LINK $i: driver link down $(dmesg | grep -c "$i: NIC Link is Down"), up $(dmesg | grep -c "$i: NIC Link is Up");" \
		"activation starting ${st:-none} s, successful ${ok:-none} s after boot"
}

check() {
	if [ "$2" = "$3" ]; then echo "CHECK PASS $1 (got [$2]) $(date -u +%T)"; else echo "CHECK FAIL $1 (got [$2], want [$3]) $(date -u +%T)"; fi
}

files_sum() { cat /etc/NetworkManager/system-connections/* /run/NetworkManager/system-connections/* 2>/dev/null | sha256sum | cut -c1-64; }

files_copy() {
	mkdir -p "$R/files-$1"
	cp -a /etc/NetworkManager/system-connections "$R/files-$1/etc" 2>/dev/null
	cp -a /run/NetworkManager/system-connections "$R/files-$1/run" 2>/dev/null
	cp /var/lib/NetworkManager/no-auto-default.state "$R/files-$1/" 2>/dev/null
	files_sum >"/var/lib/wl671/files-$1.sum"
}

journal_copy() { journalctl -b -u NetworkManager --no-pager -o short-iso-precise >"$R/journal-$1.txt" 2>&1; }

# upgrade: the successor from /stage/repo (a flat repository with the edition's origin), apt's plan and the real
# upgrade with their exit codes
upgrade() {
	printf 'Types: deb\nURIs: file:/stage/repo\nSuites: ./\nTrusted: yes\n' >/etc/apt/sources.list.d/stage.sources
	apt-get -q update >"$R/apt-update.txt" 2>&1; echo "apt-get update exit $?"
	apt-cache policy network-manager libnm0 | sed -n '1,12p'
	apt-get -s full-upgrade >"$R/plan.txt" 2>&1; echo "apt-get -s full-upgrade exit $?"
	grep -E '^(Inst|Remv)' "$R/plan.txt"; echo "Inst lines: $(grep -c '^Inst' "$R/plan.txt"), Remv lines: $(grep -c '^Remv' "$R/plan.txt")"
	echo "upgrade starts $(date -u +%FT%TZ)"
	DEBIAN_FRONTEND=noninteractive apt-get -y -q full-upgrade >"$R/upgrade.txt" 2>&1; echo "apt-get full-upgrade exit $? at $(date -u +%FT%TZ)"
	dpkg-query -W -f='${Package}:${Architecture} ${Version} ${db:Status-Abbrev}\n' network-manager libnm0
	echo "dpkg --audit: [$(dpkg --audit 2>&1)]"
}

finish() {
	echo "PROOF $scen phase $phase end $(date -u +%FT%TZ)"
	sync
	systemctl poweroff
}
