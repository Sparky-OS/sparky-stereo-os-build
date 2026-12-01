#!/bin/bash
# Row 1016's proof guest: one scenario per boot (kernel command line hs1016.scenario=NAME), results in /results/NAME.
set -u
# bash reads a script as it runs: run a copy, so an edit of the kit on the host never reaches a running guest
if [ "${HS1016_COPY:-}" != 1 ]; then
	rm -rf /run/kit-copy && cp -r /kit /run/kit-copy && HS1016_COPY=1 exec bash /run/kit-copy/guest/proof.sh
fi
SCEN=$(sed -n 's/.*hs1016\.scenario=\([^ ]*\).*/\1/p' /proc/cmdline)
export SCEN
. /run/kit-copy/guest/lib.sh
say "PROOF $SCEN start $(date -u +%FT%TZ) kernel $(uname -r)"
case $SCEN in
explore)
	radios
	{ iw reg get; echo; iw phy phy0 channels; } >"$R/regulatory.txt" 2>&1
	nmcli -t device status >"$R/devices.txt" 2>&1
	far_ap 1 157 80; far_ap 2 44 20; far_ap 3 36 40
	sleep 5
	nmcli device wifi rescan ifname wlan0 >>"$R/scan.txt" 2>&1; sleep 6
	nmcli -f SSID,CHAN,FREQ,BANDWIDTH,SIGNAL device wifi list ifname wlan0 --rescan no >>"$R/scan.txt" 2>&1
	dev=$(nmcli -g GENERAL.DBUS-PATH device show wlan0)
	gdbus call --system --dest org.freedesktop.NetworkManager --object-path "$dev" \
		--method org.freedesktop.DBus.Properties.Get org.freedesktop.NetworkManager.Device.Wireless LastScan >>"$R/scan.txt" 2>&1
	for ap in $(gdbus call --system --dest org.freedesktop.NetworkManager --object-path "$dev" \
		--method org.freedesktop.NetworkManager.Device.Wireless.GetAllAccessPoints | grep -o "/org/freedesktop/NetworkManager/AccessPoint/[0-9]*"); do
		gdbus call --system --dest org.freedesktop.NetworkManager --object-path "$ap" \
			--method org.freedesktop.DBus.Properties.GetAll org.freedesktop.NetworkManager.AccessPoint 2>&1 \
			| grep -o "'\(Frequency\|Bandwidth\|Strength\|LastSeen\)': <[^>]*>" | tr '\n' ' ' >>"$R/aps.txt"; echo >>"$R/aps.txt"
	done
	far_stop 1; far_stop 2; far_stop 3
	iptables -S FORWARD >"$R/docker-chains.txt" 2>&1; iptables -S DOCKER-USER >>"$R/docker-chains.txt" 2>&1
	uplink
	nmcli connection add type wifi ifname wlan0 con-name hs-explore ssid hs-explore mode ap 802-11-wireless.band a \
		802-11-wireless.channel 165 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 \
		save no >"$R/ap.txt" 2>&1
	nmcli connection up hs-explore >>"$R/ap.txt" 2>&1
	iw dev wlan0 info >>"$R/ap.txt" 2>&1
	nft list ruleset >"$R/nft-ap-up.txt" 2>&1
	python3 -I /run/kit-copy/guest/nlwatch.py wlan0 40 >"$R/watch-good.txt" 2>&1 &
	w=$!
	timeout 40 iw event -t -f >"$R/iw-event-good.txt" 2>&1 &
	sleep 1
	say "phone with the right passphrase: $(phone_join hs-explore test-pass-1016 25)"
	ip netns exec phone ip addr add 10.42.0.50/24 dev wlan5 2>/dev/null; ip netns exec phone ip route add default via 10.42.0.1 2>/dev/null
	ip netns exec phone ping -c 3 -W 2 198.51.100.1 >"$R/ping-red.txt" 2>&1; say "ping through Docker's chain, no rules: exit $?"
	iptables -I DOCKER-USER 1 -i wlan0 -j ACCEPT; iptables -I DOCKER-USER 2 -o wlan0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
	ip netns exec phone ping -c 3 -W 2 198.51.100.1 >"$R/ping-green.txt" 2>&1; say "ping with the two rules: exit $?"
	iw dev wlan0 station dump >"$R/station-dump.txt" 2>&1
	phone_leave
	wait $w
	python3 -I /run/kit-copy/guest/nlwatch.py wlan0 30 >"$R/watch-wrongpass.txt" 2>&1 &
	w=$!
	sleep 1
	say "phone with a wrong passphrase: $(phone_join hs-explore wrong-pass-0000 20)"
	phone_leave
	wait $w
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt" 2>&1
	;;
