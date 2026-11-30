#!/bin/bash
# bash reads a script as it runs it: run a copy, so an edit on the host's share cannot shift this run
[ "$0" = /run/proof.sh ] || { cp -- "$0" /run/proof.sh; exec bash /run/proof.sh "$@"; }
# The kit's proof in a KVM guest with mac80211_hwsim radios: one scenario per boot (kernel command line
# mt1019.scenario=NAME), results under /results/NAME, last line "PROOF NAME PASS|FAIL". Runs as root inside the guest.
#   measure-green  measure.sh against a two-band access point, the medium passing every frame
#   measure-red    the same, the medium dropping the card's authentication frames (never acknowledged)
#   ap-green       ap-test.sh: the card as access point, a peer joining through wpa_supplicant, medium passing all
#   ap-red         the same, the medium dropping the card's authentication replies
#   swap           swap-modules.sh with the hwsim set, swap-firmware.sh through the runtime path (and its negative
#                  control), restore-all.sh; measure.sh before, between and after; the kernel's firmware lookup
#                  through the path with test_firmware; every script refusing to start without the variable
#   ap-nm          ap-test.sh with the peer joining through NetworkManager (peer-join.sh --client nmcli), as the A10
#   air-green      airwatch.py --anchor on a third radio while ap-test.sh runs: the card's beacons, the peer's
#                  requests and the card's replies heard; the anchor gone afterwards
#   air-red        airwatch.py --release, the medium dropping the card's replies: requests heard, no reply
#   sets           every candidate mt76 set through swap-modules.sh and restore-modules.sh (no MT7922 here: each
#                  loads, initialises its PCI driver and unloads on the published kernel)
#   chan-green     ap-channel-test.sh --role ap on 149 36 44 1 52, the peer through NetworkManager (the A10's way):
#                  joins counted per channel, per-join lines on both sides, refusals with the kernel's reason
#   chan-red       ap-channel-test.sh on 36, the medium stopping the peer at each step in turn (beacons, the card's
#                  authentication, association and key frames dropped), and the A10's bench lock held elsewhere
#   ap-back        the way back after ap-test.sh --serve: the card's connection waited for and named, and with the
#                  router gone, "connection not back (state N)" (continuation 7)
#   survey         nl80211probe.py survey once and sampled (the second machine's reading without debugfs)
#   chan-mirror    ap-channel-test.sh --role mirror: wlan2 as the A10 serving (ap-test.sh --serve), the card joining;
#                  green, the card's authentication dropped (not on the air) and the A10's dropped (not heard back)
#   chan-both      ap-channel-test.sh --role both on four radios: the card as client of the two-band router, then as
#                  access point for the peer, one command
# Radios: wlan0 is the card (NetworkManager manages only it), wlan1 and wlan2 are moved to network namespaces.
set -uo pipefail
KIT=/kit
SETS=/sets
scenario=$(sed -n 's/.*mt1019\.scenario=\([a-z-]*\).*/\1/p' /proc/cmdline)
R=/results/$scenario
mkdir -p "$R"
exec > >(tee -a "$R/proof.log") 2>&1
fails=0
check() { # check DESCRIPTION COMMAND...
	local d=$1; shift
	if "$@"; then echo "CHECK PASS: $d"; else echo "CHECK FAIL: $d"; fails=$((fails + 1)); fi
}
has() { grep -q -E -- "$2" "$1"; }
export MAIN_SESSION_RUNS_THIS=1
SSID=mt1019-home
PSK=proof-passphrase-not-secret
CARD=wlan0
B24=02:00:00:00:01:00
B5=02:00:00:00:02:00
MEDIUM_PID=""

radio_id() { # the hwsim identity of an interface's radio: its permanent address with 0x40 in the first octet
	local a; a=$(cat "/sys/class/net/$1/phy80211/macaddress"); printf '%02x%s' $((0x${a:0:2} | 0x40)) "${a:2}"
}
wait_iface() { for _ in $(seq 1 50); do [ -e "/sys/class/net/$1" ] && return 0; sleep 0.2; done; return 1; }

radios_up() { # MEDIUM: pass | drop-auth ; ROLE: router | peer
	local medium=$1 role=$2
	lsmod | grep -q '^mac80211_hwsim' || modprobe mac80211_hwsim
	wait_iface wlan2 || { echo "no wlan2"; return 1; }
	for ns in far peer; do ip netns pids "$ns" 2>/dev/null | xargs -r kill 2>/dev/null; ip netns del "$ns" 2>/dev/null; done
	if [ "$role" = router ]; then
		ip netns add far
		for i in wlan1 wlan2; do iw phy "$(cat /sys/class/net/$i/phy80211/name)" set netns name far; done
		ip netns exec far ip link set wlan1 up
		ip netns exec far ip link set wlan2 up
		mkdir -p /run/mt1019
		for spec in "wlan1 g 1" "wlan2 a 36"; do
			set -- $spec
			cat >/run/mt1019/hostapd-$1.conf <<EOF
interface=$1
driver=nl80211
ssid=$SSID
hw_mode=$2
channel=$3
wpa=2
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
wpa_passphrase=$PSK
EOF
			ip netns exec far hostapd -B -P /run/mt1019/hostapd-$1.pid /run/mt1019/hostapd-$1.conf >/dev/null || return 1
		done
	else
		ip netns add peer
		iw phy "$(cat /sys/class/net/wlan1/phy80211/name)" set netns name peer
		ip netns exec peer ip link set wlan1 up
	fi
	medium_set "$medium" || return 1
	for _ in $(seq 1 50); do nmcli -t -f DEVICE,STATE device | grep -q "^$CARD:\(disconnected\|connected\)" && break; sleep 0.2; done
}

medium_set() { # pass | drop-auth | drop:IFACE:KINDS  (the medium restarted with that rule; its log in $R/medium.log)
	if [ -n "$MEDIUM_PID" ]; then kill "$MEDIUM_PID" 2>/dev/null; wait "$MEDIUM_PID" 2>/dev/null; fi
	case $1 in
	pass) python3 -I "$KIT/guest/hwsim_medium.py" pass >"$R/medium.log" 2>&1 & ;;
	drop-auth) python3 -I "$KIT/guest/hwsim_medium.py" drop-auth "$(radio_id "$CARD")" >"$R/medium.log" 2>&1 & ;;
	drop:*) local spec=${1#drop:}
		python3 -I "$KIT/guest/hwsim_medium.py" drop "$(radio_id "${spec%%:*}")" "${spec#*:}" >"$R/medium.log" 2>&1 & ;;
	esac
	MEDIUM_PID=$!
	sleep 2
	grep -q registered "$R/medium.log" || { cat "$R/medium.log"; return 1; }
}

nm_manage() { # IFACE...: NetworkManager manages the card and these interfaces only
	local conf="unmanaged-devices=*,except:interface-name:$CARD" i
	for i in "$@"; do conf="$conf,except:interface-name:$i"; done
	printf '[keyfile]\n%s\n' "$conf" >/etc/NetworkManager/conf.d/95-mt1019-air.conf
	systemctl restart NetworkManager
	for i in "$@"; do
		for _ in $(seq 1 60); do nmcli -g GENERAL.STATE device show "$i" 2>/dev/null | grep -q . &&
			! nmcli -g GENERAL.STATE device show "$i" | grep -q unmanaged && break; sleep 0.5; done
	done
	for _ in $(seq 1 50); do nmcli -t -f DEVICE,STATE device | grep -q "^$CARD:\(disconnected\|connected\)" && break; sleep 0.2; done
}

chan_common_checks() { # OUT: an ap-channel-test.sh output folder
	local O=$1
	check "no address in the results ($O)" bash -c "! grep -r -E '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}' '$O'"
	check "the passphrase is in no result file ($O)" bash -c "! grep -r -F -e 'psk:' -e 'MT1019-SERVE pass' '$O'"
	check "no volatile profile left" bash -c "! nmcli -t -f NAME connection show | grep -qx 'mt1019-test-ap\|mt1019-peer'"
	check "the bench lock is free afterwards" bash -c 'exec 9</var/tmp/a10-bench.lock && flock -n 9'
	check "trace instance removed and no probe definition left" bash -c "[ ! -e /sys/kernel/tracing/instances/mt1019 ] && ! grep -q mt1019 /sys/kernel/tracing/kprobe_events"
	check "the journal closes every change" bash -c "python3 -I - /run/mt1019-kit/journal <<'PYEOF'
import sys
st = {}
for l in open(sys.argv[1]):
    w = l.rstrip('\\n').split('\\t', 1)[-1].split()
    if len(w) > 1 and w[0] in ('do', 'undo'):
        k = ' '.join(w[1:3])
        st[k] = st.get(k, 0) + (1 if w[0] == 'do' else -1)
sys.exit(1 if any(v != 0 for v in st.values()) else 0)
PYEOF"
}

radios_down() {
	if [ -n "$MEDIUM_PID" ]; then kill "$MEDIUM_PID" 2>/dev/null; wait "$MEDIUM_PID" 2>/dev/null; MEDIUM_PID=""; fi
	for ns in far peer; do ip netns pids "$ns" 2>/dev/null | xargs -r kill 2>/dev/null; done
	sleep 1
	for ns in far peer; do ip netns del "$ns" 2>/dev/null; done
}

home_profile() {
	nmcli connection delete home >/dev/null 2>&1
	nmcli connection add type wifi con-name home ifname "$CARD" autoconnect no ssid "$SSID" \
		wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$PSK" ipv4.method manual ipv4.addresses 192.168.77.2/24 \
		ipv6.method disabled >/dev/null
}

measure() { # OUT JOINS AP-ARGS...
	local out=$1 joins=$2; shift 2
	bash "$KIT/measure.sh" --iface "$CARD" --profile home --test-network "$@" --joins "$joins" --hold 1 --timeout 15 --out "$out"
}

