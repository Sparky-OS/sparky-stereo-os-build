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
	radios
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 >"$R/medium.log" 2>&1 &
	sleep 1
	# red, before the package: the hotspot stays where no device can join, and nothing is said
	plasma_nm_start 0 a >"$R/red-start.txt" 2>&1; wait_for 30 is_ap; ap_channel >"$R/red-channel.txt"
	say "red: phone tries (answers lost): $(phone_join "hs-$SCEN" test-pass-1016 40)"
	phone_leave
	check "red: without the package nothing is said when no device could join" not has_problem no-join
	check "red: and the hotspot stays on the same channel" test "$(ap_channel)" = "$(cat "$R/red-channel.txt")"
	nmcli connection down id "hs-$SCEN" >/dev/null 2>&1 || :; wait_for 15 not is_ap; sleep 3
	install_pkg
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
	radios
	# red, before the package: plasma-nm's request (band a at best, no channel) gets NetworkManager's own pick
	plasma_nm_start 0 a >"$R/red-start.txt" 2>&1; wait_for 30 is_ap; ap_channel >"$R/red-channel.txt"
	check "red: without the package no channel can be asked: NetworkManager picks one of 36 to 48 itself" channel_in 36 48
	nmcli connection down id "hs-$SCEN" >/dev/null 2>&1 || :; wait_for 15 not is_ap; sleep 3
	install_pkg
	python3 -I /run/kit-copy/guest/hwsim_medium.py drop-auth 42:00:00:00:00:00 1.0 5785 >"$R/medium.log" 2>&1 &
	far_ap 1 157 20; sleep 4
	# the precondition, checked before the start (every frame goes through the medium here): NetworkManager hears the
	# other network on 157
	check "precondition: another network is heard on 157" wait_for 60 sh -c 'nmcli -t -f CHAN device wifi list --rescan yes ifname wlan0 2>/dev/null | grep -qx 157'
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
	radios
	useradd -m tester
	# red, before the package: plasma-nm's request from a person outside netdev needs an administrator (no agent here)
	runuser -u tester -- bash -c "$(declare -f plasma_nm_start); SCEN=$SCEN plasma_nm_start 0 a" >"$R/red-start.txt" 2>&1
	check "red: without the package a person's start is refused by polkit (it would ask an administrator)" grep -qi "permission\|not authorized\|insufficient" "$R/red-start.txt"
	install_pkg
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
	check "pkexec's entry refuses anything but start, stop and cable" grep -qx "exit 2" "$R/refused.txt"
	runuser -u tester -- pkexec /usr/libexec/sparky-stereo-hotspot/pkexec-hotspot cable check >"$R/refused-check.txt" 2>&1
	echo "exit $?" >>"$R/refused-check.txt"
	check "and cable only as itself (cable check runs unprivileged, not here)" grep -qx "exit 2" "$R/refused-check.txt"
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
	radios; uplink
	systemctl start firewalld.service
	wait_for 30 sh -c 'firewall-cmd --state | grep -qx running'
	# red, before the package: a hotspot comes up and nothing tells the person that firewalld is on
	plasma_nm_start 0 a >"$R/red-start.txt" 2>&1; wait_for 30 is_ap; sleep 5
	check "red: without the package nothing is said about firewalld" not has_problem firewall
	nmcli connection down id "hs-$SCEN" >/dev/null 2>&1 || :; wait_for 15 not is_ap; sleep 3
	install_pkg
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
	radios; uplink
	ufw --force enable >"$R/ufw-enable.txt" 2>&1
	# red, before the package: a hotspot comes up and nothing tells the person that ufw is on
	plasma_nm_start 0 a >"$R/red-start.txt" 2>&1; wait_for 30 is_ap; sleep 5
	check "red: without the package nothing is said about ufw" not has_problem firewall
	nmcli connection down id "hs-$SCEN" >/dev/null 2>&1 || :; wait_for 15 not is_ap; sleep 3
	install_pkg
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
	# 0.1.4: the cable is its own sentence, said only when it can carry the link here (this guest has rndis_host and cdc_ncm)
	check "no channel in common: said" grep -qx "say=No compatible Wi-Fi: the device that asked and this computer's Wi-Fi card have no channel in common that the hotspot can use." "$R/none.txt"
	check "no channel in common: then the USB cable, which can carry the link here" sh -c 'grep -qx "say=Connect the device with its USB cable and turn on USB tethering on it: this computer takes the link over the cable." "$1" && grep -qx "cable=possible" "$1"' sh "$R/none.txt"
	check "nothing started on a guess" not is_ap
	check "kept by the problems engine" has_problem no-compatible
	start_with unknown.txt sparky-stereo-hotspot "device-channels="
	check "a device that could not say: exit 3" grep -qx "exit 3" "$R/unknown.txt"
	check "a device that could not say: said" grep -qx "say=No compatible Wi-Fi: the device that asked could not say which Wi-Fi channels it can use, so the hotspot was not started on a guess." "$R/unknown.txt"
	check "a device that could not say: then the USB cable, which can carry the link here" sh -c 'grep -qx "say=Connect the device with its USB cable and turn on USB tethering on it: this computer takes the link over the cable." "$1" && grep -qx "cable=possible" "$1"' sh "$R/unknown.txt"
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
lifecycle)
	# found by the main session on the station and the A10 with 0.1.3 (review 2): an upgrade left the life on the old
	# program; status after a stop said "The hotspot is on channel N"; the applet's "Last start:" after a refused
	# start said the start before it. Red on the program of 0.1.3 (the stage the station got), green on 0.1.4
	radios; uplink
	mkdir -p /run/old && dpkg-deb -x /stage/old/sparky-stereo-hotspot_0.1.3_amd64.deb /run/old
	old_status() { SPARKY_STEREO_PROBLEMS_CATALOG=/run/old/usr/lib/systemd/catalog /run/old/usr/bin/sparky-stereo-hotspot status --iface wlan0; }
	life_pid() { systemctl show -p MainPID --value sparky-stereo-hotspot@wlan0.service; }
	dpkg -i /stage/red/sparky-stereo-hotspot_0.1.0_amd64.deb >"$R/install-0.1.0.txt" 2>&1
	hs_start x start.txt
	check "0.1.0's hotspot is up with its life" wait_for 15 unit_active
	pid0=$(life_pid)
	dpkg -i /stage/old/sparky-stereo-hotspot_0.1.3_amd64.deb >"$R/upgrade-0.1.3.txt" 2>&1
	sleep 3
	pid1=$(life_pid)
	say "red: the life's process before the upgrade $pid0, after 0.1.3's $pid1, its program $(readlink /proc/"$pid1"/exe)"
	check "red: 0.1.3's upgrade leaves the life on the old program (the same process, its program deleted)" sh -c "[ '$pid0' = '$pid1' ] && readlink /proc/$pid1/exe | grep -q '(deleted)'"
	# the stage's own package (0.1.4 when this case was written; any later one keeps the rule)
	cur=$(ls /stage/sparky-stereo-hotspot_*_amd64.deb | tail -n1)
	dpkg -i "$cur" >"$R/upgrade-current.txt" 2>&1
	check "the upgrade to the stage's package ($(basename "$cur")) ends well" dpkg-query -W -f='${Status} ${Version}' sparky-stereo-hotspot
	wait_for 15 unit_active
	pid2=$(life_pid)
	say "green: the life's process after the upgrade to $(basename "$cur") $pid2, its program $(readlink /proc/"$pid2"/exe)"
	check "green: the upgrade starts the life again (another process)" sh -c "[ '$pid2' != '$pid1' ] && [ '$pid2' != 0 ]"
	check "green: the life runs the new program" sh -c "readlink /proc/$pid2/exe | grep -qx /usr/bin/sparky-stereo-hotspot"
	check "green: the hotspot stayed up through the upgrade" is_ap
	check "green: Docker's chain holds the hotspot's two rules again" wait_for 10 rules_are 2
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	phone_ping green
	check "green: after the upgrade the phone reaches the internet through the hotspot" grep -q " 0% packet loss" "$R/ping-green.txt"
	phone_leave
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-up.txt" 2>&1
	check "status while up: state=up and the choice" sh -c 'grep -qx "state=up" "$R/status-up.txt" && grep -q "^say=The hotspot is on channel 165" "$R/status-up.txt"'
	sparky-stereo-hotspot stop --iface wlan0 >"$R/stop.txt" 2>&1
	wait_for 15 not is_ap; wait_for 15 not unit_active
	old_status >"$R/red-status-stopped.txt" 2>&1
	check "red: 0.1.3's status after a stop says the hotspot is on its channel" grep -q "^say=The hotspot is on channel 165" "$R/red-status-stopped.txt"
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-stopped.txt" 2>&1
	check "green: status after a stop: state=stopped" grep -qx "state=stopped" "$R/status-stopped.txt"
	check "green: it says the hotspot is off, and where it was" grep -qx "say=The hotspot was on channel 165, 20 MHz wide; it is off now." "$R/status-stopped.txt"
	check "green: the last start's lines apart" grep -qx "channel=165" "$R/status-stopped.txt"
	check "green: no sentence says it is on a channel now" sh -c '! grep -q "^say=The hotspot is on channel" "$R/status-stopped.txt"'
	hs_start x refused.txt 52
	check "a start on channel 52 (radar here) is refused" sh -c 'grep -q "^say=The hotspot could not start: this card cannot serve a hotspot on channel 52 here." "$R/refused.txt" && ! grep -qx "exit 0" "$R/refused.txt"'
	old_status >"$R/red-status-refused.txt" 2>&1
	check "red: 0.1.3's status after the refusal says the start before it" grep -q "^say=The hotspot is on channel 165" "$R/red-status-refused.txt"
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-refused.txt" 2>&1
	check "green: status after the refusal: state=refused" grep -qx "state=refused" "$R/status-refused.txt"
	check "green: its first sentence (the applet's Last start) is the refusal" sh -c 'grep -m1 "^say=" "$R/status-refused.txt" | grep -q "^say=The hotspot could not start: this card cannot serve a hotspot on channel 52 here."'
	check "green: the refusal's record holds no secret" sh -c '! grep -rq test-pass-1016 /run/sparky-stereo-hotspot'
	hs_start x start-again.txt
	check "a start that works after the refusal" grep -qx "exit 0" "$R/start-again.txt"
	sparky-stereo-hotspot status --iface wlan0 >"$R/status-again.txt" 2>&1
	check "green: the refusal is forgotten once a start works" sh -c 'grep -qx "state=up" "$R/status-again.txt" && ! test -e /run/sparky-stereo-hotspot/wlan0.refused'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