explore-drop)
	radios
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 1.0 5825 >"$R/medium.log" 2>&1 &
	sleep 1
	for ch in 165 161; do
		nmcli connection add type wifi ifname wlan0 con-name "hs-$ch" ssid "hs-$ch" mode ap 802-11-wireless.band a \
			802-11-wireless.channel "$ch" ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 \
			save no >>"$R/ap.txt" 2>&1
		nmcli connection up "hs-$ch" >>"$R/ap.txt" 2>&1
		python3 -I /run/kit-copy/guest/nlwatch.py wlan0 70 >"$R/watch-$ch.txt" 2>&1 &
		w=$!
		sleep 1
		say "phone on $ch: $(phone_join "hs-$ch" test-pass-1016 60)"
		cp "$R/phone-wpa.log" "$R/phone-wpa-$ch.log" 2>/dev/null
		phone_leave
		wait $w
		nmcli connection down "hs-$ch" >>"$R/ap.txt" 2>&1
	done
	kill %1 2>/dev/null
	;;
start)
	# red first, without the package: plasma-nm's own request waits for a secret agent (the window) and lands on 2.4 GHz
	radios; uplink
	plasma_nm_start 1 >"$R/red-plasma-nm.txt" 2>&1
	sleep 20
	journalctl -b --no-pager -u NetworkManager >"$R/red-nm-journal.txt"
	check "red: plasma-nm's request waits for a secret agent (need-auth; in a session, the window)" grep -q "config -> need-auth" "$R/red-nm-journal.txt"
	check "red: here no agent answers, and the start fails" grep -q "No agents were available for this request" "$R/red-nm-journal.txt"
	check "red: and it never came up (no agent here)" not is_ap
	nmcli -t -f UUID,TYPE connection show --active | grep wireless | cut -d: -f1 | xargs -r -n1 nmcli connection down uuid >/dev/null 2>&1
	sleep 3
	plasma_nm_start 0 >>"$R/red-plasma-nm.txt" 2>&1
	wait_for 30 is_ap
	say "red: plasma-nm's request with the secret held by NetworkManager comes up on: $(ap_channel)"
	check "red: NetworkManager's own choice is 2.4 GHz (no band in plasma-nm's request)" channel_in 1 14
	phone_join "hs-$SCEN" test-pass-1016 30 >/dev/null
	phone_ping red
	check "red: Docker's drop policy: the phone reaches nothing beyond the computer" sh -c '! grep -q " 0% packet loss" "$R/ping-red.txt"'
	phone_leave
	nmcli -t -f UUID,TYPE connection show --active | grep wireless | cut -d: -f1 | xargs -r -n1 nmcli connection down uuid >/dev/null 2>&1
	sleep 3
	iptables -w -S DOCKER-USER >"$R/docker-user-before.txt" 2>&1
	install_pkg
	t0=$(date +%s)
	hs_start x start.txt
	cat "$R/start.txt" >>"$LOG"
	check "green: the start ends well" grep -qx "exit 0" "$R/start.txt"
	check "green: the highest free channel, 165, 20 MHz" grep -qx "channel=165" "$R/start.txt"
	check "green: the card serves on 165 at 20 MHz" ap_is "165 20"
	check "green: the reason said" grep -q "^say=The hotspot is on channel 165, 20 MHz wide: no other network covers it.$" "$R/start.txt"
	journalctl -b --no-pager -u NetworkManager --since "@$t0" >"$R/green-nm-journal.txt"
	check "green: no secret agent asked (the red's agent request never happens: no window)" sh -c '! grep -q "No agents were available" "$R/green-nm-journal.txt"'
	check "green: NetworkManager leaves need-auth by itself" grep -q "need-auth -> prepare" "$R/green-nm-journal.txt"
	check "green: NetworkManager holds the secret itself" grep -q "secrets exist.  No new secrets needed" "$R/green-nm-journal.txt"
	check "green: the hotspot's life started by the dispatcher" wait_for 15 unit_active
	check "green: Docker's chain holds the hotspot's two rules" wait_for 10 rules_are 2
	iptables -w -S DOCKER-USER >"$R/docker-user-up.txt" 2>&1
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	phone_ping green
	check "green: the phone reaches the internet through the hotspot" grep -q " 0% packet loss" "$R/ping-green.txt"
	phone_leave
	sparky-stereo-hotspot status --iface wlan0 >"$R/status.txt" 2>&1
	check "green: status says the choice and its reason" grep -q "^say=The hotspot is on channel 165" "$R/status.txt"
	check "green: the state file holds no secret" sh -c '! grep -rq test-pass-1016 /run/sparky-stereo-hotspot'
	journalctl -b --no-pager -o json | grep test-pass-1016 | python3 -I -c 'import json,sys; [print(json.loads(l).get("_COMM"), json.loads(l).get("_SYSTEMD_UNIT"), json.loads(l).get("SYSLOG_IDENTIFIER")) for l in sys.stdin]' | sort | uniq -c >"$R/secret-sources.txt"
	check "green: no line of the hotspot's own program or its life holds the secret" sh -c '! journalctl -b --no-pager -u "sparky-stereo-hotspot@*" -t sparky-stereo-hotspot -t pkexec-hotspot | grep -q test-pass-1016'
	sparky-stereo-hotspot stop --iface wlan0 >"$R/stop.txt" 2>&1
	check "green: the life ends with the hotspot" wait_for 15 not unit_active
	iptables -w -S DOCKER-USER >"$R/docker-user-after.txt" 2>&1
	check "green: Docker's chain is as it was before" cmp -s "$R/docker-user-before.txt" "$R/docker-user-after.txt"
	journalctl -b --no-pager -u sparky-stereo-hotspot@wlan0.service >"$R/life-journal.txt"
	problems >"$R/problems.json"
	;;
