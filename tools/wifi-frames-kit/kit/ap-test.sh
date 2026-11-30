#!/bin/bash
# ap-test.sh --iface IF --peer-cmd 'COMMAND' [--joins N] [--band bg|a] [--channel C] [--timeout S] [--deadline S]
#            [--lock-wait S] [--snapshot DIR] [--out DIR]
# ap-test.sh --serve --iface IF [--band bg|a] [--channel C] [--deadline S] [--lock FILE] [--lock-wait S] [--out DIR]
# A throwaway access point on IF, joined from another machine:
#   * a volatile NetworkManager profile (nmcli connection add save no): never written to disk, deleted at the end;
#   * --security wpa2 (default): WPA2 with AES only, like the hotspot of 2026-11-29: protected management frames
#     off, which keeps SAE out (NetworkManager's hotspot otherwise offers WPA3's SAE beside WPA2, and a peer that
#     can do SAE takes it: two authentication exchanges per join and a 2 s wait after an acknowledged try);
#     --security transition: NetworkManager's own choice (WPA2 and WPA3 together);
#   * its name (mt1019-XXXXXX) and its passphrase are made for
#     this run, kept in its memory and in one private file on /run while the access point starts (NetworkManager
#     reads secrets from a file), never printed or logged;
#   * before it starts, the radio's own channel list (nl80211probe.py channels): a frequency the radio does not list
#     or lists as disabled is refused without trying; any other is tried, and the kernel's flags for it are given
#     with the reasons when the start fails;
#   * a channel the regulatory domain, NetworkManager or the driver refuses: the access point does not start; the
#     reasons the machine gave (nmcli's error, NetworkManager's, wpa_supplicant's and the kernel's lines) go to
#     DIR/refused.txt, the summary says "refused", and the exit status is 4;
#   * wpa_supplicant's debug level is raised for the run (its AP-mode lines say what it heard from each peer, at what
#     level, and whether each reply was acknowledged) and put back to what it was;
#   * at the end the interface's connection, its autoconnect flag and the Wi-Fi switch are as they were found, and
#     the last line says so ("baseline: as found").
# With --peer-cmd (the card as access point, run on the station): COMMAND runs peer-join.sh on the second machine; it
#   gets the name, the passphrase, the access point's BSSID and its frequency on standard input, and --joins,
#   --timeout, --deadline and --lock-wait (how long the peer waits for its bench lock, default 300 s) after its own
#   arguments, for example
#       --peer-cmd 'ssh a10 sudo -n env MAIN_SESSION_RUNS_THIS=1 bash mt1019-kit/peer-join.sh --iface A10_IFACE'
#   the peer's "peer clock" line gets this machine's clock at its arrival, so the reader can put the peer's join
#   windows on this machine's clock; --snapshot DIR: the card's counters and power table (cardsnap.py) while the
#   access point is up, before the first join (DIR/before-*) and after the last (DIR/after-*), and what changed
#   (DIR/changes.txt).
# With --serve (the mirror test: the A10 as access point, run on the A10 by the station's ap-channel-test.sh): the
#   run holds the A10's bench lock (--lock, default /var/tmp/a10-bench.lock; waits --lock-wait s, exit 75 when it
#   stays taken, nothing changed); once the access point is up it writes four lines "MT1019-SERVE ssid|pass|bssid|
#   freq VALUE" and "MT1019-SERVE ready" on standard output (the caller keeps them in memory and never logs them),
#   reads one line "card ADDR" (the joining card's address, kept in memory: the count then names the card's own
#   frames, its probe requests included, even if it never got as far as asking to join), waits until its standard
#   input is closed (the caller's joins are over) or --deadline, then counts what it heard.
# Output: what the access point saw of each peer (count_ap.py: requests, the level of the frames it heard, replies
# and whether each was acknowledged) and, with --peer-cmd, what the peer saw (each join); addresses masked.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface="" peer="" serve=no joins=5 band=bg channel=11 timeout=40 deadline=600 lock_wait=300 snap="" out="" security=wpa2
lock=/var/tmp/a10-bench.lock
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--peer-cmd) peer=$2; shift 2 ;;
	--serve) serve=yes; shift ;;
	--joins) joins=$2; shift 2 ;;
	--band) band=$2; shift 2 ;;
	--channel) channel=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--deadline) deadline=$2; shift 2 ;;
	--lock) lock=$2; shift 2 ;;
	--lock-wait) lock_wait=$2; shift 2 ;;
	--snapshot) snap=$2; shift 2 ;;
	--security) security=$2; shift 2 ;;
	--out) out=$2; shift 2 ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$iface" ] || die "--iface is needed"
if [ "$serve" = yes ]; then [ -z "$peer" ] || die "--serve and --peer-cmd exclude each other"; else
	[ -n "$peer" ] || die "--peer-cmd (or --serve) is needed"; fi
