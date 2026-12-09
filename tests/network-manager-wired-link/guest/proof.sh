#!/bin/bash
# Row 671 inside the guest (wl671-proof.service, after NetworkManager). The scenario is wl671.scenario= on the kernel
# line; a scenario that reboots keeps its phase in /var/lib/wl671/phase (the root overlay lives as long as QEMU).
#   red   the published set as it is: the automatic profiles, the link, a new card, a deleted profile and how it is
#         made again (nmcli device connect)
#   rows  the published set, the person's own profiles (one edited, one Manual), the upgrade to the successor from
#         /stage/repo with apt's lines, then after a reboot: the automatic profile, a new card, a card that refuses
#         negotiation, a deleted profile made again, Ignore chosen again and honoured
# Every CHECK line is PASS or FAIL; every reading is printed with its UTC time. Sparky Stereo OS, row 671.
set -u
. /kit/guest/lib.sh
scen=$(sed -n 's/.*wl671\.scenario=\([^ ]*\).*/\1/p' /proc/cmdline)
R=/results/$scen
mkdir -p "$R"
exec >>"$R/proof.log" 2>&1
phase=$(cat /var/lib/wl671/phase 2>/dev/null || echo 0)
echo "PROOF $scen phase $phase start $(date -u +%FT%TZ) kernel $(uname -r)"
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' network-manager libnm0
nm-online -s -q -t 90; echo "nm-online exit $?"
A=$(ifname 52:54:00:00:00:0a); B=$(ifname 52:54:00:00:00:0b); C=$(ifname 52:54:00:00:00:0c); V=$(ifname 52:54:00:00:00:0e)
echo "cards: A=$A B=$B C=$C V=$V (D hidden: $(ifname 52:54:00:00:00:0d || true))"

bring_d() {
	echo 1 >/sys/bus/pci/rescan
	for _ in $(seq 1 30); do D=$(ifname 52:54:00:00:00:0d) && break; sleep 1; done
	echo "D appeared as ${D:-nothing} $(date -u +%FT%TZ)"
}

case "$scen:$phase" in
red:0)
	for c in A B V; do i=${!c}; dev_wait "$i" 90; row "red $c" "$i"; done
	check "red A: the automatic profile says Ignore (auto-negotiate no)" "$(an "$A")" no
	check "red A: the card that came up without negotiation is left so" "$(el "$A")" off
	check "red B: the automatic profile says Ignore" "$(an "$B")" no
	check "red V: the automatic profile says Ignore" "$(an "$V")" no
	bring_d; dev_wait "$D" 90; row "red D (new card)" "$D"
	check "red D: a new card's automatic profile says Ignore" "$(an "$D")" no
	check "red D: the new card is left without negotiation" "$(el "$D")" off
	# the person deletes the automatic profile, then the computer starts again: NetworkManager remembers the card
	# (no-auto-default.state) and makes no profile by itself; nmcli device connect then makes one
	# (complete_connection()). A restart of NetworkManager alone is not this case: the card keeps its addresses and
	# NetworkManager takes it over with a generated profile named after the interface.
	u=$(prof_uuid "$B"); echo "delete $u: $(nmcli connection delete "$u" 2>&1; echo "exit $?")"
	echo "no-auto-default.state: $(tr '\n' ' ' </var/lib/NetworkManager/no-auto-default.state 2>/dev/null)"
	journal_copy red-0
	echo 1 >/var/lib/wl671/phase; sync
	echo "PROOF $scen phase 0 end $(date -u +%FT%TZ): rebooting"
	systemctl reboot
	;;
red:1)
	for c in A V; do dev_wait "${!c}" 90; row "red after reboot $c" "${!c}"; done
	sleep 5
	echo "profile for $B after the reboot: [$(prof_uuid "$B")]"
	check "red B: a deleted automatic profile is not made again by NetworkManager by itself" "[$(prof_uuid "$B")]" "[]"
	echo "nmcli device connect $B: $(nmcli device connect "$B" 2>&1; echo "exit $?")"
	dev_wait "$B" 90; row "red B (made again by nmcli device connect)" "$B"
	check "red B: the profile made again says Ignore" "$(an "$B")" no
	journal_copy red-1
	files_copy red-1
	finish
	;;
rows:0)
	for c in A B C V; do i=${!c}; dev_wait "$i" 90; done
	# the person's own profiles, made with the published set: B's automatic profile edited and saved (it carries the
	# old build's Ignore), C set to Manual (100 Mbit/s, full duplex)
	ub=$(prof_uuid "$B"); uc=$(prof_uuid "$C")
	echo "edit B: $(nmcli connection modify "$ub" ipv4.dns 10.0.2.3 2>&1; echo "exit $?")"
	echo "Manual C: $(nmcli connection modify "$uc" 802-3-ethernet.auto-negotiate no 802-3-ethernet.speed 100 802-3-ethernet.duplex full 2>&1; echo "exit $?")"
	nmcli connection up "$uc" >/dev/null 2>&1; dev_wait "$C" 90
	for c in A B C V; do row "published $c" "${!c}"; linkcount "${!c}"; done
	check "published A: Ignore, stored in /run (made by NetworkManager)" "$(an "$A") $(where "$A")" "no /run"
	check "published B: the person's saved profile, Ignore, in /etc" "$(an "$B") $(where "$B")" "no /etc"
	check "published C: Manual, in /etc" "$(an "$C") $(sp "$C") $(where "$C")" "no 100 full /etc"
	files_copy published
	upgrade
	nm-online -s -q -t 90; for c in A B C V; do dev_wait "${!c}" 90; done
	for c in A B C V; do row "upgraded $c" "${!c}"; done
	check "upgraded A: the profile in use is left as it is (Ignore)" "$(an "$A")" no
	check "upgraded B: the person's profile is left as it is (Ignore)" "$(an "$B") $(where "$B")" "no /etc"
	check "upgraded C: Manual is left as it is" "$(an "$C") $(sp "$C") $(where "$C")" "no 100 full /etc"
	check "upgraded: the stored files did not change" "$(files_sum)" "$(cat /var/lib/wl671/files-published.sum)"
	journal_copy upgraded
	echo 1 >/var/lib/wl671/phase; sync
	echo "PROOF $scen phase 0 end $(date -u +%FT%TZ): rebooting"
	systemctl reboot
	;;