rule)
	install_pkg; radios
	choose_now() { sleep 12; sparky-stereo-hotspot choose --iface wlan0 >"$R/choose-$1.txt" 2>&1; grep "^chosen" "$R/choose-$1.txt"; }
	check "nothing around: 165, 20 MHz" sh -c "[ \"\$(sparky-stereo-hotspot choose --iface wlan0 | grep ^chosen)\" = 'chosen: channel 165, 20 MHz wide' ]"
	for c in 36 40 44 48 149 153 157 161 165; do
		far_ap 1 "$c" 20; sleep 3
		want="chosen: channel 165, 20 MHz wide"; [ "$c" = 165 ] && want="chosen: channel 161, 20 MHz wide"
		got=$(choose_now "busy-$c")
		say "a network on $c: $got"
		if [ "$got" = "$want" ]; then say "CHECK PASS a network on $c gives '$want'"; else say "CHECK FAIL a network on $c gives '$got', not '$want'"; fi
		far_stop 1
	done
	far_ap 1 44 80; far_ap 2 157 80; far_ap 3 165 20; far_ap 4 165 20; sleep 3
	got=$(choose_now all-covered)
	say "all covered (one 80 MHz block on 36-48, one on 149-161, two networks on 165): $got"
	check "all covered: the fewest networks, the highest (161), 20 MHz" sh -c "[ \"$got\" = 'chosen: channel 161, 20 MHz wide' ]"
	check "all covered: said" grep -q "^say=The hotspot is on channel 161. Other networks cover every channel this card can serve" "$R/choose-all-covered.txt"
	# red: NetworkManager's own pick with band a lands in 36-48 whatever covers it (nm-device-wifi.c ensure_hotspot_frequency)
	plasma_nm_start 0 a >"$R/red-band-a.txt" 2>&1
	wait_for 30 is_ap
	say "red: NetworkManager's own choice for band a, with 36-48 covered: $(ap_channel)"
	check "red: NetworkManager's own choice lies inside the covered 36-48 block" channel_in 36 48
	far_stop 1; far_stop 2; far_stop 3; far_stop 4
	;;
move)
	radios; uplink
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 1.0 5825 >"$R/medium.log" 2>&1 &
	sleep 1
	# red: without the package an access point on 165 whose answers are lost stays there, and nothing is said
	plasma_nm_start 0 >/dev/null 2>&1
	nmcli -t -f UUID,TYPE connection show --active | grep wireless | cut -d: -f1 | xargs -r -n1 nmcli connection down uuid >/dev/null 2>&1
	sleep 2
	nmcli connection add type wifi ifname wlan0 con-name hs-red ssid "hs-$SCEN" mode ap 802-11-wireless.band a 802-11-wireless.channel 165 \
		ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 save no >/dev/null 2>&1
	nmcli connection up hs-red >/dev/null 2>&1
	say "red: phone on 165 without the package: $(phone_join "hs-$SCEN" test-pass-1016 45)"
	phone_leave
	check "red: still on 165" channel_is 165
	check "red: nothing said" not has_problem moved
	nmcli connection down hs-red >/dev/null 2>&1; sleep 3
	install_pkg
	hs_start x start.txt
	check "green: starts on 165" grep -qx "channel=165" "$R/start.txt"
	python3 -I /run/kit-copy/guest/nlwatch.py wlan0 150 >"$R/watch.txt" 2>&1 &
	say "phone tries (its answers lost on 165): $(phone_join "hs-$SCEN" test-pass-1016 120)"
	check "green: the hotspot moved to the next measured channel, 161" channel_is 161
	check "green: the phone joined on 161" sh -c 'ip netns exec phone wpa_cli -p /run/wpa-phone -i wlan5 status | grep -q "^freq=5805"'
	journalctl -b --no-pager -u sparky-stereo-hotspot@wlan0.service >"$R/life-journal.txt"
	check "green: the move was said" grep -q "No device could join the hotspot on channel 165, so it moved to channel 161." "$R/life-journal.txt"
	check "green: once a device joined, the kept sentence is cleared" not has_problem moved
	problems >"$R/problems.json"
	phone_leave
	;;