cable)
	# continuation 3, item 4: when no Wi-Fi works for both, the cable carries the link, and it is named only when it will
	radios; uplink
	mkdir -p /run/old && dpkg-deb -x /stage/old/sparky-stereo-hotspot_0.1.3_amd64.deb /run/old
	install_pkg
	rel=$(uname -r)
	# the cable named only when it can work: hide the running kernel's modules (nothing of the drivers is loaded yet)
	mkdir -p /run/empty-modules
	mount --bind /run/empty-modules "/lib/modules/$rel"
	printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=0\ndevice-channels=52 56\n' "$SCEN" | SPARKY_STEREO_PROBLEMS_CATALOG=/run/old/usr/lib/systemd/catalog /run/old/usr/bin/sparky-stereo-hotspot start --iface wlan0 >"$R/red-nocable.txt" 2>&1
	echo "exit $?" >>"$R/red-nocable.txt"
	check "red: 0.1.3 names the cable though this kernel has no driver for it" sh -c 'grep -q "Connect the device with its USB cable" "$R/red-nocable.txt" && grep -qx "exit 3" "$R/red-nocable.txt"'
	printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=0\ndevice-channels=52 56\n' "$SCEN" | sparky-stereo-hotspot start --iface wlan0 >"$R/nocable.txt" 2>&1
	echo "exit $?" >>"$R/nocable.txt"
	check "green: no Wi-Fi in common and no cable driver: both said, the cable not offered" sh -c 'grep -q "^say=No compatible Wi-Fi" "$R/nocable.txt" && grep -q "^say=The USB cable cannot carry the link on this computer either: its kernel has no driver" "$R/nocable.txt" && grep -qx "cable=impossible" "$R/nocable.txt" && ! grep -q "Connect the device with its USB cable" "$R/nocable.txt" && grep -qx "exit 3" "$R/nocable.txt"'
	sparky-stereo-hotspot cable check >"$R/check-nodriver.txt" 2>&1; echo "exit $?" >>"$R/check-nodriver.txt"
	check "green: cable check says it cannot, exit 4" sh -c 'grep -qx "exit 4" "$R/check-nodriver.txt" && grep -qx "cable=impossible" "$R/check-nodriver.txt"'
	umount "/lib/modules/$rel"
	printf 'ssid=hs-%s\npsk=test-pass-1016\nchannel=0\ndevice-channels=52 56\n' "$SCEN" | sparky-stereo-hotspot start --iface wlan0 >"$R/cable-offered.txt" 2>&1
	echo "exit $?" >>"$R/cable-offered.txt"
	check "green: with the drivers the cable is offered after the Wi-Fi sentence" sh -c 'grep -q "^say=Connect the device with its USB cable and turn on USB tethering on it" "$R/cable-offered.txt" && grep -qx "cable=possible" "$R/cable-offered.txt"'
	systemctl stop NetworkManager
	sparky-stereo-hotspot cable check >"$R/check-nonm.txt" 2>&1; echo "exit $?" >>"$R/check-nonm.txt"
	check "green: without NetworkManager the cable is not offered either" sh -c 'grep -qx "exit 4" "$R/check-nonm.txt" && grep -q "NetworkManager does not answer" "$R/check-nonm.txt"'
	systemctl start NetworkManager; sleep 5
	ip route show default >"$R/route-before.txt"
	# this guest's NetworkManager manages wlan0 only (guest-build.sh): a USB network it does not manage is said, not taken
	gadget_up rndis
	hostif=$(cable_hostif); say "the phone's USB network here: $hostif ($(basename "$(readlink -f /sys/class/net/$hostif/device/driver)"))"
	sparky-stereo-hotspot cable >"$R/cable-unmanaged.txt" 2>&1; echo "exit $?" >>"$R/cable-unmanaged.txt"
	check "green: a USB network NetworkManager does not manage is said, not taken" sh -c 'grep -qx "cable=unmanaged" "$R/cable-unmanaged.txt" && grep -q "^say=NetworkManager does not manage '"$hostif"'" "$R/cable-unmanaged.txt"'
	gadget_down
	# as a system has it: NetworkManager manages a phone's USB network (Debian's default manages every wired device; here
	# only the two phone drivers, so the guest's own QEMU network card and the veth uplink stay outside it)
	printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0,except:driver:rndis_host,except:driver:cdc_ncm\n' >/etc/NetworkManager/conf.d/95-hs1016-cable.conf
	systemctl restart NetworkManager; sleep 5
	# a USB network that carries this computer's internet and does not announce itself metered (a dock's): not taken
	gadget_up rndis plain
	hostif=$(cable_hostif)
	wait_for 40 default_via "$hostif"
	timeout 20 sparky-stereo-hotspot cable >"$R/cable-dock.txt" 2>&1; echo "exit $?" >>"$R/cable-dock.txt"
	check "green: a USB network carrying this computer's internet, not announced as a phone's, is said and not taken" sh -c 'grep -q "^say=The USB network '"$hostif"' carries this computer'"'"'s internet and did not say it is a phone'"'"'s" "$R/cable-dock.txt" && ! nmcli -t -f NAME connection show --active | grep -q "^Phone cable"'
	gadget_down; sleep 3
	# red: the phone's tethering met by NetworkManager's own automatic wired profile
	gadget_up rndis
	hostif=$(cable_hostif)
	wait_for 40 default_via "$hostif"
	ip route show default >"$R/red-routes.txt"; nmcli -t -f NAME,DEVICE connection show --active >"$R/red-active.txt"
	check "red: NetworkManager's automatic profile makes the phone this computer's default route" default_via "$hostif"
	# green: the cable verb takes the device's USB network as the link only
	sparky-stereo-hotspot cable >"$R/cable.txt" 2>&1; echo "exit $?" >>"$R/cable.txt"
	cat "$R/cable.txt" >>"$LOG"
	check "green: the cable comes up" sh -c 'grep -qx "cable=up" "$R/cable.txt" && grep -qx "exit 0" "$R/cable.txt"'
	check "green: it says where the device is and that this computer keeps its internet" grep -q "^say=The USB cable carries the link: the device is reached on $hostif at 192.168.42.129, and this computer keeps its own internet.$" "$R/cable.txt"
	nmcli -t -f NAME,DEVICE connection show --active >"$R/green-active.txt"; ip route show default >"$R/green-routes.txt"
	check "green: the cable profile is the one on the device" grep -q "^Phone cable ($hostif):$hostif$" "$R/green-active.txt"
	check "green: no default route through the phone" not default_via "$hostif"
	check "green: this computer's own default route is as before" sh -c 'grep -v "dev '"$hostif"'" "$R/green-routes.txt" | cmp -s - "$R/route-before.txt"'
	check "green: the cable is metered (the phone's data)" sh -c "nmcli -g GENERAL.METERED device show $hostif | grep -q '^yes'"
	check "green: this computer reaches the phone over the cable" ping -c 2 -W 2 192.168.42.129
	pcaddr=$(ip -4 -o addr show dev "$hostif" | awk '{print $4}' | cut -d/ -f1)
	python3 -I -c 'import socket,sys; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("0.0.0.0",1716)); s.listen(1); s.settimeout(20); c,a=s.accept(); c.sendall(b"kdeconnect-port-reached\n"); c.close()' &
	sleep 1
	ip netns exec phone timeout 10 bash -c "exec 3<>/dev/tcp/$pcaddr/1716; head -n1 <&3" >"$R/phone-reach.txt" 2>&1
	check "green: the phone reaches this computer's KDE Connect port over the cable" grep -qx "kdeconnect-port-reached" "$R/phone-reach.txt"
	gadget_down
	wait_for 20 sh -c '! nmcli -t -f NAME connection show | grep -q "^Phone cable"'
	check "green: unplugged, the cable's profile is gone (it was volatile)" sh -c '! nmcli -t -f NAME connection show | grep -q "^Phone cable"'
	# Android's newer tethering function (NCM), plugged while the verb waits
	( sleep 6; gadget_up ncm ) &
	sparky-stereo-hotspot cable >"$R/cable-ncm.txt" 2>&1; echo "exit $?" >>"$R/cable-ncm.txt"
	wait
	hostif=$(cable_hostif)
	check "green: NCM (cdc_ncm), plugged while waiting: the cable comes up, no default route through it" sh -c 'grep -qx "cable=up" "$R/cable-ncm.txt" && ! ip route show default | grep -q "dev '"$hostif"'"'
	gadget_down
	;;