[ -e "/sys/class/net/$iface" ] || die "no interface $iface"
case $band in bg | a) ;; *) die "--band is bg or a" ;; esac
case $security in wpa2) secargs=(wifi-sec.pmf disable) ;; transition) secargs=() ;; *) die "--security is wpa2 or transition" ;; esac
case $joins$channel$timeout$deadline$lock_wait in *[!0-9]*) die "--joins, --channel, --timeout, --deadline and --lock-wait want numbers" ;; esac
# the channel's centre frequency (IEEE 802.11-2020 E.1: 2.4 GHz 2407 + 5 n, channel 14 at 2484; 5 GHz 5000 + 5 n)
if [ "$band" = a ]; then freq=$((5000 + 5 * channel)); elif [ "$channel" = 14 ]; then freq=2484; else freq=$((2407 + 5 * channel)); fi
out=${out:-$PWD/ap-test-$(date +%Y%m%d-%H%M%S)}
mkdir -p -- "$out"
con=mt1019-test-ap
wpa=(fi.w1.wpa_supplicant1 /fi/w1/wpa_supplicant1 fi.w1.wpa_supplicant1)
head="# ap-test.sh $(date -u +%FT%TZ), kernel $(uname -r), driver $(iface_driver "$iface"), band $band channel $channel ($freq MHz), security $security"
[ "$serve" = no ] || head="$head, serving (the mirror test)"

if [ "$serve" = yes ]; then
	# the bench lock before anything changes (an existing file opened without O_CREAT: fs.protected_regular)
	if [ -e "$lock" ]; then exec 9<"$lock"; else exec 9>>"$lock"; fi || { say "could not open the bench lock $lock: nothing was changed"; exit 75; }
	if ! flock -n 9; then
		say "the bench lock $lock is held by another job: waiting for it, $lock_wait s at most"
		flock -w "$lock_wait" 9 || { say "could not get the bench lock $lock within $lock_wait s: another bench job holds it; nothing was changed"; exit 75; }
	fi
	say "bench lock $lock held for this run"
fi

# the radio's own word on the frequency, before anything changes
chan=$(python3 -I "$KIT_DIR/nl80211probe.py" channels "$iface" 2>/dev/null | grep "^$freq MHz" || true)
if [ -z "$chan" ] || [[ $chan == *disabled* ]]; then
	{ echo "$head"; echo "refused: the radio's channel list says ${chan:-nothing of $freq MHz} (not tried)"; } | tee "$out/summary.txt"
	exit 4
fi

nm_baseline_read "$iface"
before=$BL_CON
old_level=$(busctl get-property "${wpa[@]}" DebugLevel 2>/dev/null | sed -n 's/^s "\(.*\)"$/\1/p' || true)
old_keys=$(busctl get-property "${wpa[@]}" DebugShowKeys 2>/dev/null | awk '{print $2}' || true)
priv=$(mktemp -d -p /run mt1019-ap.XXXXXX)
kit_journal "do ap-test $iface ${before:-none} ${old_level:-unknown}"
say "$iface as found: $(nm_baseline_text "$BL_RADIO" "$BL_STATE" "$BL_AUTO" "$BL_CON")"

finish() {
	local rc=$?
	trap - EXIT HUP INT TERM
	nmcli connection down "$con" >/dev/null 2>&1 || true
	nmcli connection delete "$con" >/dev/null 2>&1 || true
	rm -rf -- "$priv"
	if [ "$old_keys" = true ]; then
		busctl set-property "${wpa[@]}" DebugShowKeys b true 2>/dev/null || say "could not set DebugShowKeys back to true"
	fi
	if [ -n "$old_level" ]; then
		busctl set-property "${wpa[@]}" DebugLevel s "$old_level" 2>/dev/null &&
			say "wpa_supplicant debug level back to $old_level" || say "could not set wpa_supplicant's debug level back to $old_level"
	fi
	nm_baseline_restore "$iface"
	if [ -n "$before" ]; then
		nmcli --wait 60 connection up uuid "$before" ifname "$iface" >/dev/null 2>&1 &&
			say "the connection active before the run is up again" ||
			say "the connection active before the run did not come up within 60 s: NetworkManager keeps trying"
	fi
	sleep 2
	local bl
	bl=$(nm_baseline_report "$iface") || rc=5
	printf '%s\n' "$bl"
	printf 'access point %s\n' "${bl#* }" >>"$out/summary.txt"
	kit_journal "undo ap-test $iface ${before:-none} ${old_level:-unknown}"
	exit "$rc"
}
trap finish EXIT HUP INT TERM

if [ "$BL_RADIO" = disabled ]; then
	nmcli radio wifi on && say "Wi-Fi switched on for the run (switched off again at the end)"
	sleep 3
fi
ssid="mt1019-$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')"
pass=$(python3 -I -c 'import secrets; print(secrets.token_urlsafe(18))')
printf '802-11-wireless-security.psk:%s\n' "$pass" >"$priv/secrets"

nmcli connection delete "$con" >/dev/null 2>&1 || true
nmcli connection add save no type wifi con-name "$con" ifname "$iface" autoconnect no ssid "$ssid" \
	802-11-wireless.mode ap 802-11-wireless.band "$band" 802-11-wireless.channel "$channel" \
	wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp wifi-sec.psk-flags 2 "${secargs[@]}" \
	ipv4.method shared ipv6.method disabled >/dev/null