nojoin)
	install_pkg; radios
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 >"$R/medium.log" 2>&1 &
	sleep 1
	hs_start x start.txt
	last=""
	# a person who tries again: each time the hotspot moves, the phone starts over (its supplicant would set the network
	# aside after repeated failures)
	for _ in $(seq 1 300); do
		ch=$(ap_channel | cut -d" " -f1)
		if [ -n "$ch" ] && [ "$ch" != "$last" ]; then
			phone_leave; last=$ch; echo "$(date +%s) on $ch" >>"$R/channels.txt"
			printf 'ctrl_interface=/run/wpa-phone\nnetwork={\n ssid="%s"\n psk="%s"\n key_mgmt=WPA-PSK\n scan_ssid=1\n}\n' "hs-$SCEN" test-pass-1016 >/run/hs1016-phone.conf
			ip netns exec phone wpa_supplicant -B -i wlan5 -c /run/hs1016-phone.conf -D nl80211 -P /run/hs1016-phone.pid >/dev/null 2>&1
		fi
		has_problem no-join && break
		sleep 4
	done
	phone_leave
	cat "$R/channels.txt" >>"$LOG"
	journalctl -b --no-pager -u sparky-stereo-hotspot@wlan0.service >"$R/life-journal.txt"
	problems >"$R/problems.json"
	check "every channel tried, the final sentence kept" has_problem no-join
	say "kept: $(problem_text no-join)"
	check "the sentence says the answers did not reach the devices, also on free channels" problem_has no-join "even on channels no other network covers"
	check "the hotspot stays up" is_ap
	;;
override)
	install_pkg; radios
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 1.0 5785 >"$R/medium.log" 2>&1 &
	far_ap 1 157 20; sleep 4
	hs_start x start.txt 157
	cat "$R/start.txt" >>"$LOG"
	check "the person's channel 157 is kept" grep -qx "channel=157" "$R/start.txt"
	check "said that another network covers it" grep -q "^say=The hotspot is on channel 157, which you chose in its settings. 1 other networks cover it" "$R/start.txt"
	say "phone tries on 157 (answers lost): $(phone_join "hs-$SCEN" test-pass-1016 60)"
	sleep 5
	check "no move: still on 157" channel_is 157
	check "said: no device could join on the chosen channel" problem_has no-join "channel 157, which its settings fix"
	problems >"$R/problems.json"
	phone_leave
	;;
firewall)
	install_pkg; radios; uplink
	printf 'table inet persons {\n\tchain forward {\n\t\ttype filter hook forward priority 0; policy accept;\n\t\tiifname "nothing0" drop\n\t}\n}\n' >/etc/nftables.conf
	systemctl start nftables.service
	nft list table inet persons >"$R/persons-before.txt" 2>&1
	hs_start x start.txt
	check "the person's firewall is told" wait_for 15 has_problem firewall
	say "kept: $(problem_text firewall)"
	check "the sentence names nftables and the interface" problem_has firewall "A firewall (nftables) is on.*from wlan0"
	check "Docker's rules are added all the same" wait_for 10 rules_are 2
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	wait_for 15 not unit_active
	nft list table inet persons >"$R/persons-after.txt" 2>&1
	check "the person's rules are untouched" cmp -s "$R/persons-before.txt" "$R/persons-after.txt"
	check "the notice ends with the hotspot" not has_problem firewall
	;;
band24)
	# the guest booted with cfg80211.ieee80211_regdom=00 (guest-run.sh): the world domain, every 5 GHz channel no-IR.
	# (Unloading cfg80211 after NetworkManager has loaded it left NetworkManager unable to finish a scan.)
	install_pkg; radios
	iw reg get >"$R/regulatory.txt" 2>&1
	hs_start x start.txt
	cat "$R/start.txt" >>"$LOG"
	check "no 5 GHz channel may serve here: 2.4 GHz, the highest free of 1, 6, 11" grep -qx "channel=11" "$R/start.txt"
	check "said" grep -q "^say=This card cannot serve a hotspot on 5 GHz here, so the hotspot is on 2.4 GHz channel 11.$" "$R/start.txt"
	check "kept as a notice while it is up" wait_for 15 has_problem band24
	;;