trace_common_checks() { # T: the trace-joins.sh output folder
	local T=$1
	check "trace: mac80211's prepare_tx and its return offered and enabled" has "$T/events.txt" '^mac80211:drv_mgd_prepare_tx$'
	check "trace: cfg80211's auth and frame events offered and enabled" has "$T/events.txt" '^cfg80211:rdev_auth$'
	check "trace: the start marker in both clocks" bash -c "grep -q 'mt1019-trace: start' '$T/trace.txt' && grep -q 'mt1019-trace: start' '$T/kernel.txt'"
	check "trace: the clock offset measured from the markers" has "$T/attempts.txt" 'clock offset -?[0-9.]+ s from the markers'
	check "probes: all 25 probe definitions accepted by this kernel" test "$(grep -c '^[pr]:mt1019/' "$T/probes.txt")" = 25
	check "probes: the records' own bytes, filtered to record messages (continuation 11)" has "$T/probes.txt" 'mt1019_mcusend mt76_mcu_skb_send_and_get_msg cmd=cmd:s32 len=skb->len:u32 stag=\+8\(skb->data\):u16 btag=\+4\(skb->data\):u16 b0='
	check "no record message kept as raw bytes in the trace output" bash -c "! grep -E 'mt1019_mcusend: .*b0=' '$T/trace.txt'"
	check "probes: the station record with its entry, state and peer" has "$T/probes.txt" 'mt1019_starec mt76_connac_mcu_sta_cmd idx=info->wcid->idx:u16 .*peer=\+0\(info->sta\):x8\[6\]'
	check "probes: the device record with its own-MAC index and own address" has "$T/probes.txt" 'mt1019_adddev .*omac=mvif->omac_idx:u8 .*own=\+28\(bss_conf\):x8\[6\]'
	check "probes: the BSS record with its BSSID and frequency" has "$T/probes.txt" 'mt1019_addbss .*bssid=\+0\(vif->bss_conf.bssid\):x8\[6\] ctxfreq=ctx->def.chan->center_freq:u32'
	check "no probe byte array (an address) left in the trace output" bash -c "! grep -r -E '\\{0x[0-9a-fA-F]{1,2}(,0x[0-9a-fA-F]{1,2}){5}\\}' '$T'"
	check "probes: none refused" test ! -s "$T/probes-refused.txt"
	check "trace instance removed" test ! -e /sys/kernel/tracing/instances/mt1019
	check "no mt1019 probe definition left" bash -c "! grep -q mt1019 /sys/kernel/tracing/kprobe_events"
	check "the journal closes both changes" bash -c "grep -q 'undo trace mt1019' /run/mt1019-kit/journal && grep -q 'undo probes mt1019' /run/mt1019-kit/journal"
	check "no address in the trace output" bash -c "! grep -r -E '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}' '$T'"
}

echo "== scenario $scenario, kernel $(uname -r), $(date -u +%FT%TZ)"
case $scenario in
trace-green | trace-red)
	# the record kit: trace-joins.sh around measure.sh; mt7921e is loaded without a device so that the probe
	# definitions on mt76's functions are checked by this kernel (they cannot fire here: no MT7922 in the guest)
	medium=pass; [ "$scenario" = trace-red ] && medium=drop-auth
	radios_up "$medium" router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	modprobe mt7921e
	bash "$KIT/trace-joins.sh" --iface "$CARD" --out "$R/trace" -- \
		bash "$KIT/measure.sh" --iface "$CARD" --profile home --ap 2.4GHz=$B24 --ap 5GHz=$B5 --joins 2 --hold 1 \
		--timeout 15 --out "$R/measure"
	A=$R/trace/attempts.txt
	cat "$R/trace/clock.txt" "$A"
	trace_common_checks "$R/trace"
	check "reader: its output exists" test -s "$A"
	n_att=$(grep -c '^attempt ' "$A" 2>/dev/null || true); n_att=${n_att:-0}
	n_k=$(grep -c 'authenticate with' "$R/trace/kernel.txt" 2>/dev/null || true); n_k=${n_k:-0}
	check "reader: one line per attempt the kernel logged ($n_att against $n_k)" test "$n_att" -gt 0 -a "$n_att" = "$n_k"
	check "reader: every attempt has its join ROC wait" test "$n_att" -gt 0 -a "$(grep -c '^attempt .*ROC wait [0-9]' "$A")" = "$n_att"
	check "reader: each attempt carries its frequency" test "$n_att" -gt 0 -a "$(grep -c -E '^attempt [0-9]+: (2412|5180) MHz' "$A")" = "$n_att"
	check "probe mt1019_rx: received beacons per frequency, 2412 and 5180 MHz" bash -c "grep -q '^rx 2412 MHz' '$A' && grep -q '^rx 5180 MHz' '$A'"
	check "measure.sh: every attempt's band read from its frequency" bash -c "grep -q '^band ' '$R/measure/summary.txt' && ! grep -q 'no frequency read' '$R/measure/summary.txt'"
	check "measure.sh's per-band attempts equal the reader's (two sources: the supplicant's SME lines, the trace)" bash -c "diff <(sed -n 's/^band \([0-9.]*GHz\): attempts \([0-9]*\),.*/\1 \2/p' '$R/measure/summary.txt' | sort) <(sed -n 's/^band \([0-9.]*GHz\): [0-9]* of \([0-9]*\) attempts.*/\1 \2/p' '$A' | sort)"
	off=$(sed -n 's/^attempts on another band than the one the join was pinned to: \([0-9]*\).*/\1/p' "$R/measure/summary.txt"); off=${off:-0}
	pinned_off=$(grep -c -E '^join [0-9]+ \(pinned 2\.4GHz\).*bands [^)]*5GHz|^join [0-9]+ \(pinned 5GHz\).*bands [^)]*2\.4GHz' "$R/measure/summary.txt" || true)
	check "measure.sh: off-pin attempts counted ($off) where a join's bands differ from its pin ($pinned_off joins)" bash -c "[ \"$pinned_off\" = 0 ] && [ \"$off\" = 0 ] || [ \"$off\" -ge \"$pinned_off\" -a \"$off\" -gt 0 ]"
	if [ "$scenario" = trace-green ]; then
		check "reader: every attempt answered at try 1" test "$n_att" -gt 0 -a "$(grep -c '^attempt .*answered at try 1,' "$A")" = "$n_att"
		check "reader: per band, every attempt answered" bash -c "grep -q '^band ' '$A' && ! grep -E '^band ' '$A' | grep -v -E '^band [0-9.]+GHz: ([0-9]+) of \\1 attempts answered'"
	else
		check "reader: every attempt timed out after three tries" test "$n_att" -gt 0 -a "$(grep -c '^attempt .*try 3 .*| timeout$' "$A")" = "$n_att"
		check "reader: tries 2 and 3 follow at once (no acknowledgement)" bash -c "grep '^attempt ' '$A' | grep -q -E 'try 2 \\+[0-9]+ ms gap [0-9]{1,2}[^0-9]'"
	fi
	check "the profile is not left active" bash -c "! nmcli -t -f NAME connection show --active | grep -qx home"
	;;
trace-ap)
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	modprobe mt7921e
	bash "$KIT/trace-joins.sh" --iface "$CARD" --out "$R/trace" -- \
		bash "$KIT/ap-test.sh" --iface "$CARD" --joins 2 --timeout 15 --deadline 240 --out "$R/ap" \
		--peer-cmd "ip netns exec peer env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan1 --client wpa_supplicant"
	A=$R/trace/attempts.txt
	cat "$R/trace/clock.txt" "$A"
	trace_common_checks "$R/trace"
	check "reader: its output exists" test -s "$A"
	check "reader: the access point's frames sent through nl80211 laid out" has "$A" '^reply 1: '
	check "reader: their acknowledgement status read" bash -c "grep -q -E '^reply [0-9]+: .*nl80211 ack (yes|true|1)' '$A'"
	check "peer: 2 of 2 joins" has "$R/ap/summary.txt" 'peer joins: 2 of 2 connected'
	rc=0; bash "$KIT/fw-debug.sh" --iface "$CARD" on >"$R/fwdebug.txt" 2>&1 || rc=$?
	check "fw-debug.sh: refuses without an mt7921 card, says why, journals nothing (exit $rc)" bash -c "[ $rc = 1 ] && grep -q 'does not exist' '$R/fwdebug.txt' && ! grep -q fwdebug /run/mt1019-kit/journal"
	;;