rows:1)
	for c in A B C V; do dev_wait "${!c}" 90; row "after reboot $c" "${!c}"; linkcount "${!c}"; done
	check "rebooted A: NetworkManager made the automatic profile again, Automatic" "$(an "$A") $(where "$A")" "yes /run"
	check "rebooted A: the card that came up without negotiation negotiates" "$(el "$A")" on
	check "rebooted A: the link is up and configured" "$(nmstate "$A")" 100
	check "rebooted B: the person's profile is left as it is (Ignore)" "$(an "$B") $(where "$B")" "no /etc"
	check "rebooted C: Manual is left as it is and applied" "$(an "$C") $(sp "$C") $(el "$C")" "no 100 full off"
	check "rebooted V: the virtio card's automatic profile is Automatic" "$(an "$V")" yes
	check "rebooted V: the virtio card is connected although its driver refuses negotiation" "$(nmstate "$V")" 100
	echo "V's journal: $(journalctl -b -u NetworkManager --no-pager | grep -F "($V)" | grep -F 'set-link' | tr '\n' '|')"
	bring_d; dev_wait "$D" 90; row "new card D" "$D"; linkcount "$D"
	check "new D: a new card's automatic profile is Automatic" "$(an "$D")" yes
	check "new D: the new card negotiates" "$(el "$D")" on
	check "new D: the link is up and configured" "$(nmstate "$D")" 100
	# Ignore chosen again through nmcli: stored, and NetworkManager leaves the link as another tool sets it
	ud=$(prof_uuid "$D")
	echo "Ignore D: $(nmcli connection modify "$ud" 802-3-ethernet.auto-negotiate no 2>&1; echo "exit $?")"
	nmcli connection up "$ud" >/dev/null 2>&1; dev_wait "$D" 90
	ethtool -s "$D" autoneg off speed 100 duplex full; nmcli connection up "$ud" >/dev/null 2>&1; dev_wait "$D" 90
	row "D Ignore, link set off by another tool" "$D"
	echo "D's stored file $(prof_file "$D"): $(grep -h -A6 '^\[ethernet\]' "$(prof_file "$D")" | tr '\n' '|')"
	check "Ignore D: stored as Ignore" "$(an "$D")" no
	check "Ignore D: the link set off by another tool is left off" "$(el "$D")" off
	ethtool -s "$D" autoneg on; nmcli connection up "$ud" >/dev/null 2>&1; dev_wait "$D" 90
	row "D Ignore, link set on by another tool" "$D"
	check "Ignore D: the link set on by another tool is left on" "$(el "$D")" on
	check "Ignore D: connected" "$(nmstate "$D")" 100
	# deleted, the computer started again, made again
	u=$(prof_uuid "$A"); echo "delete $u: $(nmcli connection delete "$u" 2>&1; echo "exit $?")"
	echo "no-auto-default.state: $(tr '\n' ' ' </var/lib/NetworkManager/no-auto-default.state 2>/dev/null)"
	journal_copy rebooted
	files_copy rebooted
	echo 2 >/var/lib/wl671/phase; sync
	echo "PROOF $scen phase 1 end $(date -u +%FT%TZ): rebooting"
	systemctl reboot
	;;
rows:2)
	for c in B C V; do dev_wait "${!c}" 90; done
	sleep 5
	check "deleted A: NetworkManager keeps the person's deletion (no profile by itself)" "[$(prof_uuid "$A")]" "[]"
	echo "nmcli device connect $A: $(nmcli device connect "$A" 2>&1; echo "exit $?")"
	dev_wait "$A" 90; row "A made again" "$A"; linkcount "$A"
	check "made again A: Automatic" "$(an "$A")" yes
	check "made again A: negotiates" "$(el "$A")" on
	check "made again A: connected" "$(nmstate "$A")" 100
	for c in B C V; do row "second reboot $c" "${!c}"; done
	check "second reboot B: the person's profile is still Ignore" "$(an "$B") $(where "$B")" "no /etc"
	check "second reboot C: Manual still applied" "$(an "$C") $(sp "$C") $(el "$C")" "no 100 full off"
	journal_copy second
	files_copy second
	finish
	;;
*)
	echo "PROOF unknown scenario or phase: $scen:$phase"
	finish
	;;
esac