uplink)
	# the computer reaches the internet through the card itself (a client profile with the default route), then the
	# hotspot starts on that card: said before, kept while it is up
	install_pkg; radios
	far_ap 1 36 20 home-1016; sleep 4
	nmcli device wifi rescan ifname wlan0 >/dev/null 2>&1; sleep 6
	nmcli connection add type wifi ifname wlan0 con-name home ssid home-1016 ipv4.method manual ipv4.addresses 192.0.2.10/24 \
		ipv4.gateway 192.0.2.1 ipv6.method disabled >/dev/null 2>&1
	nmcli connection up home >"$R/home.txt" 2>&1
	check "the card carries the default route" sh -c 'ip route show default | grep -q wlan0'
	sleep 12
	hs_start x start.txt
	cat "$R/start.txt" >>"$LOG"
	check "said before the start ends" grep -q "^say=The hotspot cannot share the internet: this computer reaches the internet through the same Wi-Fi card.$" "$R/start.txt"
	check "kept while it is up" wait_for 15 has_problem no-uplink
	;;
explore-48)
	install_pkg; radios
	t0=$(date +%s)
	hs_start x start-48.txt 48
	cat "$R/start-48.txt" >>"$LOG"
	journalctl -b --no-pager -u NetworkManager --since "@$t0" >"$R/nm-48.txt"
	iw dev wlan0 info >"$R/iw-48.txt" 2>&1
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; sleep 3
	t0=$(date +%s)
	hs_start x start-40.txt 40
	cat "$R/start-40.txt" >>"$LOG"
	journalctl -b --no-pager -u NetworkManager --since "@$t0" >"$R/nm-40.txt"
	;;
pkexec)
	install_pkg; radios
	useradd -m tester
	mkdir -p /etc/polkit-1/rules.d
	printf 'polkit.addRule(function(action, subject) {\n if (action.id == "org.sparkylinux.sparkystereo.hotspot.start" && subject.user == "tester") return polkit.Result.YES;\n});\n' >/etc/polkit-1/rules.d/10-hs1016-test.rules
	systemctl restart polkit.service; sleep 2
	pkaction --action-id org.sparkylinux.sparkystereo.hotspot.start --verbose >"$R/pkaction.txt" 2>&1
	check "the action allows an active local session without a window" grep -q "implicit active:.*yes" "$R/pkaction.txt"
	printf 'ssid=hs-pkexec\npsk=test-pass-1016\n' | runuser -u tester -- pkexec /usr/libexec/sparky-stereo-hotspot/pkexec-hotspot start --iface wlan0 >"$R/start.txt" 2>&1
	echo "exit $?" >>"$R/start.txt"
	check "a person's session starts the hotspot through pkexec" grep -qx "exit 0" "$R/start.txt"
	runuser -u tester -- pkexec /usr/libexec/sparky-stereo-hotspot/pkexec-hotspot choose >"$R/refused.txt" 2>&1
	echo "exit $?" >>"$R/refused.txt"
	check "pkexec's entry refuses anything but start and stop" grep -qx "exit 2" "$R/refused.txt"
	runuser -u tester -- pkexec /usr/libexec/sparky-stereo-hotspot/pkexec-hotspot stop --iface wlan0 >"$R/stop.txt" 2>&1
	check "and stops it" wait_for 15 not is_ap
	;;
foreign)
	# the station's case (continuation 2): the saved hotspot brought up by NetworkManager itself, not by the engine
	install_pkg; radios; uplink
	iw phy phy0 channels >"$R/channels.txt" 2>&1
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-none.txt" 2>&1; echo "exit $?" >>"$R/status-none.txt"
	check "no start yet: status says so and ends well" grep -qx "exit 0" "$R/status-none.txt"
	check "no start yet: said" grep -q "^say=No hotspot has been started on wlan0 since this computer started.$" "$R/status-none.txt"
	nmcli connection add type wifi ifname wlan0 con-name hs-saved ssid hs-saved mode ap 802-11-wireless.band a \
		802-11-wireless.channel 165 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/saved.txt" 2>&1
	nmcli connection up hs-saved >>"$R/saved.txt" 2>&1
	check "the saved hotspot is up, brought up by NetworkManager" wait_for 30 is_ap
	check "the engine's life follows it" wait_for 15 unit_active
	# red: 0.1.0's status for the same hotspot (the station's look stopped here)
	red=$(ls /stage/red/sparky-stereo-hotspot_0.1.0_amd64.deb 2>/dev/null)
	if [ -n "$red" ]; then
		mkdir -p /run/red && dpkg-deb -x "$red" /run/red
		SPARKY_STEREO_PROBLEMS_CATALOG=/run/red/usr/lib/systemd/catalog /run/red/usr/bin/sparky-stereo-hotspot status --iface wlan0 >"$R/status-red.txt" 2>&1
		echo "exit $?" >>"$R/status-red.txt"
		check "red: 0.1.0's status ends with an error" sh -c '! grep -qx "exit 0" "$R/status-red.txt"'
		check "red: and says nothing" sh -c '! grep -q "^say=" "$R/status-red.txt"'
	fi
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-foreign.txt" 2>&1; echo "exit $?" >>"$R/status-foreign.txt"
	check "status ends well" grep -qx "exit 0" "$R/status-foreign.txt"
	check "status says another program started it, on 165" grep -q "^say=This hotspot was started by another program; its channel is 165.$" "$R/status-foreign.txt"
	bash /run/kit-copy/station-step.sh look wlan0 >"$R/look.txt" 2>&1
	check "the station step's look reaches its last part" grep -q "^== the unit's journal" "$R/look.txt"
	check "and shows the two Docker rules" grep -q "^== Docker's DOCKER-USER rules of the hotspot: 2$" "$R/look.txt"
	nmcli connection down hs-saved >>"$R/saved.txt" 2>&1
	check "the life ends with it" wait_for 15 not unit_active
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-after.txt" 2>&1; echo "exit $?" >>"$R/status-after.txt"
	check "afterwards: status still ends well" grep -qx "exit 0" "$R/status-after.txt"
	;;