measure-green | measure-red)
	medium=pass; [ "$scenario" = measure-red ] && medium=drop-auth
	radios_up "$medium" router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	rc=0; bash "$KIT/measure.sh" --iface "$CARD" --profile home --ap 2.4GHz=$B24 --joins 1 --out "$R/refused" >"$R/refused.txt" 2>&1 || rc=$?
	check "measure.sh without --test-network refuses the home router with a plain line (exit $rc)" bash -c "test $rc != 0 && grep -q 'client role against the home router is retired' '$R/refused.txt'"
	measure "$R/measure" 3 --ap 2.4GHz=$B24 --ap 5GHz=$B5
	measure "$R/measure-wpa_cli" 2 --ap 2.4GHz=$B24 --via wpa_cli
	cat "$R/medium.log" | tail -n1
	S=$R/measure/summary.txt
	if [ "$scenario" = measure-green ]; then
		check "2.4 GHz: 3 of 3 answered at the first frame" has "$S" 'band 2.4GHz: attempts 3, answered 3 \(at the first frame 3\)'
		check "5 GHz: 3 of 3 answered at the first frame" has "$S" 'band 5GHz: attempts 3, answered 3 \(at the first frame 3\)'
		check "6 joins connected" test "$(grep -c 'NM connected' "$S")" = 6
		check "via wpa_cli: 2 of 2 joins answered" has "$R/measure-wpa_cli/summary.txt" 'band 2.4GHz: attempts [0-9]+, answered [0-9]+ .*auth timeouts 0'
	else
		check "2.4 GHz: nothing answered" has "$S" 'band 2.4GHz: attempts [1-9][0-9]*, answered 0 '
		check "5 GHz: nothing answered" has "$S" 'band 5GHz: attempts [1-9][0-9]*, answered 0 '
		check "retry gaps read as no acknowledgement" has "$S" 'no-ack [1-9][0-9]*, acked-no-answer 0'
		check "no join connected" test "$(grep -c 'NM connected' "$S")" = 0
		check "the medium dropped the card's authentication frames" has "$R/medium.log" 'auth_dropped [1-9]'
	fi
	if [ "$scenario" = measure-green ]; then
		P=$R/probe; mkdir -p "$P"
		python3 -I "$KIT/nl80211probe.py" wiphy "$CARD" >"$P/wiphy.txt" 2>&1
		python3 -I "$KIT/nl80211probe.py" reg >"$P/reg.txt" 2>&1
		python3 -I "$KIT/nl80211probe.py" scan "$CARD" "$B24" 3 >"$P/scan.txt" 2>&1
		nmcli --wait 15 connection up id home ifname "$CARD" ap "$B24" >/dev/null 2>&1
		sleep 2
		python3 -I "$KIT/nl80211probe.py" station "$CARD" >"$P/station.txt" 2>&1
		nmcli connection down id home >/dev/null 2>&1
		cat "$P"/*.txt
		check "probe wiphy: the radio's antennas read" has "$P/wiphy.txt" 'antennas available tx 0x[0-9a-f]+ rx 0x[0-9a-f]+'
		check "probe reg: the global domain and the radio's own" has "$P/reg.txt" '^wiphy [0-9]+: country'
		check "probe scan: the access point's beacon level over 3 readings" has "$P/scan.txt" "beacons: median -?[0-9]+ dBm.*over 3 readings"
		check "probe station: the link's signal and rates" has "$P/station.txt" 'peer 1; signal -?[0-9]+ dBm.*tx [0-9.]+ Mb/s'
		check "probe output holds no address" bash -c "! grep -r -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$P'"
	fi
	check "no address in the results" bash -c "! grep -r -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$R/measure' '$R/measure-wpa_cli'"
	check "NetworkManager state restored (home not left active)" bash -c "! nmcli -t -f NAME connection show --active | grep -qx home"
	;;
ap-green | ap-red)
	medium=pass; [ "$scenario" = ap-red ] && medium=drop-auth
	radios_up "$medium" peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	bash "$KIT/ap-test.sh" --iface "$CARD" --joins 3 --timeout 15 --deadline 240 --out "$R/ap" \
		--peer-cmd "ip netns exec peer env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan1 --client wpa_supplicant"
	tail -n1 "$R/medium.log"
	S=$R/ap/summary.txt
	if [ "$scenario" = ap-green ]; then
		check "card: replies acknowledged, none unacknowledged" has "$S" 'all peers: auth requests [1-9][0-9]*, replies [1-9][0-9]* \(acked [1-9][0-9]*, not acked 0\)'
		check "card: 3 stations connected" has "$S" 'connected 3$'
		check "peer: 3 of 3 joins" has "$S" 'peer joins: 3 of 3 connected'
		check "peer's own kernel lines: its tries answered" has "$S" 'band card-ap: attempts [1-9][0-9]*, answered [1-9]'
	else
		# channel 11: off 5 GHz a gap of 90 to 600 ms is read as unclear, never as acknowledged (count_joins.py
		# gap_kind: at 1 Mb/s an unacknowledged try can take that long to report); here every gap is that long and none
		# is short, so the card acknowledged (hwsim reports at once) and the kit says it cannot tell on this band
		check "peer's own kernel lines: tries not refused by the card, never answered; 2.4 GHz gaps read as unclear" \
			has "$S" 'band card-ap: attempts [1-9][0-9]*, answered 0 .*retry gaps: no-ack 0, acked-no-answer 0, no-tx-status 0, unknown 0, unclear [1-9]'
		check "card: every reply unacknowledged" has "$S" 'all peers: auth requests [1-9][0-9]*, replies [1-9][0-9]* \(acked 0, not acked [1-9]'
		check "card: no association request, no station" has "$S" 'assoc requests 0, connected 0$'
		check "peer: 0 of 3 joins" has "$S" 'peer joins: 0 of 3 connected'
	fi
	check "the volatile profile is gone" bash -c "! nmcli -t -f NAME connection show | grep -qx mt1019-test-ap"
	check "no profile file was written" bash -c "! grep -rl mt1019-test-ap /etc/NetworkManager/system-connections 2>/dev/null"
	check "wpa_supplicant debug level back to its value" bash -c "busctl get-property fi.w1.wpa_supplicant1 /fi/w1/wpa_supplicant1 fi.w1.wpa_supplicant1 DebugLevel | grep -q '\"info\"'"
	check "no address in the results" bash -c "! grep -r -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$R/ap'"
	check "the passphrase is in no result file" bash -c "! grep -r -F -e 'psk:' '$R/ap'"
	;;
ap-nm)
	# the A10's way: the peer joins through NetworkManager (--client nmcli, peer-join.sh's default) on a radio left in
	# this namespace and handed to NetworkManager as in air-green
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0,except:interface-name:wlan2\n' \
		>/etc/NetworkManager/conf.d/95-mt1019-air.conf
	systemctl restart NetworkManager
	for _ in $(seq 1 60); do nmcli -g GENERAL.STATE device show wlan2 2>/dev/null | grep -q . &&
		! nmcli -g GENERAL.STATE device show wlan2 | grep -q unmanaged && break; sleep 0.5; done
	check "wlan2 is managed by NetworkManager for the peer" bash -c "nmcli -g GENERAL.STATE device show wlan2 | grep -qv unmanaged"
	bash "$KIT/ap-test.sh" --iface "$CARD" --joins 2 --timeout 30 --deadline 300 --out "$R/ap" \
		--peer-cmd "env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan2 --client nmcli --timeout 30"
	S=$R/ap/summary.txt
	check "peer through NetworkManager: 2 of 2 joins" has "$S" 'peer joins: 2 of 2 connected'
	check "peer's own kernel lines: its tries answered" has "$S" 'band card-ap: attempts [1-9][0-9]*, answered [1-9]'
	check "the peer's volatile profile is gone" bash -c "! nmcli -t -f NAME connection show | grep -qx mt1019-peer"
	check "the access point's volatile profile is gone" bash -c "! nmcli -t -f NAME connection show | grep -qx mt1019-test-ap"
	check "no address in the results" bash -c "! grep -r -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$R/ap'"
	check "the passphrase is in no result file" bash -c "! grep -r -F -e 'psk:' '$R/ap'"
	rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
	systemctl restart NetworkManager
	;;
restore)
	# the end of airwatch's anchor and of peer-join.sh on a machine found connected (2026-11-30: the Wi-Fi baseline is
	# disconnected and no script brings a connection back): wlan0 is connected to "home" first
	radios_up pass router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	nmcli --wait 30 connection up home >/dev/null 2>&1
	active_home() { nmcli -t -f NAME,DEVICE connection show --active | grep -qx "home:$CARD"; }
	check "setup: wlan0 connected to home" active_home
	# the first reading of the previous connection is skipped on purpose: the second one (the A10's case) is what runs
	rc=0; MT1019_TEST_SKIP_CONUUID=1 python3 -I -u "$KIT/airwatch.py" --iface "$CARD" --freq 2462 --seconds 5 --card 02:00:00:00:09:00 \
		--peer 02:00:00:00:09:01 --anchor >"$R/air-restore.txt" 2>&1 || rc=$?
	cat "$R/air-restore.txt"
	check "airwatch --anchor: left disconnected, said (exit $rc)" bash -c "test $rc = 0 && grep -q 'left disconnected: it had a connection before the anchor' '$R/air-restore.txt'"
	check "airwatch --anchor: home not brought back" bash -c "! nmcli -t -f NAME,DEVICE connection show --active | grep -qx home:$CARD"
	nmcli --wait 30 connection up home >/dev/null 2>&1
	check "setup again: wlan0 connected to home" active_home
	rc=0; printf 'mt1019-nowhere\nproof-passphrase-x\n02:00:00:00:09:00\n' | MT1019_TEST_SKIP_CONUUID=1 bash "$KIT/peer-join.sh" \
		--iface "$CARD" --client nmcli --joins 1 --timeout 8 --deadline 120 >"$R/peer-restore.txt" 2>&1 || rc=$?
	cat "$R/peer-restore.txt"
	check "peer-join.sh: left disconnected, said, exit 0 (exit $rc)" bash -c "test $rc = 0 && grep -q 'peer left disconnected: it had a connection when the run started' '$R/peer-restore.txt'"
	check "peer-join.sh: its baseline line says disconnected, not brought back" grep -q 'peer baseline: disconnected (.*); a connection was up when the run started and is not brought back' "$R/peer-restore.txt"
	check "peer-join.sh: home not brought back" bash -c "! nmcli -t -f NAME,DEVICE connection show --active | grep -qx home:$CARD"
	check "peer-join.sh: its own connection recorded by the second reading" grep -q "own connection on $CARD: recorded" "$R/peer-restore.txt"
	check "no address in the outputs" bash -c "! grep -h -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$R/air-restore.txt' '$R/peer-restore.txt'"
	;;
card)
	# a real card run (pass-card.sh): the card is this guest's own PCI device, the host feeds the peers
	bash "$KIT/guest/card-test.sh" /card "$R" && echo "CHECK PASS: card run complete" || { echo "CHECK FAIL: card run"; fails=1; }
	;;
card-hwsim)
	# card-test.sh with a hwsim radio in the card's place, under this image's kernel; the host's part (card-peer.sh)
	# runs here too, feeding a peer in a namespace; a "home" access point on a third radio for the client phase
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	C=/run/mt1019-card; mkdir -p -m 0700 "$C"
	ip netns add far
	iw phy "$(cat /sys/class/net/wlan2/phy80211/name)" set netns name far
	ip netns exec far ip link set wlan2 up
	mkdir -p /run/mt1019
	printf 'interface=wlan2\ndriver=nl80211\nssid=%s\nhw_mode=g\nchannel=1\nwpa=2\nwpa_key_mgmt=WPA-PSK\nrsn_pairwise=CCMP\nwpa_passphrase=%s\n' \
		"$SSID" "$PSK" >/run/mt1019/hostapd-home.conf
	ip netns exec far hostapd -B /run/mt1019/hostapd-home.conf >/dev/null
	printf '%s\n' "$SSID" >"$C/client.ssid"; printf '%s\n' "$PSK" >"$C/client.pass"; printf '%s\n' "$B24" >"$C/client.bssid"
	peer="ip netns exec peer env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan1 --client wpa_supplicant --joins 2 --timeout 15"
	( bash "$KIT/card-peer.sh" --phase ap5 --card-dir "$C" --wait-minutes 4 --peer-cmd "$peer"
	  bash "$KIT/card-peer.sh" --phase ap24 --card-dir "$C" --wait-minutes 4 --peer-cmd "$peer" ) >"$R/host-side.txt" 2>&1 &
	hp=$!
	rc=0; CARD_DRIVER=mac80211_hwsim CARD_IFACE=$CARD CARD_JOINS=2 bash "$KIT/guest/card-test.sh" "$C" "$R/card" || rc=$?
	wait $hp
	cat "$R/card/context.txt"; cat "$R/card/summary.txt"
	check "card-test.sh completed (exit $rc)" test "$rc" = 0
	check "context: this image's kernel recorded" grep -q "^kernel: $(uname -r)" "$R/card/context.txt"
	check "5 GHz channel 36: the peer joined twice" has "$R/card/ap5/summary.txt" 'connected 2$'
	check "2.4 GHz channel 11: the peer joined twice" has "$R/card/ap24/summary.txt" 'connected 2$'
	check "5 GHz access point ran on channel 36" has "$R/card/ap5/summary.txt" 'band a channel 36'
	check "client phase: answered at the first frame" has "$R/card/client/summary.txt" 'answered [1-9]'
	check "the host side fed both phases" bash -c "grep -c 'peer command finished (exit 0)' '$R/host-side.txt' | grep -qx 2"
	check "no secret left in the card folder" bash -c "! ls '$C' | grep -q -E 'ap\.|client\.'"
	check "no address or passphrase in the results" bash -c "! grep -r -E '([0-9a-f]{2}:){5}[0-9a-f]{2}|$PSK|psk:' '$R/card' '$R/host-side.txt'"
	;;
pass)
	# pass-card.sh and return-card.sh on an emulated PCI device (e1000e) behind an emulated IOMMU, with a stand-in for
	# QEMU that opens the VFIO group: the mechanics of handing a device over and back, without the card
	modprobe e1000e
	for _ in $(seq 1 50); do ls /sys/bus/pci/drivers/e1000e 2>/dev/null | grep -q '^0000' && break; sleep 0.2; done
	P=$(ls /sys/bus/pci/drivers/e1000e | grep '^0000' | head -n1)
	NIC=$(ls "/sys/bus/pci/devices/$P/net" | head -n1)
	echo "emulated device $P ($NIC), IOMMU group $(basename "$(readlink -f /sys/bus/pci/devices/$P/iommu_group)")"
	printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0,except:interface-name:%s\n' "$NIC" \
		>/etc/NetworkManager/conf.d/95-mt1019-pass.conf
	systemctl restart NetworkManager; sleep 3
	nmcli connection add type ethernet con-name wired-proof ifname "$NIC" autoconnect no ipv4.method manual \
		ipv4.addresses 10.99.0.2/24 ipv6.method disabled >/dev/null
	nmcli --wait 30 connection up wired-proof >/dev/null 2>&1
	wired_up() { nmcli -t -f NAME,DEVICE connection show --active | grep -qx "wired-proof:$NIC"; }
	check "setup: wired-proof active on $NIC" wired_up
	G=/run/fakeguest; mkdir -p "$G"; : >"$G/vmlinuz"; : >"$G/initrd.gz"; : >"$G/root.ext4"
	drvof() { basename "$(readlink -f /sys/bus/pci/devices/$P/driver 2>/dev/null)" 2>/dev/null; }
	export MT1019_STUB_LOG=$R/stub.log
	rc=0; QEMU=$KIT/guest/vfio-stub.py bash "$KIT/pass-card.sh" --guest "$G" --pci "$P" --driver e1000e --iface "$NIC" \
		--results "$R/run" >"$R/pass.txt" 2>&1 || rc=$?
	cat "$R/pass.txt" "$R/stub.log" 2>/dev/null
	check "pass-card.sh succeeded (exit $rc)" test "$rc" = 0
	check "the device is on vfio-pci" test "$(drvof)" = vfio-pci
	check "the stand-in found its VFIO group viable" grep -q 'viable yes' "$R/stub.log"
	check "the recorded connection is down" bash -c "! nmcli -t -f NAME connection show --active | grep -qx wired-proof"
	check "the journal has the pass" grep -q "do card $P" /run/mt1019-kit/journal
	rc=0; bash "$KIT/return-card.sh" >"$R/return.txt" 2>&1 || rc=$?
	cat "$R/return.txt"
	check "return-card.sh succeeded (exit $rc)" test "$rc" = 0
	check "the stand-in was asked to power down" grep -q 'system_powerdown received' "$R/stub.log"
	check "the device is on e1000e again" test "$(drvof)" = e1000e
	check "the recorded connection is not brought back, said" bash -c "! nmcli -t -f NAME,DEVICE connection show --active | grep -qx wired-proof:$NIC && grep -q 'left disconnected: it had a connection when the run started' '$R/return.txt'"
	check "no state left" bash -c "! test -e /run/mt1019-kit/card.state"
	# red: a pass with the wrong driver named changes nothing; then a pass undone by restore-all.sh
	rc=0; QEMU=$KIT/guest/vfio-stub.py bash "$KIT/pass-card.sh" --guest "$G" --pci "$P" --driver mt7921e --iface "$NIC" \
		--results "$R/run2" >"$R/pass-wrong.txt" 2>&1 || rc=$?
	check "red: wrong driver named: refused, nothing changed (exit $rc)" bash -c "test $rc != 0 && test \"$(drvof)\" = e1000e"
	QEMU=$KIT/guest/vfio-stub.py bash "$KIT/pass-card.sh" --guest "$G" --pci "$P" --driver e1000e --iface "$NIC" \
		--results "$R/run3" >"$R/pass3.txt" 2>&1
	rc=0; bash "$KIT/restore-all.sh" >"$R/restore-all.txt" 2>&1 || rc=$?
	cat "$R/restore-all.txt"
	check "restore-all.sh returned the card (exit $rc)" bash -c "test $rc = 0 && test \"$(drvof)\" = e1000e"
	check "after restore-all the connection is not brought back" bash -c "! nmcli -t -f NAME,DEVICE connection show --active | grep -qx wired-proof:$NIC"
	;;
air-green | air-red)
	medium=pass; [ "$scenario" = air-red ] && medium=drop-auth
	radios_up "$medium" peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	card_mac=$(cat /sys/class/net/$CARD/address)
	peer_mac=$(ip netns exec peer cat /sys/class/net/wlan1/address)
	rc=0; python3 -I "$KIT/airwatch.py" --iface wlan2 --freq 2462 --seconds 5 --card "$card_mac" --peer "$peer_mac" \
		>"$R/air-refused.txt" 2>&1 || rc=$?
	check "airwatch refuses an unlinked interface without --release (exit $rc)" test "$rc" = 3
	if [ "$scenario" = air-green ]; then
		mode=--anchor
		# the image's NetworkManager leaves all but wlan0 unmanaged by configuration, which `nmcli device set
		# managed yes` cannot override, and a runtime drop-in with `nmcli general reload conf` did not change it here:
		# a drop-in sorting after 90-mt1019.conf (the guest's disk is a throwaway snapshot) and a restart while the
		# card is idle hand it wlan2 for this run
		printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0,except:interface-name:wlan2\n' \
			>/etc/NetworkManager/conf.d/95-mt1019-air.conf
		systemctl restart NetworkManager
		for _ in $(seq 1 60); do nmcli -g GENERAL.STATE device show wlan2 2>/dev/null | grep -q . &&
			! nmcli -g GENERAL.STATE device show wlan2 | grep -q unmanaged && break; sleep 0.5; done
		check "wlan2 is managed by NetworkManager for the anchor" bash -c "nmcli -g GENERAL.STATE device show wlan2 | grep -qv unmanaged"
	else
		mode=--release
	fi
	# the capture starts from the peer command, which ap-test.sh runs once the card's access point is up: only then
	# is the card's address its BSSID (before, NetworkManager scans with a random address); its secrets on stdin go on
	# to peer-join.sh
	mkdir -p /run/mt1019
	cat >/run/mt1019/air-peer.sh <<EOF
#!/bin/bash
card=\$(cat /sys/class/net/$CARD/address)
python3 -I -u $KIT/airwatch.py --iface wlan2 --freq 2462 --seconds 60 --card "\$card" --peer $peer_mac $mode \\
	</dev/null >$R/air.txt 2>&1 &
echo \$! >/run/mt1019/air.pid
for _ in \$(seq 1 90); do grep -q '^listening on' $R/air.txt && break; sleep 0.5; done
exec ip netns exec peer env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan1 --client wpa_supplicant
EOF
	bash "$KIT/ap-test.sh" --iface "$CARD" --joins 2 --timeout 15 --deadline 150 --out "$R/ap" \
		--peer-cmd "bash /run/mt1019/air-peer.sh"
	aw=$(cat /run/mt1019/air.pid 2>/dev/null)
	for _ in $(seq 1 180); do [ -n "$aw" ] && kill -0 "$aw" 2>/dev/null || break; sleep 1; done
	cat "$R/air.txt"
	A=$R/air.txt
	check "the listener heard the card's beacons" has "$A" 'card: beacon to all +[1-9]'
	check "the listener heard the peer's authentication requests" has "$A" 'peer: authentication to the card +[1-9]'
	if [ "$scenario" = air-green ]; then
		check "the listener heard the card's authentication replies" has "$A" 'card: authentication to the peer +[1-9]'
	else
		check "the listener heard no authentication reply from the card" bash -c "! grep -q 'card: authentication to the peer' '$A'"
	fi
	check "the listener's interface is back, no monitor left" bash -c "test -e /sys/class/net/wlan2 && ! test -e /sys/class/net/mt1019mon0"
	if [ "$scenario" = air-green ]; then
		check "the anchor access point was up and is gone" bash -c "grep -q 'anchor access point up on 2462' '$R/air.txt' && ! nmcli -t -f NAME connection show | grep -qx mt1019-anchor"
		rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
		systemctl restart NetworkManager
	fi
	check "no address in the capture's output" bash -c "! grep -E '([0-9a-f]{2}:){5}[0-9a-f]{2}' '$A'"
	;;
sets | sets-b)
	# every candidate mt76 set through the kit's own swap and restore; no MT7922 here, so the PCI driver only
	# registers: this proves that each set loads, initialises and unloads on the published kernel, and the scripts
	list="c0-v7.3.4-control c1-v7.3.4+spe_idx c2-v7.3.4+join-roc c3-v7.3.4+spe_idx+join-roc c4-v7.3.6-mt76
		c5-v7.3.1-mt76 c7-v7.0.14-mt76 c8-v6.18.65-mt76"
	# sets-b: the second lane's sets (row 1019, second part), mounted as /sets by guest-run.sh with SETS=
	[ "$scenario" = sets-b ] && list="c11-v7.3.4+roc-grant c12-v7.3.4+spe_idx+join-roc+roc-grant c13-v7.3.4+mgmt-ac-queue c14-v7.3.4+bss-before-sta c15-v7.3.4+mgmt-as-group c16-v7.3.4+mgmt-rate-control c17-v7.3.4+fixed-rate-power-offset c18-v7.3.4+efuse-dump c19-v7.3.4+bss-before-sta+mgmt-rate-control c20-v7.3.4+ap-without-he c21-v7.3.4+ap-bss-without-he c22-v7.3.4+unii3-at-unii1-power c23-v7.3.4+no-pm-while-ap"
	for set in $list; do
		mark=$(journalctl -k -n0 --show-cursor --no-pager | sed -n 's/^-- cursor: //p')
		rc=0; bash "$KIT/swap-modules.sh" "$SETS/$set" >"$R/$set-swap.txt" 2>&1 || rc=$?
		t=""; for m in mt76 mt76_connac_lib mt792x_lib mt7921_common mt7921e; do t="$t$(cat /sys/module/$m/taint 2>/dev/null || echo -)"; done
		check "$set: swap-modules.sh loads all five (exit $rc, taints $t)" test "$rc:$t" = "0:OEOEOEOEOE"
		if [ "$set" = c17-v7.3.4+fixed-rate-power-offset ]; then
			pp=/sys/module/mt76_connac_lib/parameters/mt1019_fixed_rate_power_offset
			check "$set: the power offset parameter reads -9 by default" test "$(cat $pp 2>/dev/null)" = -9
			check "$set: the parameter takes 0 (as shipped) and -9 again at run time" bash -c "echo 0 >$pp && test \$(cat $pp) = 0 && echo -9 >$pp && test \$(cat $pp) = -9"
		fi
		if [ "$set" = c18-v7.3.4+efuse-dump ]; then
			check "$set: the efuse file's code is in the loaded mt7921-common" bash -c "grep -q ' mt7921_mt1019_efuse_show' /proc/kallsyms && grep -q ' mt7921_mcu_read_efuse_block' /proc/kallsyms"
		fi
		rc=0; bash "$KIT/restore-modules.sh" >"$R/$set-restore.txt" 2>&1 || rc=$?
		check "$set: restore-modules.sh leaves none loaded, as before (exit $rc)" bash -c "test $rc = 0 && ! test -d /sys/module/mt7921e && ! test -d /sys/module/mt76"
		journalctl -k --no-pager --after-cursor="$mark" >"$R/$set-kernel.txt"
		check "$set: no kernel warning, oops or bug while loaded" bash -c "! grep -E -i 'WARNING:|Oops|BUG:|Call Trace|general protection' '$R/$set-kernel.txt'"
	done
	check "restore-all: nothing left in force" bash -c "MAIN_SESSION_RUNS_THIS=1 bash $KIT/restore-all.sh | grep -q 'already\|nothing to undo'"
	;;
swap)
	for s in measure.sh swap-modules.sh restore-modules.sh swap-firmware.sh restore-firmware.sh ap-test.sh restore-all.sh peer-join.sh; do
		rc=0; env -u MAIN_SESSION_RUNS_THIS bash "$KIT/$s" >/dev/null 2>&1 </dev/null || rc=$?
		check "$s refuses to start without MAIN_SESSION_RUNS_THIS=1 (exit $rc)" test "$rc" = 64
	done
	radios_up pass router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	measure "$R/m1-shipped" 2 --ap 2.4GHz=$B24 --ap 5GHz=$B5
	check "shipped hwsim: 4 of 4 joins at the first frame" test "$(grep -c 'outcome associated' "$R/m1-shipped/summary.txt")" = 4
	check "shipped hwsim untainted" test -z "$(cat /sys/module/mac80211_hwsim/taint)"
	radios_down
	bash "$KIT/swap-modules.sh" "$SETS/hwsim-v7.3.4-proof" "$CARD"
	check "after the swap hwsim is the set's file (taint OE)" test "$(cat /sys/module/mac80211_hwsim/taint)" = OE
	check "the set got the modprobe.d options (3 radios)" test -e /sys/class/net/wlan2
	radios_up pass router
	measure "$R/m2-set" 2 --ap 2.4GHz=$B24 --ap 5GHz=$B5
	check "set's hwsim: 4 of 4 joins at the first frame" test "$(grep -c 'outcome associated' "$R/m2-set/summary.txt")" = 4
	# firmware: the kernel's own lookup through the runtime path (test_firmware), then the kit's swap and restore
	param=/sys/module/firmware_class/parameters/path
	before=$(cat "$param")
	mkdir -p /run/mt1019/fwA
	printf 'mt1019 proof firmware A\n' >/run/mt1019/fwA/mt1019-proof.bin
	modprobe test_firmware
	printf '%s' /run/mt1019/fwA >"$param"
	printf 'mt1019-proof.bin' >/sys/devices/virtual/misc/test_firmware/trigger_request 2>/dev/null
	check "the loader found the file through the runtime path" test "$(cat /dev/test_firmware 2>/dev/null)" = "mt1019 proof firmware A"
	printf '\0' >"$param"
	rc=0; printf 'mt1019-proof.bin' >/sys/devices/virtual/misc/test_firmware/trigger_request 2>/dev/null || rc=$?
	check "with the path emptied the file is no longer found" test "$rc" != 0
	check "an empty path is written back exactly (one NUL byte)" test -z "$(cat "$param")"
	rmmod test_firmware
	FW=$R/fw-folder; mkdir -p "$FW/mediatek"
	printf 'x' >"$FW/mediatek/placeholder.bin"
	printf 'commit\tproof\nram_code_build\t20991231235959\npatch_build\t20991231235959a\n' >"$FW/FIRMWARE-INFO"
	(cd "$FW" && sha256sum mediatek/* FIRMWARE-INFO >SHA256SUMS)
	inject() { # emulate the card's two firmware lines once the driver comes back: RAM build, patch build
		# the reload is seen by a new phy index (cfg80211 never reuses one); watching the module's directory missed
		# an rmmod and insmod done within one poll
		local build=$1 patch=${2:-${1}a} before n
		before=$(ls /sys/class/ieee80211 2>/dev/null | sed 's/^phy//' | sort -n | tail -n1)
		for _ in $(seq 1 600); do
			n=$(ls /sys/class/ieee80211 2>/dev/null | sed 's/^phy//' | sort -n | tail -n1)
			[ -n "$n" ] && [ "$n" -gt "${before:--1}" ] && break
			sleep 0.1
		done
		sleep 0.5
		printf 'mac80211_hwsim emulated: HW/SW Version: 0x0, Build Time: %s\n' "$patch" >/dev/kmsg
		printf 'mac80211_hwsim emulated: WM Firmware Version: ____000000, Build Time: %s\n' "$build" >/dev/kmsg
	}
	radios_down
	printf 'mac80211_hwsim emulated: HW/SW Version: 0x0, Build Time: 20260724143257a\n' >/dev/kmsg
	printf 'mac80211_hwsim emulated: WM Firmware Version: ____000000, Build Time: 20260724143402\n' >/dev/kmsg
	inject 20991231235959 & ij=$!
	rc=0; KIT_FW_DRIVER=mac80211_hwsim bash "$KIT/swap-firmware.sh" "$FW" "$CARD" || rc=$?
	wait $ij
	check "swap-firmware.sh: path set, the set's driver reloaded, the wanted build seen (exit $rc)" test "$rc" = 0
	check "the reload kept the candidate set (taint OE)" test "$(cat /sys/module/mac80211_hwsim/taint)" = OE
	check "the path points at the folder" test "$(cat "$param")" = "$FW"
	inject 20200101000000 & ij=$!
	rc=0; KIT_FW_DRIVER=mac80211_hwsim bash "$KIT/swap-firmware.sh" "$FW" "$CARD" || rc=$?
	wait $ij
	check "negative control: another build seen, swap-firmware.sh fails (exit $rc)" test "$rc" != 0
	# restore-all undoes the firmware path, then the modules, newest first; the driver line it waits for is emulated
	inject 20260724143402 20260724143257a & ij=$!
	KIT_FW_DRIVER=mac80211_hwsim bash "$KIT/restore-all.sh"; rc=$?
	wait $ij
	check "restore-all.sh succeeded (exit $rc)" test "$rc" = 0
	check "the firmware path is as before ('$before')" test "$(cat "$param")" = "$before"
	check "hwsim is the shipped module again (untainted)" test -z "$(cat /sys/module/mac80211_hwsim/taint)"
	check "nothing left in force" bash -c "MAIN_SESSION_RUNS_THIS=1 bash $KIT/restore-all.sh | grep -q 'already\|nothing to undo'"
	radios_up pass router
	measure "$R/m3-restored" 2 --ap 2.4GHz=$B24 --ap 5GHz=$B5
	check "restored hwsim: 4 of 4 joins at the first frame" test "$(grep -c 'outcome associated' "$R/m3-restored/summary.txt")" = 4
	;;
chan-green)
	# the A10's way: the peer (wlan2) joins through NetworkManager, disconnected with autoconnect off before, as the
	# A10 is; mt7921e loaded without a device so that the record's probes are checked by this kernel
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	modprobe mt7921e
	python3 -I "$KIT/nl80211probe.py" channels "$CARD" >"$R/channels.txt" 2>&1
	grep -E '^(5745|5180|5220|2412|5260|2472) MHz' "$R/channels.txt"
	peer_before=$(nmcli -g GENERAL.STATE,GENERAL.AUTOCONNECT device show wlan2 | tr '\n' ' ')
	bash "$KIT/ap-channel-test.sh" --iface "$CARD" --role ap --channels "149 36 44 1 52" --joins 2 --timeout 30 \
		--deadline 400 --lock-wait 60 --out "$R/run" \
		--peer-cmd "env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan2"
	S=$R/run/summary.txt
	for ch in 36 44 1; do
		blk=$(awk -v c="## channel $ch " 'index($0, c) == 1 {on = 1; print; next} /^## / {on = 0} on' "$S")
		f=$(sed -n 's/^## channel [0-9]* (\([0-9]*\) MHz).*/\1/p' <<<"$blk")
		check "channel $ch: 2 of 2 joins" grep -q 'peer joins: 2 of 2 connected' <<<"$blk"
		check "channel $ch: the card's beacons read at the peer at $f MHz" grep -q -E "beacons at the peer: the access point's beacons: median -?[0-9]+ dBm" <<<"$blk"
		check "channel $ch: two join lines, each connected on the peer's side and authorized on the card's" \
			test "$(grep -c -E '^join [12]: peer connected .*\|\| station card heard .*auth [1-9][0-9]* \(-?[0-9]+ dBm\).*card sent .*auth [1-9][0-9]* \(acked [1-9][0-9]*, not acked 0\).*station state reached 4' <<<"$blk")" = 2
		check "channel $ch: the card's counters compared (ethtool, before and after)" grep -q -E '^card counters changed \(before to after\): .*\+[0-9]' <<<"$blk"
		check "channel $ch: the peer as found afterwards" grep -q 'peer baseline: as found' <<<"$blk"
		check "channel $ch: the station's card as found afterwards" grep -q "station's card baseline: as found" <<<"$blk"
		check "channel $ch: the access point counted the peer's frames and their level" grep -q -E "access point's side: peer 1 heard \(nl80211 RX frame\): .*auth [0-9]+ \(median -?[0-9]+ dBm" <<<"$blk"
		check "channel $ch: the ethtool snapshot's channel counter is $f" grep -q -x "channel: $f" "$R/run/ap-ch$ch/snap/before-ethtool.txt"
		check "channel $ch: the record held all 25 probes" test "$(grep -c '^[pr]:mt1019/' "$R/run/ap-ch$ch/trace/probes.txt")" = 25
	done
	for ch in 149 52; do
		line=$(awk -v c="## channel $ch " 'index($0, c) == 1 {getline; print; exit}' "$S")
		echo "channel $ch: $line"
		grep -q "^$( [ $ch = 149 ] && echo 5745 || echo 5260 ) MHz usable" "$R/channels.txt" && usable=yes || usable=no
		if [ "$usable" = yes ]; then
			blk=$(awk -v c="## channel $ch " 'index($0, c) == 1 {on = 1; print; next} /^## / {on = 0} on' "$S")
			check "channel $ch: usable in this domain, so joined (2 of 2)" grep -q 'peer joins: 2 of 2' <<<"$blk"
		else
			check "channel $ch: refused with the radio's own word, and the run went on" grep -q -E '^refused: the radio.s channel list says [0-9]+ MHz (disabled|no-IR)|^refused: the access point did not start' <<<"$line"
		fi
	done
	check "the peer is as it was before the run ($peer_before)" test "$(nmcli -g GENERAL.STATE,GENERAL.AUTOCONNECT device show wlan2 | tr '\n' ' ')" = "$peer_before"
	chan_common_checks "$R/run"
	rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
	;;