nmwidth)
	# continuation 3, item 1: the width where it is born. NetworkManager 1.58 asks the secondary channel above only, so
	# the upper member of a 40 MHz pair is served 20 MHz wide or not at all; the edition's network-manager asks below
	install_pkg; radios
	nmcli -g VERSION general | sed 's/^/NetworkManager here: /' >>"$LOG"; dpkg-query -W -f='${Version}\n' network-manager >"$R/nm-before.txt"
	for cw in "161 40" "161 80" "48 40" "48 80"; do
		set -- $cw
		nm_ap "$1" "$2"; ap_channel >"$R/red-$1-$2.txt"
		say "red, Debian's network-manager $(cat "$R/nm-before.txt"): channel $1 asked at $2 MHz, served: $(cat "$R/red-$1-$2.txt")"
		check "red: Debian's NetworkManager does not serve channel $1 $2 MHz wide" sh -c '[ "$(cat "$R/red-'"$1"'-'"$2"'.txt")" != "'"$1 $2"'" ]'
		ap_off
	done
	check "red: Debian's NetworkManager refuses channel 177 for a profile" sh -c '! nmcli connection add type wifi ifname wlan0 con-name hs1016-177 ssid x mode ap 802-11-wireless.band a 802-11-wireless.channel 177 >"$R/red-177.txt" 2>&1 && grep -q "not a valid channel" "$R/red-177.txt"'
	# the edition's network-manager, the stage
	dpkg -i /stage/nm/*.deb >"$R/install-nm.txt" 2>&1; echo "exit $?" >>"$R/install-nm.txt"
	systemctl restart NetworkManager; wait_for 30 sh -c 'nmcli -t general status >/dev/null 2>&1'; sleep 3
	dpkg-query -W -f='${Version}\n' network-manager >"$R/nm-after.txt"
	check "the edition's network-manager is installed" grep -q "+stereo3d" "$R/nm-after.txt"
	for cw in "161 40" "161 80" "48 40" "48 80"; do
		set -- $cw
		nm_ap "$1" "$2"; ap_channel >"$R/green-$1-$2.txt"
		say "green, network-manager $(cat "$R/nm-after.txt"): channel $1 asked at $2 MHz, served: $(cat "$R/green-$1-$2.txt")"
		check "green: channel $1 is served $2 MHz wide" grep -qx "$1 $2" "$R/green-$1-$2.txt"
		ap_off
	done
	check "green: channel 177 is a valid channel for a profile" nmcli connection add type wifi ifname wlan0 con-name hs1016-177 autoconnect no ssid x mode ap 802-11-wireless.band a 802-11-wireless.channel 177
	nmcli connection delete hs1016-177 >/dev/null 2>&1 || :
	# the engine asks the width itself now, and still reads back what is served
	hs_start x start-161.txt 161
	cat "$R/start-161.txt" >>"$LOG"
	check "green: the engine knows this network-manager asks below" grep -qx "network-manager=secondary-below" "$R/start-161.txt"
	check "green: the engine starts 161 at 80 MHz and it is served so" sh -c 'grep -qx "width=80" "$R/start-161.txt" && iw dev wlan0 info | grep -q "channel 161 (5805 MHz), width: 80 MHz"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; sleep 4
	hs_start x start-48.txt 48
	check "green: the engine starts 48 at 80 MHz and it is served so" sh -c 'grep -qx "width=80" "$R/start-48.txt" && iw dev wlan0 info | grep -q "channel 48 (5240 MHz), width: 80 MHz"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
restart-keeps)
	# continuation 6, item 1: what a restart of NetworkManager keeps, for each way a hotspot starts, with the package
	# in the stage (0.1.4 for the measurement): the profile, its secret, whether NetworkManager brings it up by itself,
	# what the dispatcher says, and whether a unit NetworkManager.service wants runs at the restart
	install_pkg; radios; uplink
	disp_log_on; probe_unit_on
	dpkg-query -W -f='sparky-stereo-hotspot ${Version}, network-manager ' sparky-stereo-hotspot >>"$LOG"; dpkg-query -W -f='${Version}\n' network-manager >>"$LOG"
	way() { # way NAME: after the restart, a person's minute, then what is there
		local n=$1
		say "MEASURE $n before: ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) phone=$(phone_state)"
		nm_profiles "$n-before"
		nm_restart "$n"
		sleep 60
		nm_profiles "$n-after"
		say "MEASURE $n after: ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) phone=$(phone_state) probe-runs=$(grep -c 'probe ran' /run/hs1016-probe.log 2>/dev/null)"
		sparky-stereo-hotspot status --iface wlan0 >"$R/status-$n.txt" 2>&1
		say "MEASURE $n status: $(grep -m1 '^state=' "$R/status-$n.txt") $(grep -m1 '^say=' "$R/status-$n.txt")"
		problems >"$R/problems-$n.json"
		say "MEASURE $n problems kept: $(python3 -I -c 'import json,sys; print(" ".join(r.get("key","") for r in json.load(open(sys.argv[1]))) or "none")' "$R/problems-$n.json" 2>/dev/null)"
	}
	# 1. the network applet's button: the engine's start (a profile of the engine's, the password on standard input)
	hs_start x way1-start.txt
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	way button
	check "button: after the restart the hotspot is off" not is_ap
	check "button: the engine's profile is gone" sh -c '! nmcli -t -f UUID connection show | grep -qx "$(grep "^uuid=" "$R/way1-start.txt" | cut -d= -f2)"'
	phone_leave; hotspot_off
	# 2. a device's request through the KDE Connect plugin: the same start with the device's channels
	printf 'ssid=%s\npsk=%s\nchannel=0\ndevice-channels=36 40 44 48 149 153 157 161 165\n' "hs-$SCEN" test-pass-1016 | sparky-stereo-hotspot start --iface wlan0 >"$R/way2-start.txt" 2>&1
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	way device
	check "device: after the restart the hotspot is off" not is_ap
	phone_leave; hotspot_off
	# 3. a saved profile a person made and brought up: autoconnect yes (nmcli's default) and no (as nmcli's own
	# "device wifi hotspot" makes it)
	for ac in yes no; do
		nmcli connection add type wifi ifname wlan0 con-name "hs-saved-$ac" autoconnect "$ac" ssid "hs-$SCEN" mode ap 802-11-wireless.band a \
			802-11-wireless.channel 157 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/saved-$ac.txt" 2>&1
		nmcli connection up "hs-saved-$ac" >>"$R/saved-$ac.txt" 2>&1
		wait_for 15 unit_active
		say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
		way "saved-autoconnect-$ac"
		phone_leave; hotspot_off
	done
	# 4. another program's volatile hotspot (the published plasma-nm's request; here with the password held by
	# NetworkManager, since no agent runs in this guest)
	plasma_nm_start 0 a >"$R/way4-start.txt" 2>&1
	wait_for 30 is_ap; wait_for 15 unit_active
	way volatile-other
	hotspot_off
	# 5. the button's hotspot through the real upgrade: Debian's network-manager to the edition's (its postinst)
	hs_start x way5-start.txt
	wait_for 15 unit_active
	rm -f /usr/sbin/policy-rc.d
	echo "$(date +%s.%N) upgrade" >>/run/hs1016-dispatcher.log
	dpkg -i /stage/nm/*.deb >"$R/upgrade-nm.txt" 2>&1; echo "exit $?" >>"$R/upgrade-nm.txt"
	wait_for 30 sh -c 'nmcli -t general status >/dev/null 2>&1'; sleep 60
	say "MEASURE upgrade after: network-manager $(dpkg-query -W -f='${Version}' network-manager) ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) probe-runs=$(grep -c 'probe ran' /run/hs1016-probe.log 2>/dev/null)"
	nm_profiles upgrade-after
	cp /run/hs1016-dispatcher.log "$R/dispatcher.log"; cp /run/hs1016-probe.log "$R/probe.log" 2>/dev/null
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot@*' >"$R/life-journal.txt"
	check "no secret in the dispatcher's log" sh -c '! grep -q test-pass-1016 "$R/dispatcher.log"'
	check "no secret in the measured profile lines" sh -c '! grep -q test-pass-1016 "$R/profiles.txt"'
	;;
restart)
	# continuation 6, item 2: a hotspot that was up when NetworkManager restarted comes back with the same choice and
	# says so; where it cannot, the person is told at once; a stop is never undone. Red: 0.1.4 in the same guest
	radios; uplink
	disp_log_on
	dpkg -i /stage/red/sparky-stereo-hotspot_0.1.4_amd64.deb >"$R/install-0.1.4.txt" 2>&1
	hs_start x red-start.txt
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	nm_restart red; sleep 45
	check "red: 0.1.4: after NetworkManager restarted the hotspot is off" not is_ap
	check "red: 0.1.4: the phone is not back" not phone_rejoined
	check "red: 0.1.4: nothing is said (no problem kept)" none_kept
	install_pkg
	dpkg-query -W -f='green: sparky-stereo-hotspot ${Version}\n' sparky-stereo-hotspot >>"$LOG"
	# 1. the network applet's button, Automatic; another network takes 165 before the restart: measured again
	hs_start x start-auto.txt
	cat "$R/start-auto.txt" >>"$LOG"
	check "button: the start comes up on 165" grep -qx "channel=165" "$R/start-auto.txt"
	wait_for 15 unit_active
	uuid=$(sed -n 's/^uuid=//p' "$R/start-auto.txt")
	nm_profiles button-up
	check "button: the profile is in NetworkManager's memory, the file in /run where 0.1.4's volatile one was" run_profile "$uuid"
	check "button: phone joined" wait_for 30 phone_rejoined
	far_ap 1 165 20; sleep 3
	nm_restart button
	check "button: the hotspot comes back by itself" wait_for 90 is_ap
	check "button: Automatic measured again: 165 is covered now, so 161" wait_for 10 channel_is 161
	check "button: said: NetworkManager restarted; the hotspot is on again on channel 161." wait_for 30 problem_has back "^NetworkManager restarted; the hotspot is on again on channel 161.$"
	check "button: its life is back" wait_for 15 unit_active
	check "button: Docker's two rules are back" wait_for 10 rules_are 2
	check "button: the phone rejoined by itself" wait_for 60 phone_rejoined
	phone_ping button
	check "button: the phone reaches the internet again" grep -q " 0% packet loss" "$R/ping-button.txt"
	check "button: no return marker left" not test -e /run/sparky-stereo-hotspot/wlan0.return
	nm_profiles button-back
	far_stop 1
	# a stop by the person (the engine's stop: the pkexec entry, the casting device's end) is never undone
	sparky-stereo-hotspot stop --iface wlan0 >"$R/stop-person.txt" 2>&1
	wait_for 15 not is_ap
	check "stop: the profile, and its password, left NetworkManager" wait_for 15 not run_profile "$uuid"
	check "stop: the sentence ends with the hotspot" wait_for 15 no_problem back
	nm_restart after-stop; sleep 40
	check "stop: never undone by a restart" not is_ap
	check "stop: nothing is said" none_kept
	# the network applet's stop (plasma-nm deactivates the active connection through NetworkManager)
	hs_start x start-applet.txt
	wait_for 15 unit_active
	nmcli connection down uuid "$uuid" >"$R/stop-applet.txt" 2>&1
	wait_for 15 not is_ap
	check "applet's stop: the dispatcher forgets the profile" wait_for 15 not run_profile "$uuid"
	nm_restart after-applet-stop; sleep 40
	check "applet's stop: never undone by a restart" not is_ap
	# 2. the person's channel is kept
	hs_start x start-person.txt 157
	wait_for 15 unit_active
	nm_restart person
	check "person's channel: back on 157" wait_for 90 channel_is 157
	check "person's channel: said" wait_for 30 problem_has back "on again on channel 157.$"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 3. a device's request through KDE Connect's plugin: the channels it named are kept
	printf 'ssid=%s\npsk=%s\nchannel=0\ndevice-channels=149 153 157\n' "hs-$SCEN" test-pass-1016 | sparky-stereo-hotspot start --iface wlan0 >"$R/start-device.txt" 2>&1
	check "device: the highest channel it named, 157" grep -qx "channel=157" "$R/start-device.txt"
	wait_for 15 unit_active
	nm_restart device
	check "device: back on 157, never on 165 which it did not name" wait_for 90 channel_is 157
	check "device: said" wait_for 30 problem_has back "on again on channel 157.$"
	check "device: the phone rejoined by itself" wait_for 60 phone_rejoined
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 4. a saved profile a person made: autoconnect no (as nmcli's device wifi hotspot makes it), then yes
	for ac in no yes; do
		nmcli connection add type wifi ifname wlan0 con-name "hs-saved-$ac" autoconnect "$ac" ssid "hs-$SCEN" mode ap 802-11-wireless.band a \
			802-11-wireless.channel 153 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/saved-$ac.txt" 2>&1
		nmcli connection up "hs-saved-$ac" >>"$R/saved-$ac.txt" 2>&1
		wait_for 15 unit_active
		nm_restart "saved-$ac"
		check "saved, autoconnect $ac: back on its own channel 153" wait_for 90 channel_is 153
		check "saved, autoconnect $ac: said" wait_for 30 problem_has back "on again on channel 153.$"
		check "saved, autoconnect $ac: the person's profile is untouched (on disk, still there)" test -e "/etc/NetworkManager/system-connections/hs-saved-$ac.nmconnection"
		hotspot_off
	done
	# 5. another program's volatile hotspot (the published plasma-nm's request): NetworkManager no longer has it
	plasma_nm_start 0 a >"$R/other-start.txt" 2>&1
	wait_for 30 is_ap; wait_for 15 unit_active
	nm_restart other-volatile
	sleep 20
	check "another program's volatile hotspot: cannot come back (off)" not is_ap
	check "another program's volatile hotspot: told at once, with the one thing to do" wait_for 30 problem_has not-back "Turn the hotspot on again.$"
	problem_text not-back >"$R/not-back.txt"
	hs_start x start-after-told.txt
	wait_for 15 unit_active
	check "told: kept until a hotspot is up again" wait_for 15 no_problem not-back
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 6. the person's switch off: stays off, said, the profile forgotten
	sparky-stereo-hotspot set-return off >"$R/set-off.txt" 2>&1
	check "switch: settings say return=off" sh -c 'sparky-stereo-hotspot settings | grep -qx return=off'
	hs_start x start-switch.txt
	wait_for 15 unit_active
	nm_restart switch-off; sleep 40
	check "switch off: the hotspot stays off" not is_ap
	check "switch off: said" wait_for 30 problem_has stays-off "it stays off, as its settings say"
	check "switch off: the profile, and its password, left NetworkManager" not run_profile "$uuid"
	sparky-stereo-hotspot set-return on >/dev/null 2>&1
	check "switch: back on" sh -c 'sparky-stereo-hotspot settings | grep -qx return=on'
	# 7. NetworkManager stopped, and started again a while later
	hs_start x start-stopped.txt
	wait_for 15 unit_active
	echo "$(date +%s.%N) stop" >>/run/hs1016-dispatcher.log
	systemctl stop NetworkManager.service
	check "NetworkManager stopped: said after a minute" wait_for 100 problem_has not-back "has not started again"
	echo "$(date +%s.%N) start" >>/run/hs1016-dispatcher.log
	systemctl start NetworkManager.service
	check "NetworkManager started again: the hotspot comes back with it" wait_for 90 is_ap
	check "NetworkManager started again: said" wait_for 30 problem_has back "on again on channel"
	check "NetworkManager started again: the earlier sentence is gone" no_problem not-back
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 8. the real upgrade: Debian's network-manager to the edition's, its postinst restarting NetworkManager
	hs_start x start-upgrade.txt
	wait_for 15 unit_active
	check "upgrade: phone joined" wait_for 60 phone_rejoined
	rm -f /usr/sbin/policy-rc.d
	echo "$(date +%s.%N) upgrade" >>/run/hs1016-dispatcher.log
	dpkg -i /stage/nm/*.deb >"$R/upgrade-nm.txt" 2>&1; echo "exit $?" >>"$R/upgrade-nm.txt"
	check "upgrade: network-manager is the edition's" sh -c 'dpkg-query -W -f="\${Version}" network-manager | grep -q "+stereo3d"'
	check "upgrade: the hotspot comes back by itself" wait_for 90 is_ap
	check "upgrade: said" wait_for 30 problem_has back "^NetworkManager restarted; the hotspot is on again on channel"
	check "upgrade: the phone rejoined by itself" wait_for 60 phone_rejoined
	phone_ping upgrade
	check "upgrade: the phone reaches the internet again" grep -q " 0% packet loss" "$R/ping-upgrade.txt"
	phone_leave
	problems >"$R/problems.json"
	cp /run/hs1016-dispatcher.log "$R/dispatcher.log"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt"
	check "no line of the hotspot's units holds the secret" sh -c '! grep -q test-pass-1016 "$R/units-journal.txt"'
	check "no file of the hotspot's own holds the secret" sh -c '! grep -rqs test-pass-1016 /run/sparky-stereo-hotspot /var/lib/sparky-stereo-hotspot'
	check "no secret in the measured profile lines" sh -c '! grep -q test-pass-1016 "$R/profiles.txt"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
path)
	# continuation 6, item 3: the internet's path through an uplink NetworkManager does not manage, Docker absent
	radios; uplink
	systemctl stop docker.service docker.socket containerd.service >/dev/null 2>&1
	iptables -w -F; iptables -w -X; iptables -w -t nat -F; iptables -w -t nat -X; iptables -w -P FORWARD ACCEPT
	sysctl -qw net.ipv4.conf.all.forwarding=0
	fwd() { cat /proc/sys/net/ipv4/conf/up0/forwarding; }
	fwd_is() { [ "$(fwd)" = "$1" ]; }
	{ ip route show default; nmcli -t -f DEVICE,STATE device status; } >"$R/before.txt" 2>&1
	check "precondition: the internet goes through up0, which NetworkManager does not manage" sh -c 'ip route show default | grep -q "dev up0" && nmcli -t -f DEVICE,STATE device status | grep -q "^up0:unmanaged"'
	check "precondition: Docker is absent (no daemon, no chain), up0 does not forward" sh -c '! systemctl is-active --quiet docker.service && ! iptables -w -n -L DOCKER-USER >/dev/null 2>&1 && [ "$(cat /proc/sys/net/ipv4/conf/up0/forwarding)" = 0 ]'
	dpkg -i /stage/red/sparky-stereo-hotspot_0.1.4_amd64.deb >"$R/install-0.1.4.txt" 2>&1
	hs_start x red-start.txt
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	phone_ping red
	check "red: 0.1.4: the phone reaches nothing beyond the computer" sh -c '! grep -q " 0% packet loss" "$R/ping-red.txt"'
	check "red: 0.1.4: up0 does not forward" fwd_is 0
	check "red: 0.1.4: nothing is said" none_kept
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; phone_leave
	install_pkg
	hs_start x start.txt
	wait_for 15 unit_active
	check "green: up0 forwards while the hotspot is up" wait_for 15 fwd_is 1
	check "green: the life says what it did" wait_for 10 sh -c 'journalctl -b --no-pager -u sparky-stereo-hotspot@wlan0.service | grep -q "up0 carries this computer.s internet and nothing manages it"'
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	phone_ping green
	check "green: the phone reaches the internet" grep -q " 0% packet loss" "$R/ping-green.txt"
	check "green: nothing is kept (it works)" no_problem path
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; phone_leave
	check "green: up0 has its forwarding back when the hotspot stops" wait_for 15 fwd_is 0
	check "green: no record left" not test -e /run/sparky-stereo-hotspot/forwarding
	# NetworkManager manages the uplink: its own rule decides (ipv4.forwarding no: said; auto: it forwards, nothing said)
	printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0,except:interface-name:up0\n' >/etc/NetworkManager/conf.d/95-hs1016-path.conf
	ip addr flush dev up0
	nmcli general reload >/dev/null 2>&1; sleep 3
	nmcli connection add type ethernet ifname up0 con-name hs-up0 ipv4.method manual ipv4.addresses 198.51.100.2/24 ipv4.gateway 198.51.100.1 \
		ipv6.method disabled ipv4.forwarding no >"$R/up0-profile.txt" 2>&1
	nmcli connection up hs-up0 >>"$R/up0-profile.txt" 2>&1
	up0_managed_no() { nmcli -t -f DEVICE,STATE device status | grep "^up0:"; nmcli -g ipv4.forwarding connection show hs-up0; nmcli -t -f DEVICE,STATE device status | grep -q "^up0:connected$" && nmcli -g ipv4.forwarding connection show hs-up0 | grep -qxE "no|0"; }
	check "precondition: NetworkManager manages up0 with a profile saying ipv4.forwarding no" wait_for 20 up0_managed_no
	up0_managed_no >"$R/up0-managed.txt" 2>&1
	hs_start x start-managed-no.txt
	wait_for 15 unit_active
	check "managed, ipv4.forwarding no: up0 does not forward (NetworkManager's setting, kept)" fwd_is 0
	check "managed, ipv4.forwarding no: said, with the one setting" wait_for 20 problem_has path "ipv4.forwarding no"
	problem_text path >"$R/said-managed.txt"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	check "managed: the sentence ends with the hotspot" wait_for 15 no_problem path
	nmcli connection modify hs-up0 ipv4.forwarding auto >/dev/null 2>&1; nmcli connection up hs-up0 >/dev/null 2>&1; sleep 3
	hs_start x start-managed-auto.txt
	wait_for 15 unit_active
	check "managed, auto: NetworkManager makes up0 forward" wait_for 10 fwd_is 1
	check "managed, auto: nothing said" sh -c 'sleep 8; ! sparky-stereo-problems list --json sparky-stereo-hotspot | grep -q "\"path\""'
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	phone_ping managed-auto
	check "managed, auto: the phone reaches the internet" grep -q " 0% packet loss" "$R/ping-managed-auto.txt"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap; phone_leave
	check "managed, auto: NetworkManager gives up0 its value back" wait_for 15 fwd_is 0
	nmcli connection delete hs-up0 >/dev/null 2>&1; rm -f /etc/NetworkManager/conf.d/95-hs1016-path.conf; nmcli general reload >/dev/null 2>&1; sleep 3
	# systemd-networkd manages the uplink: its setting decides, said
	ip addr flush dev up0; ip link set up0 up
	mkdir -p /run/systemd/network
	printf '[Match]\nName=up0\n\n[Network]\nAddress=198.51.100.2/24\nGateway=198.51.100.1\n' >/run/systemd/network/50-hs1016-up0.network
	systemctl start systemd-networkd.service >"$R/networkd.txt" 2>&1
	idx=$(cat /sys/class/net/up0/ifindex)
	check "precondition: systemd-networkd configured up0" wait_for 30 grep -q "^ADMIN_STATE=configured" "/run/systemd/netif/links/$idx"
	check "precondition: the default route goes through up0 again" wait_for 10 sh -c 'ip route show default | grep -q "dev up0"'
	hs_start x start-networkd.txt
	wait_for 15 unit_active
	check "networkd: up0 does not forward (its manager's setting, kept)" fwd_is 0
	check "networkd: said, with the one setting" wait_for 20 problem_has path "systemd-networkd manages it"
	problem_text path >"$R/said-networkd.txt"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	;;
transition)
	# continuation 6: the round's own upgrade on a machine whose hotspot 0.1.4 started: the engine 0.1.5 and the
	# edition's network-manager installed in one dpkg run with that hotspot up. 0.1.4's profile is volatile, so
	# NetworkManager's restart takes it and its password: it cannot come back, and that is said at once
	radios; uplink
	dpkg -i /stage/red/sparky-stereo-hotspot_0.1.4_amd64.deb >"$R/install-0.1.4.txt" 2>&1
	hs_start x start-0.1.4.txt
	check "0.1.4's hotspot is up" wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	rm -f /usr/sbin/policy-rc.d
	dpkg -i /stage/sparky-stereo-hotspot_*_amd64.deb /stage/nm/*.deb >"$R/upgrade.txt" 2>&1; echo "exit $?" >>"$R/upgrade.txt"
	grep -E "^(Unpacking|Setting up)" "$R/upgrade.txt" | tee -a "$LOG"
	check "the upgrade ends well" grep -qx "exit 0" "$R/upgrade.txt"
	staged=$(dpkg-deb -f /stage/sparky-stereo-hotspot_*_amd64.deb Version)
	check "the stage's package ($staged) and the edition's network-manager are installed" sh -c 'dpkg-query -W -f="\${Version}" sparky-stereo-hotspot | grep -qx "$1" && dpkg-query -W -f="\${Version}" network-manager | grep -q "+stereo3d"' sh "$staged"
	sleep 20
	check "0.1.4's volatile hotspot cannot come back (off)" not is_ap
	check "said at once, with the one thing to do" wait_for 30 problem_has not-back "Turn the hotspot on again.$"
	problem_text not-back >"$R/not-back.txt"
	hs_start x start-0.1.5.txt
	check "turned on again: it works on the stage's package" sh -c 'grep -qx "exit 0" "$R/start-0.1.5.txt"'
	check "the sentence is gone once a hotspot is up" wait_for 15 no_problem not-back
	check "the phone rejoined" wait_for 60 phone_rejoined
	nm_restart after-transition
	check "from now on a restart brings it back" wait_for 90 is_ap
	check "and says so" wait_for 30 problem_has back "on again on channel"
	bash /run/kit-copy/station-step.sh restart wlan0 >"$R/station-restart.txt" 2>&1
	check "the station step's restart: back on a channel, its life, and the sentence" sh -c 'grep -q "^== after .*access point: channel" "$1" && grep -q "^the hotspot.s life: active" "$1" && grep -q "on again on channel" "$1"' sh "$R/station-restart.txt"
	phone_leave
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	check "no line of the hotspot's units holds the secret" sh -c '! grep -q test-pass-1016 "$R/units-journal.txt"'
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	;;
sleep-keeps)
	# continuation 7, item 2: what a suspend and resume, and a crash of NetworkManager (killed, restarted by systemd), do
	# to a hotspot that is up, for each way it starts, with the package in the stage (0.1.5 for the measurement): off or
	# back, said or not, the phone rejoining, the profile, what the dispatcher sees. The phone and the other networks
	# are radios of this same guest, so they sleep with it: a real phone stays awake (said in the report)
	install_pkg; radios; uplink
	disp_log_sleep_on
	dpkg-query -W -f='sparky-stereo-hotspot ${Version}, network-manager ' sparky-stereo-hotspot >>"$LOG"; dpkg-query -W -f='${Version}\n' network-manager >>"$LOG"
	say "MEASURE sleep states: $(cat /sys/power/state) mem_sleep: $(cat /sys/power/mem_sleep 2>/dev/null) rtc wakeup: $(cat /sys/class/rtc/rtc0/device/power/wakeup 2>/dev/null) NetworkManager Restart=$(systemctl show -P Restart NetworkManager.service) RestartUSec=$(systemctl show -P RestartUSec NetworkManager.service)"
	after() { # after NAME: a person's minute after the event, then what is there
		local n=$1
		sleep 60
		nm_profiles "$n-after"
		say "MEASURE $n after: ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) phone=$(phone_state) rules=$(docker_rules) return-unit=$(systemctl is-active sparky-stereo-hotspot-return@wlan0.service)"
		sparky-stereo-hotspot status --iface wlan0 >"$R/status-$n.txt" 2>&1
		say "MEASURE $n status: $(grep -m1 '^state=' "$R/status-$n.txt") $(grep -m1 '^say=' "$R/status-$n.txt")"
		problems >"$R/problems-$n.json"
		say "MEASURE $n problems kept: $(python3 -I -c 'import json,sys; print(" | ".join(r.get("key","")+": "+r.get("text","") for r in json.load(open(sys.argv[1]))) or "none")' "$R/problems-$n.json" 2>/dev/null)"
	}
	before() {
		say "MEASURE $1 before: ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) phone=$(phone_state) rules=$(docker_rules)"
		nm_profiles "$1-before"
	}
	way_up() { # way_up NAME: the hotspot up the way NAME starts it, the phone joined
		case $1 in
		button) hs_start x "start-$1.txt" ;;
		device) printf 'ssid=%s\npsk=%s\nchannel=0\ndevice-channels=36 40 44 48 149 153 157 161 165\n' "hs-$SCEN" test-pass-1016 | sparky-stereo-hotspot start --iface wlan0 >"$R/start-$1.txt" 2>&1 ;;
		saved-yes | saved-no)
			nmcli connection add type wifi ifname wlan0 con-name "hs-$1" autoconnect "${1#saved-}" ssid "hs-$SCEN" mode ap 802-11-wireless.band a \
				802-11-wireless.channel 157 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/start-$1.txt" 2>&1
			nmcli connection up "hs-$1" >>"$R/start-$1.txt" 2>&1 ;;
		volatile-other) plasma_nm_start 0 a >"$R/start-$1.txt" 2>&1 ;;
		esac
		wait_for 30 is_ap; wait_for 15 unit_active
		say "phone ($1): $(phone_join "hs-$SCEN" test-pass-1016 40)"
	}
	way_end() {
		phone_leave; hotspot_off
		sparky-stereo-problems clear --boot --all sparky-stereo-hotspot >/dev/null 2>&1 || sparky-stereo-problems clear --all sparky-stereo-hotspot >>"$R/clear.txt" 2>&1 || :
		say "MEASURE cleared between ways: kept now $(problem_keys)"
	}
	for w in button device saved-yes saved-no volatile-other; do
		way_up "$w"; before "suspend-$w"
		sleep_wake 25 "$w"
		after "suspend-$w"
		way_end
		way_up "$w"; before "crash-$w"
		nm_crash KILL "$w"
		after "crash-$w"
		way_end
	done
	# a crash by a signal that dumps (SEGV), the button's way
	way_up button; before crash-segv-button
	nm_crash SEGV button
	after crash-segv-button
	way_end
	cp /run/hs1016-dispatcher.log "$R/dispatcher.log"
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	journalctl -b --no-pager -k >"$R/kernel.txt"
	journalctl -b --no-pager -u systemd-logind -u systemd-suspend >"$R/sleep-journal.txt"
	check "no secret in the dispatcher's log" sh -c '! grep -q test-pass-1016 "$R/dispatcher.log"'
	check "no secret in the measured profile lines" sh -c '! grep -q test-pass-1016 "$R/profiles.txt"'
	check "no line of the hotspot's units holds the secret" sh -c '! grep -q test-pass-1016 "$R/units-journal.txt"'
	;;
sleep-debug)
	# one wake with the button's hotspot, everything that tells why printed to the console (results do not survive)
	rm -rf /run/stage-copy && cp -r /stage /run/stage-copy && STAGE_DIR=/run/stage-copy
	radios; uplink; disp_log_sleep_on; install_pkg
	hs_start x start.txt; cat "$R/start.txt"
	wait_for 15 unit_active
	sleep_wake 20 debug; sleep 50
	say "DEBUG ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) return=$(systemctl is-active sparky-stereo-hotspot-return@wlan0.service) mark=$(cat /run/sparky-stereo-hotspot/wlan0.return 2>&1 | tr '\n' ' ')"
	sed -E 's/uuid=[0-9a-f-]+/uuid=U/' /run/hs1016-dispatcher.log | tail -8 | while read -r l; do say "DEBUG disp $l"; done
	journalctl -b --no-pager -u 'sparky-stereo-hotspot-return@*' -u NetworkManager-dispatcher | tail -30 | while read -r l; do say "DEBUG j $l"; done
	journalctl -b --no-pager -t sparky-stereo-hotspot -t nm-dispatcher | tail -20 | while read -r l; do say "DEBUG t $l"; done
	say "DEBUG problems $(problem_keys) $(problem_text not-back)"
	;;
sleep)
	# continuation 7, item 2: a hotspot that was up when the computer went to sleep comes back after the wake with the
	# same choice and says so; where it cannot, the person is told at once; a stop is never undone, nor is networking
	# switched off; the wake has its own switch. Red: 0.1.5 in the same guest. Booted with RESULT_DISK=1 (the 9p share
	# does not survive a suspend). The phone and the other networks are radios of this guest and sleep with it
	# the stage is read before the first suspend: the 9p share does not come back from it
	rm -rf /run/stage-copy && cp -r /stage /run/stage-copy && STAGE_DIR=/run/stage-copy
	radios; uplink
	disp_log_sleep_on
	dpkg -i /run/stage-copy/red/sparky-stereo-hotspot_0.1.5_amd64.deb >"$R/install-0.1.5.txt" 2>&1
	hs_start x red-start.txt
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	sleep_wake 25 red; sleep 60
	check "red: 0.1.5: after the wake the hotspot is off" not is_ap
	check "red: 0.1.5: the phone is not back" not phone_rejoined
	check "red: 0.1.5: nothing is said (no problem kept)" none_kept
	phone_leave; hotspot_off
	install_pkg
	dpkg-query -W -f='green: sparky-stereo-hotspot ${Version}\n' sparky-stereo-hotspot >>"$LOG"
	served() { ap_channel | cut -d' ' -f1; }
	# 1. the network applet's button, Automatic
	hs_start x start-auto.txt
	check "button: the start comes up on 165" grep -qx "channel=165" "$R/start-auto.txt"
	wait_for 15 unit_active
	uuid=$(sed -n 's/^uuid=//p' "$R/start-auto.txt")
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	sleep_wake 25 button
	check "button: the hotspot comes back by itself after the wake" wait_for 90 is_ap
	check "button: said: The computer woke from sleep; the hotspot is on again on channel N (the one served)" wait_for 30 sh -c 'sparky-stereo-problems list --json sparky-stereo-hotspot | grep -q "The computer woke from sleep; the hotspot is on again on channel $(iw dev wlan0 info | sed -n "s/.*channel \([0-9]*\) .*/\1/p")\."'
	say "button: back on channel $(served)"
	check "button: its life is back" wait_for 15 unit_active
	check "button: Docker's two rules are back" wait_for 10 rules_are 2
	check "button: the phone rejoined by itself" wait_for 90 phone_rejoined
	phone_ping button
	check "button: the phone reaches the internet again" grep -q " 0% packet loss" "$R/ping-button.txt"
	check "button: no return marker left" not test -e /run/sparky-stereo-hotspot/wlan0.return
	phone_leave
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# the dispatcher late: a script before ours waits 5 s on "down", so the engine hears of it only after the wake (the
	# race measured once without it: the kernel froze 60 ms after the request)
	printf '#!/bin/sh\n[ "$2" = down ] && sleep 5\nexit 0\n' >/etc/NetworkManager/dispatcher.d/00-hs1016-late
	chmod 0755 /etc/NetworkManager/dispatcher.d/00-hs1016-late
	hs_start x start-late.txt
	wait_for 15 unit_active
	sleep_wake 20 late
	check "late dispatcher: the hotspot comes back by itself" wait_for 90 is_ap
	check "late dispatcher: said" wait_for 30 problem_has back "^The computer woke from sleep; the hotspot is on again on channel"
	check "late dispatcher: its \"down\" did reach the engine after the wake" sh -c 'awk "/suspend late/{s=1} s && / event=down /{print \"down\"; exit} s && /woke late/{print \"woke\"; exit}" /run/hs1016-dispatcher.log | grep -qx woke'
	rm -f /etc/NetworkManager/dispatcher.d/00-hs1016-late
	uuid=$(sed -n 's/^uuid=//p' "$R/start-late.txt")
	# a stop by the person is never undone by a sleep
	sparky-stereo-hotspot stop --iface wlan0 >"$R/stop-person.txt" 2>&1
	wait_for 15 not is_ap
	check "stop: the profile, and its password, left NetworkManager" wait_for 15 not run_profile "$uuid"
	check "stop: the sentence ends with the hotspot" wait_for 15 no_problem back
	sleep_wake 20 after-stop; sleep 40
	check "stop: never undone by a sleep" not is_ap
	check "stop: nothing is said" none_kept
	# 2. the person's channel is kept
	hs_start x start-person.txt 157
	wait_for 15 unit_active
	sleep_wake 20 person
	check "person's channel: back on 157" wait_for 90 channel_is 157
	check "person's channel: said" wait_for 30 problem_has back "woke from sleep; the hotspot is on again on channel 157.$"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 3. a device's request through KDE Connect's plugin: the channels it named are kept
	printf 'ssid=%s\npsk=%s\nchannel=0\ndevice-channels=149 153 157\n' "hs-$SCEN" test-pass-1016 | sparky-stereo-hotspot start --iface wlan0 >"$R/start-device.txt" 2>&1
	check "device: the highest channel it named, 157" grep -qx "channel=157" "$R/start-device.txt"
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	sleep_wake 20 device
	check "device: back within the channels it named" wait_for 90 channel_in 149 157
	check "device: said" wait_for 30 problem_has back "woke from sleep; the hotspot is on again on channel 1[45][379].$"
	check "device: the phone rejoined by itself" wait_for 90 phone_rejoined
	phone_leave
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 4. a saved profile a person made: autoconnect no, then yes
	for ac in no yes; do
		nmcli connection add type wifi ifname wlan0 con-name "hs-saved-$ac" autoconnect "$ac" ssid "hs-$SCEN" mode ap 802-11-wireless.band a \
			802-11-wireless.channel 153 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/saved-$ac.txt" 2>&1
		nmcli connection up "hs-saved-$ac" >>"$R/saved-$ac.txt" 2>&1
		wait_for 15 unit_active
		sleep_wake 20 "saved-$ac"
		check "saved, autoconnect $ac: back on its own channel 153" wait_for 90 channel_is 153
		check "saved, autoconnect $ac: said" wait_for 30 problem_has back "woke from sleep; the hotspot is on again on channel 153.$"
		check "saved, autoconnect $ac: the person's profile is untouched (on disk, still there)" test -e "/etc/NetworkManager/system-connections/hs-saved-$ac.nmconnection"
		hotspot_off
	done
	# 5. another program's volatile hotspot: NetworkManager deletes it when it takes it down
	plasma_nm_start 0 a >"$R/other-start.txt" 2>&1
	wait_for 30 is_ap; wait_for 15 unit_active
	sleep_wake 20 other-volatile; sleep 20
	check "another program's volatile hotspot: cannot come back (off)" not is_ap
	check "another program's volatile hotspot: told at once, with the one thing to do" wait_for 30 problem_has not-back "^The computer went to sleep, and NetworkManager took the hotspot down; it cannot come back by itself.*Turn the hotspot on again.$"
	problem_text not-back >"$R/not-back.txt"
	hs_start x start-after-told.txt
	wait_for 15 unit_active
	check "told: kept until a hotspot is up again" wait_for 15 no_problem not-back
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 6. the wake's own switch off: stays off, said, the profile forgotten; the restart's switch is another
	sparky-stereo-hotspot set-wake off >"$R/set-wake-off.txt" 2>&1
	check "switches: settings say return=on and wake=off" sh -c 'sparky-stereo-hotspot settings | tr "\n" " " | grep -qx "return=on wake=off "'
	hs_start x start-switch.txt
	wait_for 15 unit_active
	sleep_wake 20 wake-off; sleep 40
	check "wake switch off: the hotspot stays off" not is_ap
	check "wake switch off: said" wait_for 30 problem_has stays-off "it stays off, as its settings say (“Turn on again after the computer wakes”: off).$"
	check "wake switch off: the profile, and its password, left NetworkManager" not run_profile "$uuid"
	sparky-stereo-hotspot set-wake on >/dev/null 2>&1
	sparky-stereo-hotspot set-return off >/dev/null 2>&1
	check "switches: return=off wake=on" sh -c 'sparky-stereo-hotspot settings | tr "\n" " " | grep -qx "return=off wake=on "'
	hs_start x start-switch2.txt
	wait_for 15 unit_active
	sleep_wake 20 return-off
	check "restart's switch off does not keep a sleep's hotspot off: back" wait_for 90 is_ap
	check "and said" wait_for 30 problem_has back "woke from sleep"
	sparky-stereo-hotspot set-return on >/dev/null 2>&1
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 7. networking switched off by the person (NetworkManager then reads "asleep" too): a stop, never undone
	hs_start x start-netoff.txt
	wait_for 15 unit_active
	nmcli networking off; sleep 20
	check "networking off: the hotspot is off" not is_ap
	check "networking off: no return marked" not test -e /run/sparky-stereo-hotspot/wlan0.return
	nmcli networking on; sleep 40
	check "networking on again: the person's stop is not undone" not is_ap
	check "networking: nothing is said" none_kept
	# the station step's sleep verb, as the main session will run it
	hs_start x start-step.txt; wait_for 15 unit_active
	bash /run/kit-copy/station-step.sh sleep wlan0 20 >"$R/station-sleep.txt" 2>&1
	check "the station step's sleep: woke, back on a channel, its life, and the sentence" sh -c 'grep -q "^== woke" "$1" && grep -q "^== after .*access point: channel" "$1" && grep -q "^the hotspot.s life: active" "$1" && grep -q "woke from sleep; the hotspot is on again" "$1"' sh "$R/station-sleep.txt"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1
	problems >"$R/problems.json"
	cp /run/hs1016-dispatcher.log "$R/dispatcher.log"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt"
	check "no line of the hotspot's units holds the secret" sh -c '! grep -q test-pass-1016 "$R/units-journal.txt"'
	check "no file of the hotspot's own holds the secret" sh -c '! grep -rqs test-pass-1016 /run/sparky-stereo-hotspot /var/lib/sparky-stereo-hotspot'
	;;