person-channel)
	install_pkg; radios
	iw phy phy0 channels >"$R/channels.txt" 2>&1
	# 52 is a radar channel under Brazil's rules: the card may not start a hotspot there
	hs_start x start-52.txt 52
	check "a channel the card cannot serve: said before any start" grep -q "^say=The hotspot could not start: this card cannot serve a hotspot on channel 52 here." "$R/start-52.txt"
	check "the start ends with an error" sh -c '! grep -qx "exit 0" "$R/start-52.txt"'
	check "nothing started" not is_ap
	# 177: said the same way when this radio lists no usable 177; served and said as above 165 when it does
	hs_start x start-177.txt 177
	if grep -q "5885 MHz \[177\]" "$R/channels.txt" && ! sed -n '/\[177\]/,/MHz \[/p' "$R/channels.txt" | grep -qi "disabled\|no ir\|radar"; then
		check "177 served when chosen" grep -qx "channel=177" "$R/start-177.txt"
		check "177 said as above 165" grep -q "^say=Channel 177 lies above 165" "$R/start-177.txt"
	else
		check "177 not in this radio's table: said" grep -q "^say=The hotspot could not start: this card cannot serve a hotspot on channel 177 here." "$R/start-177.txt"
	fi
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
firewalld)
	# a person's firewalld, running (continuation 2): told, never changed by the hotspot
	install_pkg; radios; uplink
	systemctl start firewalld.service
	wait_for 30 sh -c 'firewall-cmd --state | grep -qx running'
	firewall-cmd --list-all-zones >"$R/zones-before.txt" 2>&1
	find /etc/firewalld -type f -exec sha256sum {} + | sort -k2 >"$R/etc-before.txt"
	hs_start x start.txt
	check "the start ends well with firewalld running" grep -qx "exit 0" "$R/start.txt"
	check "firewalld is told" wait_for 15 has_problem firewall
	say "kept: $(problem_text firewall)"
	check "the sentence names firewalld and the interface" problem_has firewall "A firewall (firewalld) is on.*from wlan0"
	firewall-cmd --get-zone-of-interface=wlan0 >"$R/zone-of-wlan0.txt" 2>&1
	say "while up, NetworkManager put wlan0 in zone: $(cat "$R/zone-of-wlan0.txt")"
	say "phone tries: $(phone_join "hs-$SCEN" test-pass-1016 40)"
	phone_ping firewalld
	say "measured, not a claim: the phone's ping with firewalld running: $(grep -o '[0-9]*% packet loss' "$R/ping-firewalld.txt")"
	phone_leave
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	wait_for 15 not unit_active
	sleep 2
	firewall-cmd --list-all-zones >"$R/zones-after.txt" 2>&1
	find /etc/firewalld -type f -exec sha256sum {} + | sort -k2 >"$R/etc-after.txt"
	check "firewalld's runtime zones are as before" cmp -s "$R/zones-before.txt" "$R/zones-after.txt"
	check "firewalld's saved configuration is untouched" cmp -s "$R/etc-before.txt" "$R/etc-after.txt"
	check "the notice ends with the hotspot" not has_problem firewall
	;;