chan-red)
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	modprobe mt7921e
	peer="env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan2"
	# the lock file made by another user's job (as `flock FILE` run by that user makes it): the kernel refuses root
	# an O_CREAT open of it in the sticky /var/tmp (fs.protected_regular); the kit opens an existing one without
	rm -f /var/tmp/a10-bench.lock
	runuser -u nobody -- flock /var/tmp/a10-bench.lock true
	sysctl -q -w fs.protected_regular=2   # the station's value (read there 2026-11-30); the guest boots with 0
	pr=$(sysctl -n fs.protected_regular)
	rc=0; flock -w 2 /var/tmp/a10-bench.lock true 2>"$R/flock-root.txt" || rc=$?
	echo "fs.protected_regular=$pr; root's 'flock FILE' on nobody's lock file: exit $rc: $(cat "$R/flock-root.txt")"
	if [ "$pr" != 0 ]; then
		check "root's own 'flock FILE' is refused on another user's lock file in /var/tmp (protected_regular $pr)" test "$rc" != 0
	fi
	for spec in "1 beacon,probe-resp" "2 auth" "3 assoc-resp" "4 eapol"; do
		set -- $spec
		medium_set "drop:$CARD:$2" || { check "medium for step $1" false; continue; }
		bash "$KIT/ap-channel-test.sh" --iface "$CARD" --role ap --channels 36 --joins 1 --timeout 25 --deadline 300 \
			--lock-wait 30 --out "$R/step$1" --peer-cmd "$peer"
		S=$R/step$1/summary.txt
		check "card's $2 dropped: the peer names step $1" grep -q -E "^join 1: peer stopped at step $1 " "$S"
		check "card's $2 dropped: the medium dropped them" grep -q -E "${2%%,*}_dropped [1-9]" "$R/medium.log"
		check "card's $2 dropped: the peer as found" grep -q 'peer baseline: as found' "$S"
		sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/<radio>/g' "$R/medium.log" >"$R/step$1/medium.log"
	done
	check "the peer held the bench lock though another user made its file" grep -q 'bench lock /var/tmp/a10-bench.lock held for this run' "$R/step1/ap-ch36/ap/peer.txt"
	check "step 1: the beacons were not heard at the peer" grep -q 'beacons at the peer: the access point is in none of 3 scans' "$R/step1/summary.txt"
	check "step 2: the card's replies not acknowledged, the peer's tries acknowledged and not answered" \
		bash -c "grep -q -E '^join 1: .*retry gaps: acked-no-answer [1-9].*station card heard .*auth [1-9][0-9]* .*card sent .*auth [1-9][0-9]* \(acked 0, not acked [1-9]' '$R/step2/summary.txt'"
	check "step 3: authenticated on both sides, no association" bash -c "grep -q -E '^join 1: .*authenticated [1-9].*assoc tries [1-9].*station card heard .*assoc-req [1-9].*card sent .*assoc-resp [1-9][0-9]* \(acked 0' '$R/step3/summary.txt'"
	check "step 4: associated, key exchange not finished; the card reached state 3, not 4" bash -c "grep -q -E '^join 1: .*associated [1-9].*station state reached 3' '$R/step4/summary.txt'"
	# the A10's bench lock held by another job: the peer says so and changes nothing
	medium_set pass
	( exec 8</var/tmp/a10-bench.lock; flock 8; exec sleep 200 ) & holder=$!
	sleep 1
	peer_before=$(nmcli -g GENERAL.STATE,GENERAL.AUTOCONNECT device show wlan2 | tr '\n' ' ')
	bash "$KIT/ap-channel-test.sh" --iface "$CARD" --role ap --channels 36 --joins 1 --timeout 25 --deadline 300 \
		--lock-wait 5 --out "$R/locked" --peer-cmd "$peer"
	kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
	check "the holder is gone and the lock free again" bash -c 'exec 9</var/tmp/a10-bench.lock && flock -n 9'
	check "lock held elsewhere: the peer says it could not get it within 5 s" grep -q -E 'the peer did not run: could not get the bench lock /var/tmp/a10-bench.lock within 5 s' "$R/locked/summary.txt"
	check "lock held elsewhere: the summary names the holder and how long it has run" grep -q -E 'could not get the bench lock .*\(held by (a job of )?process [0-9]+ \(sleep\), running for [0-9]+ s\)' "$R/locked/summary.txt"
	check "lock held elsewhere: the peer changed nothing" test "$(nmcli -g GENERAL.STATE,GENERAL.AUTOCONNECT device show wlan2 | tr '\n' ' ')" = "$peer_before"
	for o in step1 step2 step3 step4 locked; do chan_common_checks "$R/$o"; done
	rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
	;;
