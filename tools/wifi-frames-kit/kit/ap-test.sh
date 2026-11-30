#!/bin/bash
# ap-test.sh --iface IF --peer-cmd 'COMMAND' [--joins N] [--band bg|a] [--channel C] [--timeout S] [--deadline S]
#            [--out DIR]
# The card as a throwaway access point, joined from a second machine:
#   * a volatile NetworkManager profile (nmcli connection add save no): never written to disk, deleted at the end;
#   * WPA2 with AES only, like the hotspot of 2026-11-29; its name (mt1019-XXXXXX) and its passphrase are made for
#     this run, kept in its memory and in one private file on /run while the access point starts (NetworkManager
#     reads secrets from a file), never printed or logged;
#   * wpa_supplicant's debug level is raised for the run (its AP-mode lines say whether each reply was acknowledged)
#     and put back to what it was;
#   * COMMAND runs peer-join.sh on the second machine; it gets the name, the passphrase and the access point's BSSID
#     on standard input, for example
#       --peer-cmd 'ssh a10 sudo -n env MAIN_SESSION_RUNS_THIS=1 bash mt1019-kit/peer-join.sh --iface A10_IFACE'
#   * at the end the connection that was active on IF before the run is activated again.
# Output: what the card saw (count_ap.py) and what the peer saw (each join), addresses masked.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface="" peer="" joins=5 band=bg channel=11 timeout=40 deadline=600 out=""
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--peer-cmd) peer=$2; shift 2 ;;
	--joins) joins=$2; shift 2 ;;
	--band) band=$2; shift 2 ;;
	--channel) channel=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--deadline) deadline=$2; shift 2 ;;
	--out) out=$2; shift 2 ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$iface" ] && [ -n "$peer" ] || die "--iface and --peer-cmd are needed"
[ -e "/sys/class/net/$iface" ] || die "no interface $iface"
case $band in bg | a) ;; *) die "--band is bg or a" ;; esac
case $joins$channel$timeout$deadline in *[!0-9]*) die "--joins, --channel, --timeout and --deadline want numbers" ;; esac
out=${out:-$PWD/ap-test-$(date +%Y%m%d-%H%M%S)}
mkdir -p -- "$out"
con=mt1019-test-ap
wpa=(fi.w1.wpa_supplicant1 /fi/w1/wpa_supplicant1 fi.w1.wpa_supplicant1)

before=$(nm_active_uuid "$iface")
old_level=$(busctl get-property "${wpa[@]}" DebugLevel 2>/dev/null | sed -n 's/^s "\(.*\)"$/\1/p' || true)
old_keys=$(busctl get-property "${wpa[@]}" DebugShowKeys 2>/dev/null | awk '{print $2}' || true)
priv=$(mktemp -d -p /run mt1019-ap.XXXXXX)
kit_journal "do ap-test $iface ${before:-none} ${old_level:-unknown}"

finish() {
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
	if [ -n "$before" ]; then
		nmcli --wait 60 connection up uuid "$before" ifname "$iface" >/dev/null 2>&1 &&
			say "the connection active before the run is up again" ||
			say "the connection active before the run did not come up within 60 s: NetworkManager keeps trying"
	fi
	kit_journal "undo ap-test $iface ${before:-none} ${old_level:-unknown}"
}
trap finish EXIT HUP INT TERM

ssid="mt1019-$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')"
pass=$(python3 -I -c 'import secrets; print(secrets.token_urlsafe(18))')
printf '802-11-wireless-security.psk:%s\n' "$pass" >"$priv/secrets"

nmcli connection delete "$con" >/dev/null 2>&1 || true
nmcli connection add save no type wifi con-name "$con" ifname "$iface" autoconnect no ssid "$ssid" \
	802-11-wireless.mode ap 802-11-wireless.band "$band" 802-11-wireless.channel "$channel" \
	wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp wifi-sec.psk-flags 2 \
	ipv4.method shared ipv6.method disabled >/dev/null
[ "$old_keys" = true ] && busctl set-property "${wpa[@]}" DebugShowKeys b false
busctl set-property "${wpa[@]}" DebugLevel s debug 2>/dev/null || say "could not raise wpa_supplicant's debug level: the card's side will not be counted"
since=$(date +%s)
nmcli --wait 30 connection up "$con" passwd-file "$priv/secrets" >/dev/null || die "the access point did not start"
rm -f -- "$priv/secrets"
bssid=$(cat "/sys/class/net/$iface/address")
say "access point up on $iface (band $band, channel $channel, WPA2 AES); joining from the peer, $joins times"

rc=0
printf '%s\n%s\n%s\n' "$ssid" "$pass" "$bssid" |
	timeout "$((deadline + 30))" bash -c "$peer --joins $joins --timeout $timeout --deadline $deadline" 2>&1 |
	mask | tee "$out/peer.txt" || rc=$?
pass=""
sleep 2
journalctl -o json --no-pager --since "@$since" _COMM=wpa_supplicant | python3 -I "$KIT_DIR/count_ap.py" >"$out/card.txt"
journalctl -o short-monotonic --no-pager --since "@$since" _COMM=wpa_supplicant |
	grep -E 'authentication|association|TX status|acknowledge|AP-STA|inactivity|AP-ENABLED|AP-DISABLED' | mask >"$out/card-lines.txt" || true
{
	echo "# ap-test.sh $(date -u +%FT%TZ), kernel $(uname -r), driver $(iface_driver "$iface"), band $band channel $channel"
	echo "## the card's side (wpa_supplicant)"
	cat "$out/card.txt"
	echo "## the peer's side"
	grep -E 'join [0-9]+:|peer joins:|own network|band card-ap|own tries|not counted' "$out/peer.txt" || echo "(no peer lines; peer command exit $rc)"
} >"$out/summary.txt"
cat -- "$out/summary.txt"