ufw)
	# a person's ufw, enabled (continuation 2): told, never changed by the hotspot
	install_pkg; radios; uplink
	ufw --force enable >"$R/ufw-enable.txt" 2>&1
	ufw status verbose >"$R/ufw-before.txt" 2>&1
	iptables -w -S | grep -E "ufw" >"$R/ufw-chains-before.txt" 2>&1
	find /etc/ufw /etc/default/ufw -type f -exec sha256sum {} + | sort -k2 >"$R/etc-before.txt"
	hs_start x start.txt
	check "the start ends well with ufw enabled" grep -qx "exit 0" "$R/start.txt"
	check "ufw is told" wait_for 15 has_problem firewall
	say "kept: $(problem_text firewall)"
	check "the sentence names ufw and says the hotspot rules come first" problem_has firewall "A firewall (ufw) is on. The hotspot changed nothing in its rules, but the hotspot.s two rules in Docker.s chain come first.*from wlan0 is forwarded"
	say "phone tries: $(phone_join "hs-$SCEN" test-pass-1016 40)"
	phone_ping ufw
	say "measured, not a claim: the phone's ping with ufw enabled (its forward policy: $(grep ^DEFAULT_FORWARD_POLICY /etc/default/ufw)): $(grep -o '[0-9]*% packet loss' "$R/ping-ufw.txt")"
	phone_leave
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	wait_for 15 not unit_active
	ufw status verbose >"$R/ufw-after.txt" 2>&1
	iptables -w -S | grep -E "ufw" >"$R/ufw-chains-after.txt" 2>&1
	find /etc/ufw /etc/default/ufw -type f -exec sha256sum {} + | sort -k2 >"$R/etc-after.txt"
	check "ufw's status is as before" cmp -s "$R/ufw-before.txt" "$R/ufw-after.txt"
	check "ufw's chains are as before" cmp -s "$R/ufw-chains-before.txt" "$R/ufw-chains-after.txt"
	check "ufw's files are untouched" cmp -s "$R/etc-before.txt" "$R/etc-after.txt"
	check "the notice ends with the hotspot" not has_problem firewall
	;;
negotiate)
	# milestone 2's engine side: the asking devices' channels (Daniel, 2026-12-01: "our programs negotiate, not the link")
	install_pkg; radios; uplink
	start_with() { # start_with OUTFILE BINARY LINE...: the request with the devices' lines
		local o=$1 bin=$2; shift 2
		{ printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=0\n' "$SCEN"; printf '%s\n' "$@"; } | "$bin" start --iface wlan0 >"$R/$o" 2>&1
		echo "exit $?" >>"$R/$o"
	}
	stop_now() { sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; sleep 4; }
	sparky-stereo-hotspot channels --iface wlan0 >"$R/channels.txt" 2>&1
	check "the card's offer lists 165" grep -Eq "^channels=(.* )?165( |$)" "$R/channels.txt"
	check "the card's offer leaves out a radar channel (52)" sh -c '! grep -Eq "^channels=(.* )?52( |$)" "$R/channels.txt"'
	check "the card's offer: the widths it announces" grep -qx "widths=20 40 80" "$R/channels.txt"
	check "the card's offer: the generations it announces" grep -Eq "^standards=n ac" "$R/channels.txt"
	# red: 0.1.0 takes 165 for a device that did not name it
	mkdir -p /run/red && dpkg-deb -x /stage/red/sparky-stereo-hotspot_0.1.0_amd64.deb /run/red
	SPARKY_STEREO_PROBLEMS_CATALOG=/run/red/usr/lib/systemd/catalog start_with red.txt /run/red/usr/bin/sparky-stereo-hotspot "device-channels=36 40 44 48 149 153 157 161"
	check "red: 0.1.0 starts on 165, which the device did not name" grep -qx "channel=165" "$R/red.txt"
	stop_now
	start_with dev-161.txt sparky-stereo-hotspot "device-channels=36 40 44 48 149 153 157 161"
	check "a device without 165: the highest free channel it named, 161" grep -qx "channel=161" "$R/dev-161.txt"
	check "served on 161" channel_is 161
	check "the answer names the generations the card offers" grep -Eq "^standards=n ac" "$R/dev-161.txt"
	stop_now
	start_with bands-5.txt sparky-stereo-hotspot "device-bands=2.4 5"
	check "a device that can only name its bands (2.4 and 5): 165" grep -qx "channel=165" "$R/bands-5.txt"
	stop_now
	start_with two.txt sparky-stereo-hotspot "device-channels=36 40 44 48 149 153" "device-channels=40 44 48 149 153 157"
	check "two devices: the highest channel both named, 153" grep -qx "channel=153" "$R/two.txt"
	stop_now
	start_with none.txt sparky-stereo-hotspot "device-channels=52 56"
	check "no channel in common: exit 3" grep -qx "exit 3" "$R/none.txt"
	check "no channel in common: said, with the USB cable" grep -q "^say=No compatible Wi-Fi: the device that asked and this computer's Wi-Fi card have no channel in common that the hotspot can use. Connect the device with its USB cable.$" "$R/none.txt"
	check "nothing started on a guess" not is_ap
	check "kept by the problems engine" has_problem no-compatible
	start_with unknown.txt sparky-stereo-hotspot "device-channels="
	check "a device that could not say: exit 3" grep -qx "exit 3" "$R/unknown.txt"
	check "a device that could not say: said" grep -q "^say=No compatible Wi-Fi: the device that asked could not say which Wi-Fi channels it can use, so the hotspot was not started on a guess. Connect the device with its USB cable.$" "$R/unknown.txt"
	check "still nothing started" not is_ap
	start_with fixed.txt sparky-stereo-hotspot "channel=157" "device-channels=36 40 44 48"
	check "the person's channel, which the device did not name: exit 3" grep -qx "exit 3" "$R/fixed.txt"
	check "the person's channel, which the device did not name: said" grep -q "^say=No compatible Wi-Fi: the device that asked cannot use channel 157, which the hotspot's settings fix." "$R/fixed.txt"
	check "and nothing started" not is_ap
	start_with again.txt sparky-stereo-hotspot "device-bands=5"
	check "the next start that works clears it" not has_problem no-compatible
	stop_now
	# a move stays inside what the device named: its only channel, 161, loses every answer
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 1.0 5805 >"$R/medium.log" 2>&1 &
	sleep 1
	start_with only-161.txt sparky-stereo-hotspot "device-channels=161"
	check "a device that names only 161: 161" grep -qx "channel=161" "$R/only-161.txt"
	say "phone tries on 161 (its answers lost): $(phone_join "hs-$SCEN" test-pass-1016 70)"
	phone_leave
	check "no move to a channel the device did not name" channel_is 161
	check "said that no device could join on 161" wait_for 10 problem_has no-join "(161)"
	journalctl -b --no-pager -u sparky-stereo-hotspot@wlan0.service >"$R/life-journal.txt"
	problems >"$R/problems.json"
	stop_now
	;;
reason48)
	# 48 is the upper member of its 40 MHz pair: NetworkManager 1.58 can only ask for the secondary channel above
	# (ht40 1), so 0.1.0 asked 80 MHz and wpa_supplicant timed out; 0.1.3 starts it at 20 MHz, and says the width served
	install_pkg; radios
	mkdir -p /run/red && dpkg-deb -x /stage/red/sparky-stereo-hotspot_0.1.0_amd64.deb /run/red
	printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=48\n' "$SCEN" | SPARKY_STEREO_PROBLEMS_CATALOG=/run/red/usr/lib/systemd/catalog /run/red/usr/bin/sparky-stereo-hotspot start --iface wlan0 >"$R/red-48.txt" 2>&1
	check "red: 0.1.0 asks 48 at 80 MHz, which fails (and reads reason 0)" grep -q "^the card did not start the access point 80 MHz wide on channel 48 (NetworkManager's reason 0, none)" "$R/red-48.txt"
	/run/red/usr/bin/sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; sleep 4
	hs_start x start-48.txt 48
	cat "$R/start-48.txt" >>"$LOG"
	check "48 is started at 20 MHz at once" grep -qx "width=20" "$R/start-48.txt"
	check "no failed wide start" sh -c '! grep -q "did not start the access point" "$R/start-48.txt"'
	check "served on 48 at 20 MHz" ap_is "48 20"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; sleep 4
	hs_start x start-161.txt 161
	check "161 (the upper member of its pair) is started at 20 MHz and served so" sh -c 'grep -qx "width=20" "$R/start-161.txt" && iw dev wlan0 info | grep -q "channel 161 (5805 MHz), width: 20 MHz"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; sleep 4
	hs_start x start-157.txt 157
	check "157 (the lower member) keeps 80 MHz and is served so" sh -c 'grep -qx "width=80" "$R/start-157.txt" && iw dev wlan0 info | grep -q "channel 157 (5785 MHz), width: 80 MHz"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