ap-back)
	# the end of the card's access point on a machine found connected (2026-11-30: the Wi-Fi baseline is disconnected,
	# no connection is brought back): green, the home profile with autoconnect off: left disconnected and said; red,
	# NetworkManager reconnecting by itself (the profile and the device with autoconnect on): caught as NOT as found
	radios_up pass router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	nmcli --wait 30 connection up home >/dev/null 2>&1
	check "setup: the card is connected to the router" bash -c "nmcli -g GENERAL.STATE device show $CARD | grep -q '^100'"
	printf 'card 02:00:00:00:00:00\n' | bash "$KIT/ap-test.sh" --serve --iface "$CARD" --band bg --channel 6 \
		--deadline 20 --out "$R/green" 2>&1 | grep -v '^MT1019-SERVE' >"$R/green.txt"
	cat "$R/green.txt"
	check "green: left disconnected, said" has "$R/green.txt" 'left disconnected: it had a connection when the run started'
	check "green: the baseline line says disconnected, not brought back" has "$R/green.txt" 'baseline: disconnected \(Wi-Fi enabled, state [0-9]+, autoconnect [a-z]+, no connection\); a connection was up when the run started and is not brought back'
	check "green: home not brought back" bash -c "! nmcli -t -f NAME,DEVICE connection show --active | grep -qx home:$CARD"
	nmcli --wait 30 connection up home >/dev/null 2>&1
	rm -f /run/mt1019-serve-in; mkfifo /run/mt1019-serve-in
	bash "$KIT/ap-test.sh" --serve --iface "$CARD" --band bg --channel 6 --deadline 150 --out "$R/red" \
		</run/mt1019-serve-in > >(grep -v '^MT1019-SERVE' >"$R/red.txt") 2>&1 &
	srv=$!
	exec 7>/run/mt1019-serve-in
	printf 'card 02:00:00:00:00:00\n' >&7
	for _ in $(seq 1 60); do grep -q 'access point up' "$R/red.txt" 2>/dev/null && break; sleep 1; done
	# red: another hand brings the home connection up on the card during the run; the end must catch it
	nmcli --wait 30 connection up home >/dev/null 2>&1
	exec 7>&-
	wait "$srv"; sleep 1
	cat "$R/red.txt"
	check "red: a connection brought up by another hand during the run is caught" has "$R/red.txt" 'baseline: NOT as found: a Wi-Fi connection is up after the run'
	nmcli connection down home >/dev/null 2>&1
	check "no address in the results" bash -c "! grep -r -E '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}' '$R/green' '$R/red'"
	check "no connection identifier (UUID) in the way back's lines" bash -c "! grep -q -E '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-' '$R/green.txt' '$R/red.txt'"
	nmcli connection delete home >/dev/null 2>&1; rm -f /run/mt1019-serve-in
	;;