[ "$old_keys" = true ] && busctl set-property "${wpa[@]}" DebugShowKeys b false
busctl set-property "${wpa[@]}" DebugLevel s debug 2>/dev/null || say "could not raise wpa_supplicant's debug level: the access point's side will not be counted"
since=$(date +%s)
kcur=$(journalctl -n0 --show-cursor --no-pager 2>/dev/null | sed -n 's/^-- cursor: //p' || true)
if ! nmcli --wait 30 connection up "$con" passwd-file "$priv/secrets" >"$priv/nmcli.txt" 2>&1; then
	rm -f -- "$priv/secrets"
	sleep 2
	{
		echo "# the access point did not start on channel $channel ($freq MHz, band $band): what the machine said"
		echo "## the radio's channel list: $chan"
		echo "## nmcli"
		cat -- "$priv/nmcli.txt"
		echo "## NetworkManager, wpa_supplicant and the kernel since the start"
		journalctl -o short-monotonic --no-pager ${kcur:+--after-cursor="$kcur"} _COMM=NetworkManager + \
			_COMM=wpa_supplicant + _TRANSPORT=kernel 2>/dev/null |
			grep -i -E "$iface|channel|AP-|not allowed|no-ir|regulatory|failed|refus|denied|invalid" | tail -n 60 || true
	} | mask >"$out/refused.txt"
	reason=$(grep -m1 -i -E 'not allowed for AP|AP-DISABLED|Failed to set|could not set|channel.*(not|invalid)|Error:' \
		"$out/refused.txt" | sed 's/^.*\(Error: \)/\1/' | cut -c1-200 || true)
	{ echo "$head"; echo "refused: the access point did not start (the radio lists it as: ${chan#"$freq MHz "}): ${reason:-see refused.txt}"; } |
		tee "$out/summary.txt"
	exit 4
fi
rm -f -- "$priv/secrets"
bssid=$(cat "/sys/class/net/$iface/address")
if [ -n "$snap" ]; then
	python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$snap" before || say "the snapshot before the joins failed"
fi

rc=0 card_addr=""
if [ "$serve" = yes ]; then
	say "access point up on $iface (band $band, channel $channel, $freq MHz, WPA2 AES); serving until the caller is done"
	printf 'MT1019-SERVE ssid %s\nMT1019-SERVE pass %s\nMT1019-SERVE bssid %s\nMT1019-SERVE freq %s\nMT1019-SERVE ready\n' \
		"$ssid" "$pass" "$bssid" "$freq"
	pass=""
	card_addr=""
	if IFS= read -r -t "$deadline" first; then
		case $first in "card "*) card_addr=${first#card } ;; esac
		timeout "$deadline" cat >/dev/null 9<&- || say "the caller did not close within $deadline s: counting now"
	fi
	: >"$out/peer.txt"
else
	say "access point up on $iface (band $band, channel $channel, $freq MHz, WPA2 AES); joining from the peer, $joins times"
	printf '%s\n%s\n%s\n%s\n' "$ssid" "$pass" "$bssid" "$freq" |
		timeout "$((lock_wait + deadline + 60))" \
			bash -c "$peer --joins $joins --timeout $timeout --deadline $deadline --lock-wait $lock_wait" 2>&1 |
		while IFS= read -r line; do
			case $line in *"peer clock: "*) line="$line station $(date +%s%6N)" ;; esac
			printf '%s\n' "$line"
		done | mask | tee "$out/peer.txt" || rc=$?
	pass=""
fi
if [ -n "$snap" ]; then
	python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$snap" after || say "the snapshot after the joins failed"
	python3 -I "$KIT_DIR/cardsnap.py" diff "$snap" before after >"$snap/changes.txt" 2>&1 || true
fi
sleep 2
journalctl -o json --no-pager --since "@$since" _COMM=wpa_supplicant |
	python3 -I "$KIT_DIR/count_ap.py" --iface "$iface" ${card_addr:+--card "$card_addr"} >"$out/card.txt"
card_addr=""
journalctl -o short-monotonic --no-pager --since "@$since" _COMM=wpa_supplicant |
	grep -E 'authentication|association|TX status|acknowledge|AP-STA|inactivity|AP-ENABLED|AP-DISABLED|RX frame' | mask >"$out/card-lines.txt" || true
{
	echo "$head"
	echo "## the access point's side (wpa_supplicant on $iface)"
	cat "$out/card.txt"
	if [ "$serve" = no ]; then
		echo "## the peer's side"
		grep -E 'bench lock|beacons: .*(reading|median|none of)|join [0-9]+|peer joins:|peer steps:|peer baseline|own network|band card-ap|own tries|not counted|nothing was changed' "$out/peer.txt" || echo "(no peer lines; peer command exit $rc)"
	fi
	if [ -n "$snap" ] && [ -s "$snap/changes.txt" ]; then
		echo "## the card's counters and power table, before the first join and after the last"
		cat -- "$snap/changes.txt"
	fi
} >"$out/summary.txt"
cat -- "$out/summary.txt"