reasonip)
	# a start that fails in NetworkManager itself: no dnsmasq, so the shared mode gets no address (ip-config-unavailable)
	install_pkg; radios
	mv /usr/sbin/dnsmasq /usr/sbin/dnsmasq.away
	mkdir -p /run/red && dpkg-deb -x /stage/red/sparky-stereo-hotspot_0.1.0_amd64.deb /run/red
	printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=0\n' "$SCEN" | SPARKY_STEREO_PROBLEMS_CATALOG=/run/red/usr/lib/systemd/catalog /run/red/usr/bin/sparky-stereo-hotspot start --iface wlan0 >"$R/red-start.txt" 2>&1
	echo "exit $?" >>"$R/red-start.txt"
	sleep 4
	hs_start x start.txt
	cat "$R/start.txt" >>"$LOG"
	journalctl -b --no-pager -u NetworkManager | grep -E "failed \(reason" | tail -3 >"$R/nm-failed.txt"
	say "NetworkManager says: $(tail -1 "$R/nm-failed.txt" | cut -c1-200)"
	check "red: 0.1.0's failed start names reason 0" grep -q "NetworkManager's reason 0 (none)" "$R/red-start.txt"
	check "the failed start's reason comes from the signal" grep -q "^say=The hotspot could not start: NetworkManager's reason 5 (ip-config-unavailable) on channel" "$R/start.txt"
	mv /usr/sbin/dnsmasq.away /usr/sbin/dnsmasq
	;;
*)
	say "unknown scenario $SCEN"
	;;
esac
say "PROOF $SCEN end $(date -u +%FT%TZ)"
end_guest
