#!/bin/bash
# card-test.sh CARD_DIR RESULTS: the guest side of a card run (pass-card.sh), under the guest's own kernel.
# Finds the card (driver $CARD_DRIVER, default mt7921e, or $CARD_IFACE), records the kernel, driver and firmware lines,
# then: the card as access point on 5 GHz channel 36 and on 2.4 GHz channel 11 (ap-test.sh; the host's card-peer.sh
# brings the A10's joins), then the card as a client of the network named in CARD_DIR/client.{ssid,pass,bssid}, if
# the host left them there (measure.sh, a volatile profile). Counts go to RESULTS; nothing secret or addressed.
set -uo pipefail
d=${1:?card dir}; R=${2:?results}; K=/kit
pmin=$(sed -n 's/.*mt1019\.phase_minutes=\([0-9]*\).*/\1/p' /proc/cmdline); pmin=${pmin:-10}
joins=${CARD_JOINS:-5}
mkdir -p "$R"
say() { echo "$(date +%H:%M:%S) $*"; }
ifc=${CARD_IFACE:-}
for _ in $(seq 1 120); do
	[ -n "$ifc" ] && break
	for n in /sys/class/net/*; do
		[ "$(basename -- "$(readlink -f "$n/device/driver" 2>/dev/null)" 2>/dev/null)" = "${CARD_DRIVER:-mt7921e}" ] && ifc=$(basename "$n") && break
	done
	[ -n "$ifc" ] || sleep 1
done
[ -n "$ifc" ] || { say "no interface of driver ${CARD_DRIVER:-mt7921e} within 120 s"; exit 1; }
for _ in $(seq 1 60); do nmcli -g GENERAL.STATE device show "$ifc" 2>/dev/null | grep -qv unmanaged && break; sleep 1; done
{
	echo "kernel: $(uname -r)"
	echo "interface: $ifc, driver ${CARD_DRIVER:-mt7921e}"
	for m in mt76 mt7921e mac80211 cfg80211; do echo "$m: $(modinfo -F version $m 2>/dev/null) srcversion $(modinfo -F srcversion $m 2>/dev/null)"; done
	journalctl -k -o cat --no-pager | grep -E 'HW/SW Version|WM Firmware|ASIC revision' | tail -3
	python3 -I "$K/nl80211probe.py" wiphy "$ifc" 2>&1
	python3 -I "$K/nl80211probe.py" reg 2>&1 | head -5
} | sed -E 's/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/<mac>/g' >"$R/context.txt"
say "card $ifc under $(uname -r)"
rc=0
for spec in "ap5 a 36" "ap24 bg 11"; do
	set -- $spec
	say "phase $1: access point on band $2 channel $3"
	bash "$K/ap-test.sh" --iface "$ifc" --band "$2" --channel "$3" --joins "$joins" --timeout 40 \
		--deadline $(((pmin + 2) * 60)) --out "$R/$1" --peer-cmd "bash $K/guest/card-peer-wait.sh $d $1 $pmin" || rc=1
done
if [ -s "$d/client.ssid" ] && [ -s "$d/client.pass" ] && [ -s "$d/client.bssid" ]; then
	say "phase client: joins to the network the host named"
	nmcli connection delete mt1019-client >/dev/null 2>&1 || true
	nmcli connection add save no type wifi con-name mt1019-client ifname "$ifc" autoconnect no ssid "$(cat "$d/client.ssid")" \
		wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$(cat "$d/client.pass")" >/dev/null
	bash "$K/measure.sh" --iface "$ifc" --profile mt1019-client --ap "client=$(cat "$d/client.bssid")" --joins "$joins" \
		--out "$R/client" || rc=1
	nmcli connection delete mt1019-client >/dev/null 2>&1 || true
	rm -f -- "$d/client.ssid" "$d/client.pass" "$d/client.bssid"
else
	say "phase client: skipped (no client.ssid, client.pass and client.bssid in the card folder)"
fi
for f in "$R"/ap5/summary.txt "$R"/ap24/summary.txt "$R"/client/summary.txt; do [ -f "$f" ] && { echo "== $f"; cat "$f"; }; done >"$R/summary.txt"
say "card run done (exit $rc)"
exit $rc