survey)
	# the second machine's reading without debugfs (continuation 7): nl80211's survey, once and sampled
	radios_up pass router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	home_profile
	nmcli --wait 30 connection up home >/dev/null 2>&1
	python3 -I "$KIT/nl80211probe.py" survey "$CARD" >"$R/once.txt" 2>&1
	python3 -I "$KIT/nl80211probe.py" survey "$CARD" 4 1 >"$R/series.txt" 2>&1
	cat "$R/once.txt" "$R/series.txt"
	check "survey once: every channel line has its times, or the driver says it gives none" bash -c "grep -q -E '^[0-9]+ MHz.*: (time|busy|rx|tx|no times)' '$R/once.txt' || grep -q 'gives no survey' '$R/once.txt'"
	check "survey sampled: the channel followed named, four readings" bash -c "grep -q '^# survey of' '$R/series.txt' && test \$(grep -c '^sample ' '$R/series.txt') = 4"
	check "survey sampled: the busy-time line" has "$R/series.txt" '^busy time per second: '
	check "survey sampled: hwsim's flat counters are said to show nothing, not read as an idle channel" has "$R/series.txt" 'counters did not move during the run'
	check "no address in the survey output" bash -c "! grep -q -E '([0-9a-fA-F]{2}:){5}' '$R/once.txt' '$R/series.txt'"
	# channel-view.py (continuation 12) on a real kernel: the survey and ethtool parts; hwsim has no mt76 debugfs, so
	# the MIB part must say it was not read, not fail
	rc=0; env -u MAIN_SESSION_RUNS_THIS python3 -I "$KIT/channel-view.py" --iface "$CARD" --seconds 2 --out "$R/view-refused.txt" >/dev/null 2>&1 || rc=$?
	check "channel-view.py refuses without MAIN_SESSION_RUNS_THIS (exit $rc)" test "$rc" != 0
	rc=0; MAIN_SESSION_RUNS_THIS=1 python3 -I "$KIT/channel-view.py" --iface "$CARD" --seconds 4 --out "$R/view.txt" >/dev/null 2>&1 || rc=$?
	cat "$R/view.txt"
	check "channel-view.py: exit 0, samples of the channel in use (exit $rc)" bash -c "test $rc = 0 && test \$(grep -c -E '^mono [0-9.]+, [0-9]+ MHz' '$R/view.txt') -ge 3"
	check "channel-view.py: no mt76 debugfs here, said, not failed" has "$R/view.txt" '^# MIB words not read: .* has no regidx/regval'
	check "channel-view.py: the summary written" has "$R/view.txt" '^# [0-9]+ samples; medians per sample: busy'
	rc=0; MAIN_SESSION_RUNS_THIS=1 python3 -I "$KIT/channel-view.py" --iface "$CARD" --seconds 2 --no-mib --out "$R/view-nomib.txt" >/dev/null 2>&1 || rc=$?
	check "channel-view.py --no-mib: exit 0, says no MIB word was read (exit $rc)" bash -c "test $rc = 0 && grep -q 'MIB words read: none (--no-mib)' '$R/view-nomib.txt'"
	check "no address in the channel view" bash -c "! grep -q -E '([0-9a-fA-F]{2}:){5}' '$R/view.txt' '$R/view-nomib.txt'"
	# continuation 16: every network in the scan results, numbered and never named, and the interface's own channel
	python3 -I -B "$KIT/nl80211probe.py" elements-all "$CARD" >"$R/elements-all.txt" 2>&1; rc=$?
	python3 -I -B "$KIT/nl80211probe.py" iface "$CARD" >"$R/iface.txt" 2>&1
	cat "$R/elements-all.txt" "$R/iface.txt"
	check "elements-all: networks listed with their level and elements (exit $rc)" bash -c "test $rc = 0 && grep -q -E '^network 1 at [0-9]+ MHz, -?[0-9]+ dBm' '$R/elements-all.txt' && grep -q 'rates:' '$R/elements-all.txt'"
	check "iface: the card's own frequency and width" bash -c "grep -q -E '^$CARD: [0-9]+ MHz, width [0-9]+ MHz' '$R/iface.txt'"
	check "no address or network name in either" bash -c "! grep -q -E '([0-9a-fA-F]{2}:){5}' '$R/elements-all.txt' '$R/iface.txt' && ! grep -q -F '$SSID' '$R/elements-all.txt'"
	# mib-map.py (continuation 14): gated; on a radio without mt76's debugfs it stops and says why, writing nothing
	rc=0; env -u MAIN_SESSION_RUNS_THIS python3 -I "$KIT/mib-map.py" --iface "$CARD" --seconds 2 --out "$R/map-refused.tsv" >/dev/null 2>&1 || rc=$?
	check "mib-map.py refuses without MAIN_SESSION_RUNS_THIS (exit $rc)" bash -c "test $rc != 0 && ! test -e '$R/map-refused.tsv'"
	rc=0; MAIN_SESSION_RUNS_THIS=1 python3 -I "$KIT/mib-map.py" --iface "$CARD" --seconds 2 --out "$R/map.tsv" >"$R/map.txt" 2>&1 || rc=$?
	cat "$R/map.txt"
	check "mib-map.py: no mt76 debugfs here, said, nothing written (exit $rc)" bash -c "test $rc != 0 && grep -q 'has no regidx/regval' '$R/map.txt' && ! test -e '$R/map.tsv'"
	nmcli connection delete home >/dev/null 2>&1
	;;