crash)
	# continuation 7, item 2: NetworkManager killed or crashed, restarted by systemd (Restart=on-failure): no dispatcher
	# "down" comes; a hotspot that was up comes back with the same choice and says so (the package's drop-in for
	# NetworkManager.service, ExecStopPost nm-stopped); where it cannot, told at once; the restart's switch covers it.
	# Red: 0.1.5 in the same guest
	radios; uplink
	disp_log_sleep_on
	dpkg -i /stage/red/sparky-stereo-hotspot_0.1.5_amd64.deb >"$R/install-0.1.5.txt" 2>&1
	hs_start x red-start.txt
	wait_for 15 unit_active
	say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
	nm_crash KILL red; sleep 60
	# measured, not asserted: wpa_supplicant may still serve the access point a while after NetworkManager died, and the
	# phone may stay associated to it, while NetworkManager no longer has it
	say "red: after the kill: ap=$(ap_channel) life=$(systemctl is-active sparky-stereo-hotspot@wlan0.service) rules=$(docker_rules) phone=$(phone_state)"
	check "red: 0.1.5: NetworkManager has no hotspot up" sh -c '! nmcli -t -f TYPE,DEVICE connection show --active | grep -q "wireless:wlan0"'
	check "red: 0.1.5: nothing is said (no problem kept)" none_kept
	phone_leave; hotspot_off
	# 0.1.5's life keeps NetworkManager's old process after the kill, so its own stop may be taken for a restart and its
	# return bring the hotspot back: let that settle before the green
	wait_for 90 sh -c '! systemctl is-active --quiet sparky-stereo-hotspot-return@wlan0.service'; hotspot_off
	install_pkg
	dpkg-query -W -f='green: sparky-stereo-hotspot ${Version}\n' sparky-stereo-hotspot >>"$LOG"
	systemctl show -P ExecStopPost NetworkManager.service >"$R/execstoppost.txt"
	check "NetworkManager's unit runs nm-stopped after it stops" grep -q "sparky-stereo-hotspot nm-stopped" "$R/execstoppost.txt"
	# 1. the network applet's button, Automatic: killed (KILL), then a crash that dumps (SEGV)
	for sig in KILL SEGV; do
		hs_start x "start-$sig.txt"
		wait_for 15 unit_active
		uuid=$(sed -n 's/^uuid=//p' "$R/start-$sig.txt")
		say "phone: $(phone_join "hs-$SCEN" test-pass-1016 30)"
		nm_crash "$sig" "button-$sig"
		check "button, $sig: NetworkManager is back (restarted by systemd)" wait_for 60 sh -c 'nmcli -t general status >/dev/null 2>&1'
		check "button, $sig: the hotspot comes back by itself, NetworkManager serving it" wait_for 90 sh -c 'nmcli -t -f UUID connection show --active | grep -qx "$1"' sh "$uuid"
		check "button, $sig: said: NetworkManager stopped unexpectedly and was started again; the hotspot is on again on channel N" wait_for 30 problem_has back "^NetworkManager stopped unexpectedly and was started again; the hotspot is on again on channel"
		check "button, $sig: the channel said is the one served" sh -c 'sparky-stereo-problems list --json sparky-stereo-hotspot | grep -q "on again on channel $(iw dev wlan0 info | sed -n "s/.*channel \([0-9]*\) .*/\1/p")\."'
		check "button, $sig: its life is back" wait_for 15 unit_active
		check "button, $sig: Docker's two rules" wait_for 10 rules_are 2
		check "button, $sig: the phone rejoined by itself" wait_for 90 phone_rejoined
		phone_ping "button-$sig"
		check "button, $sig: the phone reaches the internet again" grep -q " 0% packet loss" "$R/ping-button-$sig.txt"
		phone_leave
		# the network applet's stop after the return: a stop, never undone
		nmcli connection down uuid "$uuid" >/dev/null 2>&1; wait_for 15 not is_ap; sleep 40
		check "button, $sig: a stop after the return is never undone" not is_ap
		check "button, $sig: the stop afterwards: no rule left" rules_are 0
		check "button, $sig: the stop: the profile, and its password, left NetworkManager" not run_profile "$uuid"
	done
	# 2. the person's channel is kept
	hs_start x start-person.txt 157
	wait_for 15 unit_active
	nm_crash KILL person
	check "person's channel: back on 157" wait_for 90 sh -c 'nmcli -t -f UUID connection show --active | grep -q . && iw dev wlan0 info | grep -q "channel 157 "'
	check "person's channel: said" wait_for 30 problem_has back "started again; the hotspot is on again on channel 157.$"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 3. a device's request: the channels it named are kept
	printf 'ssid=%s\npsk=%s\nchannel=0\ndevice-channels=149 153 157\n' "hs-$SCEN" test-pass-1016 | sparky-stereo-hotspot start --iface wlan0 >"$R/start-device.txt" 2>&1
	wait_for 15 unit_active
	nm_crash KILL device
	check "device: back on 157, never on 165 which it did not name" wait_for 90 sh -c 'nmcli -t -f UUID connection show --active | grep -q . && iw dev wlan0 info | grep -q "channel 157 "'
	check "device: said" wait_for 30 problem_has back "on again on channel 157.$"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 4. saved profiles a person made
	for ac in no yes; do
		nmcli connection add type wifi ifname wlan0 con-name "hs-saved-$ac" autoconnect "$ac" ssid "hs-$SCEN" mode ap 802-11-wireless.band a \
			802-11-wireless.channel 153 ipv4.method shared wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >"$R/saved-$ac.txt" 2>&1
		nmcli connection up "hs-saved-$ac" >>"$R/saved-$ac.txt" 2>&1
		wait_for 15 unit_active
		nm_crash KILL "saved-$ac"
		check "saved, autoconnect $ac: back on its own channel 153" wait_for 90 sh -c 'nmcli -t -f NAME connection show --active | grep -qx "$1" && iw dev wlan0 info | grep -q "channel 153 "' sh "hs-saved-$ac"
		check "saved, autoconnect $ac: said" wait_for 30 problem_has back "on again on channel 153.$"
		check "saved, autoconnect $ac: the person's profile is untouched (on disk, still there)" test -e "/etc/NetworkManager/system-connections/hs-saved-$ac.nmconnection"
		hotspot_off
	done
	# 5. another program's volatile hotspot
	plasma_nm_start 0 a >"$R/other-start.txt" 2>&1
	wait_for 30 is_ap; wait_for 15 unit_active
	nm_crash KILL other-volatile; sleep 20
	check "another program's volatile hotspot: told at once, with the one thing to do" wait_for 60 problem_has not-back "^NetworkManager stopped unexpectedly, and the hotspot went down with it; it cannot come back by itself.*Turn the hotspot on again.$"
	check "another program's volatile hotspot: its life ended, no rule left" sh -c '! systemctl is-active --quiet sparky-stereo-hotspot@wlan0.service && [ "$(iptables -w -S DOCKER-USER | grep -c sparky-stereo-hotspot)" = 0 ]'
	hs_start x start-after-told.txt
	wait_for 15 unit_active
	check "told: kept until a hotspot is up again" wait_for 15 no_problem not-back
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 6. the restart's switch off covers a crash: stays off, said, the profile forgotten
	sparky-stereo-hotspot set-return off >/dev/null 2>&1
	hs_start x start-switch.txt
	wait_for 15 unit_active
	uuid=$(sed -n 's/^uuid=//p' "$R/start-switch.txt")
	nm_crash KILL return-off; sleep 30
	check "switch off: said" wait_for 60 problem_has stays-off "it stays off, as its settings say (“Turn on again after NetworkManager restarts”: off).$"
	check "switch off: NetworkManager serves no hotspot" sh -c '! nmcli -t -f TYPE,DEVICE connection show --active | grep -q "wireless:wlan0"'
	check "switch off: the profile, and its password, left NetworkManager" not run_profile "$uuid"
	sparky-stereo-hotspot set-return on >/dev/null 2>&1
	# 7. killed, and NetworkManager does not come back (its restart cancelled); started again a while later
	hs_start x start-gone.txt
	wait_for 15 unit_active
	pid=$(systemctl show -P MainPID NetworkManager.service)
	echo "$(date +%s.%N) kill -KILL $pid then stop" >>/run/hs1016-dispatcher.log
	kill -s KILL "$pid"; systemctl stop NetworkManager.service
	check "NetworkManager gone: said after a minute" wait_for 100 problem_has not-back "has not started again"
	systemctl start NetworkManager.service
	check "NetworkManager started again: the hotspot comes back with it" wait_for 90 sh -c 'nmcli -t -f TYPE,DEVICE connection show --active | grep -q "wireless:wlan0"'
	check "NetworkManager started again: said" wait_for 30 problem_has back "on again on channel"
	check "NetworkManager started again: the earlier sentence is gone" no_problem not-back
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# 8. a clean restart is still a restart, said as one (nm-stopped does nothing on success)
	hs_start x start-restart.txt
	wait_for 15 unit_active
	nm_restart clean
	check "a clean restart: said as a restart" wait_for 90 problem_has back "^NetworkManager restarted; the hotspot is on again on channel"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	# the station step's crash verb, as the main session will run it
	hs_start x start-step.txt; wait_for 15 unit_active
	bash /run/kit-copy/station-step.sh crash wlan0 >"$R/station-crash.txt" 2>&1
	check "the station step's crash: back on a channel, its life, and the sentence" sh -c 'grep -q "^== after .*access point: channel" "$1" && grep -q "^the hotspot.s life: active" "$1" && grep -q "stopped unexpectedly and was started again" "$1"' sh "$R/station-crash.txt"
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1; wait_for 15 not is_ap
	problems >"$R/problems.json"
	cp /run/hs1016-dispatcher.log "$R/dispatcher.log"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' >"$R/units-journal.txt"
	journalctl -b --no-pager -u NetworkManager >"$R/nm-journal.txt"
	check "no line of the hotspot's units or NetworkManager's holds the secret" sh -c '! grep -q test-pass-1016 "$R/units-journal.txt" "$R/nm-journal.txt"'
	check "no file of the hotspot's own holds the secret" sh -c '! grep -rqs test-pass-1016 /run/sparky-stereo-hotspot /var/lib/sparky-stereo-hotspot'
	;;
*)
	say "unknown scenario $SCEN"
	;;
esac
say "PROOF $SCEN end $(date -u +%FT%TZ)"
end_guest