vis)
	# visibility.py (continuation 18): wlan2 plays the A10 as a watcher (ssid-seen on its own scan list); green on 36
	# and 1; red: a watcher that lists nothing gives no verdict, never "not seen"
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	w="nmcli device wifi rescan ifname wlan2 >/dev/null 2>&1; sleep 6; python3 -I -B $KIT/nl80211probe.py ssid-seen wlan2 {ssid}"
	auto0=$(nmcli -g GENERAL.AUTOCONNECT device show "$CARD" | head -n1)
	MAIN_SESSION_RUNS_THIS=1 python3 -I -B "$KIT/visibility.py" --iface "$CARD" --channels "36 1" --reads 1 --settle 3 \
		--a10 "$w" --out "$R/vis.txt" >/dev/null 2>&1
	echo "visibility exit $?"
	cat "$R/vis.txt"
	check "vis: the watcher sees the run's network on 36 and on 1" bash -c "test \$(grep -c 'A10: seen' '$R/vis.txt') = 2"
	check "vis: no network name and no address in the output" bash -c "! grep -q -E 'mt1019-vis-|([0-9a-f]{2}:){5}' '$R/vis.txt'"
	check "vis: hwsim has no mt76 counter, and that is said" has "$R/vis.txt" "the card's own count: not available: no mt76 debugfs"
	check "vis: the baseline read and reported by lib.sh" has "$R/vis.txt" '^# ([0-9:]+ )?baseline: as found'
	check "vis: the card left disconnected, no profile left" bash -c "! nmcli -t -f DEVICE connection show --active | grep -qx $CARD && ! nmcli -t -f NAME connection show | grep -q '^mt1019-vis'"
	check "vis: the autoconnect flag put back as found" bash -c "test \"\$(nmcli -g GENERAL.AUTOCONNECT device show $CARD | head -n1)\" = '$auto0'"
	MAIN_SESSION_RUNS_THIS=1 python3 -I -B "$KIT/visibility.py" --iface "$CARD" --channels "36" --reads 1 --settle 1 \
		--no-mib --a10 "true" --out "$R/vis-red.txt" >/dev/null 2>&1
	cat "$R/vis-red.txt"
	check "vis red: a watcher that lists nothing gives no verdict" has "$R/vis-red.txt" 'A10: no verdict \(the watcher listed nothing fresh'
	;;
bringup)
	# bringup-count.py (continuation 19): four traced bring-ups on 36, two from the disconnected state and two hopping
	# from 40; the stand-in watcher (wlan2 through ssid-seen) sees every other bring-up and is alive in the others,
	# and its command holds an awk program's braces
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	auto0=$(nmcli -g GENERAL.AUTOCONNECT device show "$CARD" | head -n1)
	w="c=/run/mt1019-alt; n=\$(cat \$c 2>/dev/null || echo 0); echo \$((n+1)) >\$c; if [ \$((n % 2)) = 0 ]; then nmcli device wifi rescan ifname wlan2 >/dev/null 2>&1; sleep 6; python3 -I -B $KIT/nl80211probe.py ssid-seen wlan2 {ssid} | awk '{print}'; else echo 'fresh entries of any network: 3 (age under 25000 ms)'; fi"
	MAIN_SESSION_RUNS_THIS=1 python3 -I -B "$KIT/bringup-count.py" --iface "$CARD" --channels 36 --modes "cold hop" \
		--count 2 --hop-channel 40 --gap 2 --settle 2 --reads 1 --trace --trace-seconds 3 --a10 "$w" \
		--out "$R/bc" >"$R/bc.stdout" 2>&1
	echo "bringup-count exit $?"
	cat "$R/bc/summary.txt"
	check "bringup: four bring-ups, one line each" bash -c "test \$(grep -c '| channel  36 |' '$R/bc/summary.txt') = 4"
	check "bringup: counts per mode, seen 1 and unseen 1" bash -c "grep -q 'channel 36, cold: seen 1, unseen 1' '$R/bc/summary.txt' && grep -q 'channel 36, hop: seen 1, unseen 1' '$R/bc/summary.txt'"
	check "bringup: every bring-up traced and reduced to a record with steps" bash -c "for d in '$R'/bc/bringup-00[1-4]; do test -s \$d/trace/trace.txt && grep -q '^+' \$d/record.txt || exit 1; done"
	check "bringup: a seen and an unseen record compared in each mode" bash -c "test \$(grep -c 'records compared: bring-up' '$R/bc/summary.txt') = 2"
	check "bringup: no network name and no address in the summaries and records" bash -c "! grep -r -q -E 'mt1019-bc-|([0-9a-f]{2}:){5}' '$R'/bc/summary.txt '$R'/bc/bringup-*/summary.txt '$R'/bc/bringup-*/record.txt"
	check "bringup: the card left disconnected, no profile left" bash -c "! nmcli -t -f DEVICE connection show --active | grep -qx $CARD && ! nmcli -t -f NAME connection show | grep -q '^mt1019-bc'"
	check "bringup: the autoconnect flag put back as found" bash -c "test \"\$(nmcli -g GENERAL.AUTOCONNECT device show $CARD | head -n1)\" = '$auto0'"
	check "bringup: the baseline read and reported by lib.sh" has "$R/bc/summary.txt" '^# ([0-9:]+ )?baseline: as found'
	;;
listen)
	# the direct listener (continuation 20): wlan2, left unmanaged, listens on one frequency with a control network on
	# 5220 MHz (hostapd on wlan1 in the peer namespace); the counter takes it as its A10 watcher, three listens a start
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage
	ip link set wlan2 up
	printf 'interface=wlan1\ndriver=nl80211\nssid=mt1019-ctl\nhw_mode=a\nchannel=44\n' >/run/mt1019-ctl.conf
	ip netns exec peer hostapd -B -P /run/mt1019-ctl.pid /run/mt1019-ctl.conf >"$R/ctl-hostapd.txt" 2>&1
	sleep 3
	L="python3 -I -B $KIT/nl80211probe.py listen wlan2"
	$L mt1019-none 5180 5220 >"$R/listen-alive.txt" 2>&1; echo "listen exit $?"; cat "$R/listen-alive.txt"
	check "listen: an absent network on a live control is 'not heard', the control counted" has "$R/listen-alive.txt" '^verdict: not heard \(listener alive: 1 networks'
	check "listen: the scan was flushed, passive, on the two frequencies" has "$R/listen-alive.txt" '^listen: passive and flushed on 5180 and 5220 MHz; started after [0-9]+ busy retries; results in'
	MAIN_SESSION_RUNS_THIS=1 python3 -I -B "$KIT/bringup-count.py" --iface "$CARD" --channels 36 --modes cold --count 2 \
		--gap 1 --settle 3 --listens 3 --no-mib --a10 "$L {ssid} {freq} 5220" --out "$R/bcl" >"$R/bcl.stdout" 2>&1
	echo "bringup-count exit $?"
	cat "$R/bcl/summary.txt"
	check "listen: the counter reports the share heard per start" has "$R/bcl/summary.txt" 'share heard per start \(A10 listens\): 3/3, 3/3; in all 6 of 6 listens'
	check "listen: each listen heard, from a beacon (the listener sends nothing)" bash -c "grep -h '^listen' '$R'/bcl/bringup-00[12]/summary.txt | grep -c 'A10: seen (-\?[0-9]* dBm, from a beacon, in this listen)' | grep -qx 6"
	check "listen: no network name and no address" bash -c "! grep -r -q -E 'mt1019-(bc|ctl|none)|([0-9a-f]{2}:){5}' '$R/bcl' '$R/listen-alive.txt'"
	kill "$(cat /run/mt1019-ctl.pid)" 2>/dev/null; sleep 2
	$L mt1019-none 5180 5220 >"$R/listen-dead.txt" 2>&1; cat "$R/listen-dead.txt"
	check "listen red: nothing on the control and nothing heard gives no verdict" has "$R/listen-dead.txt" '^verdict: no verdict \(the control frequency heard nothing\)'
	;;
calm)
	# the calm step (continuation 22): a saved hotspot profile as the person's, hostapd's control network on 44, wlan2
	# as the A10 (listener and joining peer through peer-join.sh --hold), stand-in phone commands
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	printf 'interface=wlan1\ndriver=nl80211\nssid=mt1019-ctl\nhw_mode=a\nchannel=44\n' >/run/mt1019-ctl.conf
	ip netns exec peer hostapd -B -P /run/mt1019-ctl.pid /run/mt1019-ctl.conf >"$R/ctl-hostapd.txt" 2>&1
	sleep 10
	nmcli connection add type wifi con-name mt1019-saved-hotspot ifname "$CARD" autoconnect no ssid mt1019-calm-net \
		802-11-wireless.mode ap 802-11-wireless.band a wifi-sec.key-mgmt wpa-psk wifi-sec.psk "guest passphrase one" \
		ipv4.method shared ipv6.method disabled >/dev/null
	saved0=$(nmcli -s -g 802-11-wireless.ssid,802-11-wireless.channel,802-11-wireless-security.psk connection show mt1019-saved-hotspot | md5sum)
	auto0=$(nmcli -g GENERAL.AUTOCONNECT device show "$CARD" | head -n1)
	sleep 3
	MAIN_SESSION_RUNS_THIS=1 bash "$KIT/peer-join.sh" --iface wlan2 --hold 30 </dev/null >"$R/peer-refuse.txt" 2>&1
	echo "refusal exit $?" >>"$R/peer-refuse.txt"
	MAIN_SESSION_RUNS_THIS=1 python3 -I -B "$KIT/calm-step.py" --iface "$CARD" --profile mt1019-saved-hotspot \
		--candidates "36 40 44 48" --minute 5 --listen-seconds 30 \
		--a10-listen "python3 -I -B $KIT/nl80211probe.py listen wlan2 {ssid} {freq} 5220" \
		--a10-join "MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan2 --joins 3 --hold 15 --calm-pause 5 --ip dhcp --deadline 300 --scans 1" \
		--phone-list "true" --phone-state "true" --phone-minutes 1 --out "$R/calm.txt" >"$R/calm.stdout" 2>&1
	echo "calm-step exit $?"
	cat "$R/calm.txt"
	check "calm: the six parts in one file" bash -c "for k in 1 2 3 4 5 6; do grep -q \"^## \$k\\.\" '$R/calm.txt' || exit 1; done"
	check "calm: the occupancy reading chose the highest free channel" has "$R/calm.txt" '^chosen: channel 48 \(no other network covers it; the highest free channel first'
	check "calm: the network up once on it" has "$R/calm.txt" '^## 2\. the network up once on channel 48 \(5240 MHz\)'
	check "calm: the listener's share" has "$R/calm.txt" '^share heard: [1-9][0-9]* of [0-9]+ listens with a live control'
	check "calm: one join, held (ping where installed)" bash -c "grep -q 'join 1: connected after [0-9]* ms; held 15 s' '$R/calm.txt' && grep -q -E 'hold: (ping [0-9]+ of [0-9]+ answered|15 s; ping is not installed here)' '$R/calm.txt' && grep -q 'peer joins: 1 of 3 connected' '$R/calm.txt'"
	check "calm: no network name, passphrase or address" bash -c "! grep -q -E 'mt1019-calm-net|guest passphrase|([0-9a-f]{2}:){5}' '$R/calm.txt'"
	check "calm: the saved profile untouched, no volatile profile left" bash -c "test \"\$(nmcli -s -g 802-11-wireless.ssid,802-11-wireless.channel,802-11-wireless-security.psk connection show mt1019-saved-hotspot | md5sum)\" = '$saved0' && ! nmcli -t -f NAME connection show | grep -qx mt1019-calm"
	check "calm: the card left disconnected, autoconnect as found" bash -c "! nmcli -t -f DEVICE connection show --active | grep -qx $CARD && test \"\$(nmcli -g GENERAL.AUTOCONNECT device show $CARD | head -n1)\" = '$auto0'"
	check "calm red: peer-join.sh refuses --hold without --ip dhcp" bash -c "grep -q -- '--hold needs --ip dhcp' '$R/peer-refuse.txt' && grep -q 'refusal exit 2' '$R/peer-refuse.txt'"
	;;
chan-mirror)
	# wlan2 plays the A10 as access point (ap-test.sh --serve through NetworkManager), the card joins it
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan2
	nmcli device set wlan2 autoconnect no
	modprobe mt7921e
	mkdir -p "$R/a10"
	mirror="cd $R/a10 && env MAIN_SESSION_RUNS_THIS=1 bash $KIT/ap-test.sh --serve --iface wlan2"
	for spec in "green pass 36" "green24 pass 1" "card-not-on-air drop:$CARD:auth 36" "reply-not-heard drop:wlan2:auth 36"; do
		set -- $spec
		medium_set "$2" || { check "medium for $1" false; continue; }
		bash "$KIT/ap-channel-test.sh" --iface "$CARD" --role mirror --channels "$3" --joins 2 --timeout 25 \
			--deadline 300 --lock-wait 30 --out "$R/$1" --mirror-cmd "$mirror"
		sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/<radio>/g' "$R/medium.log" >"$R/$1/medium.log"
	done
	for o in green green24; do
		S=$R/$o/summary.txt
		check "$o: the card joined the A10 2 of 2" grep -q 'card joins: 2 of 2 connected' "$S"
		check "$o: the A10 heard the card's authentication, with its level" grep -q -E "the A10 heard: the card heard \(nl80211 RX frame\): .*auth [1-9][0-9]* \(median -?[0-9]+ dBm" "$S"
		check "$o: the A10's replies acknowledged by the card" grep -q -E 'the A10 heard: the card asked: auth requests [1-9][0-9]*, replies [1-9][0-9]* \(acked [1-9][0-9]*, not acked 0\)' "$S"
		check "$o: the card's trace has its attempts, answered" grep -q -E '^card trace band [0-9.]+GHz: [1-9][0-9]* of [1-9][0-9]* attempts answered' "$S"
		check "$o: the A10 as found afterwards" grep -q "the A10's baseline: as found" "$S"
		check "$o: the card as found afterwards" grep -q 'card peer baseline: as found' "$S"
	done
	S=$R/card-not-on-air/summary.txt
	check "card's frames not on the air: the A10 heard no authentication from the card" bash -c "grep -q 'the A10 heard: the card asked: auth requests 0,' '$S' && ! grep -q -E 'the A10 heard: the card heard .*auth [1-9]' '$S'"
	check "card's frames not on the air: the card stopped at step 2, its tries never acknowledged (no-ack)" grep -q -E '^join 1: card stopped at step 2 .*retry gaps: no-ack [1-9]' "$S"
	S=$R/reply-not-heard/summary.txt
	check "reply not heard: the A10 heard the card's authentication, with its level" grep -q -E "the A10 heard: the card heard \(nl80211 RX frame\): .*auth [1-9][0-9]* \(median -?[0-9]+ dBm" "$S"
	check "reply not heard: the A10's replies never acknowledged by the card" grep -q -E 'the A10 heard: the card asked: auth requests [1-9][0-9]*, replies [1-9][0-9]* \(acked 0, not acked [1-9]' "$S"
	check "reply not heard: the card stopped at step 2, its tries acknowledged and not answered" grep -q -E '^join 1: card stopped at step 2 .*retry gaps: acked-no-answer [1-9]' "$S"
	for o in green green24 card-not-on-air reply-not-heard; do chan_common_checks "$R/$o"; done
	rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
	;;
chan-both)
	# four radios: wlan1 and wlan2 the two-band router (hostapd in a namespace), wlan3 the peer through
	# NetworkManager; one command runs the card as client, then as access point
	modprobe mac80211_hwsim radios=4
	radios_up pass router || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	nm_manage wlan3
	nmcli device set wlan3 autoconnect no
	home_profile
	modprobe mt7921e
	bash "$KIT/ap-channel-test.sh" --iface "$CARD" --role both --channels "36 1" --joins 2 --timeout 25 --deadline 300 \
		--lock-wait 30 --out "$R/run" --profile home --ap 2.4GHz=$B24 --ap 5GHz=$B5 \
		--peer-cmd "env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan3"
	S=$R/run/summary.txt
	check "client role: the measured bands, from each attempt's frequency, off-pin attempts named" bash -c "grep -q -E '^client band [0-9.]+GHz: attempts [1-9]' '$S' && grep -q '^client attempts on another band than the one the join was pinned to: ' '$S'"
	check "client role: measure.sh's per-band attempts equal the record's" bash -c "diff <(sed -n 's/^client band \([0-9.]*GHz\): attempts \([0-9]*\),.*/\1 \2/p' '$S' | sort) <(sed -n 's/^client trace band \([0-9.]*GHz\): [0-9]* of \([0-9]*\) attempts.*/\1 \2/p' '$S' | sort)"
	check "client role: the record's per-band lines" grep -q -E '^client trace band [0-9.]+GHz: [0-9]+ of [1-9][0-9]* attempts answered' "$S"
	check "client role: counters compared" grep -q -E '^card counters changed \(before to after\)' "$S"
	check "access point role, channels 36 and 1: 2 of 2 joins each" test "$(grep -c 'peer joins: 2 of 2 connected' "$S")" = 2
	check "the home profile is not left active" bash -c "! nmcli -t -f NAME connection show --active | grep -qx home"
	check "the run's own terminal lines name no address and no profile" bash -c "! grep -E '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}|--profile home' '$R/proof.log'"
	chan_common_checks "$R/run"
	rm -f /etc/NetworkManager/conf.d/95-mt1019-air.conf
	;;
probe-try)
	# which form of a cfg80211 probe argument names the interface on this kernel (row 1019, continuation 4)
	radios_up pass peer || { echo "PROOF $scenario FAIL (setup)"; systemctl poweroff; exit 1; }
	T=/sys/kernel/tracing
	defs=(
		"p:mt1019try/a1 cfg80211_rx_mgmt_ext fc=+0(info->buf):u16 dev=wdev->netdev->name"
		"p:mt1019try/a2 cfg80211_rx_mgmt_ext fc=+0(info->buf):u16 dev=wdev->netdev->name:string"
		"p:mt1019try/a3 cfg80211_rx_mgmt_ext fc=+0(info->buf):u16 phy=wdev->wiphy->dev.kobj.name:string"
		"p:mt1019try/a4 cfg80211_rx_mgmt_ext fc=+0(info->buf):u16 ifi=wdev->netdev->ifindex:s32 wid=wdev->identifier:u32"
		"p:mt1019try/t1 cfg80211_mlme_mgmt_tx fc=+0(params->buf):u16 cookie=cookie:u64 dev=wdev->netdev->name"
		"p:mt1019try/t4 cfg80211_mlme_mgmt_tx fc=+0(params->buf):u16 cookie=cookie:u64 ifi=wdev->netdev->ifindex:s32"
	)
	mkdir $T/instances/mt1019try
	for d in "${defs[@]}"; do
		: >$T/error_log
		if echo "$d" >>$T/kprobe_events 2>/dev/null; then
			n=${d%% *}; n=${n#*/}; echo "mt1019try:$n" >>$T/instances/mt1019try/set_event; echo "ACCEPTED $d"
		else echo "REFUSED $d: $(tr '\n' ' ' <$T/error_log)"; fi
	done
	echo 1 >$T/instances/mt1019try/tracing_on
	bash "$KIT/ap-test.sh" --iface "$CARD" --band a --channel 36 --joins 1 --timeout 20 --deadline 200 --out "$R/ap" \
		--peer-cmd "ip netns exec peer env MAIN_SESSION_RUNS_THIS=1 bash $KIT/peer-join.sh --iface wlan1 --client wpa_supplicant --scans 0"
	echo 0 >$T/instances/mt1019try/tracing_on
	echo "card ifindex $(cat /sys/class/net/$CARD/ifindex)"
	grep -E " (a[1-4]|t[14]): " $T/instances/mt1019try/trace | sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/g' | head -40
	rmdir $T/instances/mt1019try
	for d in "${defs[@]}"; do n=${d%% *}; echo "-:${n#p:}" >>$T/kprobe_events 2>/dev/null; done
	;;
*) echo "unknown scenario '$scenario'"; fails=1 ;;
esac
radios_down
[ "$fails" = 0 ] && echo "PROOF $scenario PASS" || echo "PROOF $scenario FAIL ($fails checks)"
sync
systemctl poweroff
