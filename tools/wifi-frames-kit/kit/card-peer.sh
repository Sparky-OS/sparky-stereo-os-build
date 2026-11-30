#!/bin/bash
# card-peer.sh --phase ap5|ap24 --peer-cmd 'COMMAND' [--card-dir DIR] [--wait-minutes M]
# The host's side of a card run (pass-card.sh): waits until the guest's access point for PHASE is up (the guest
# writes DIR/ready-PHASE and its throwaway name, passphrase and BSSID as DIR/ap.ssid, ap.pass, ap.bssid, mode 0600),
# feeds those three lines to COMMAND on its standard input (peer-join.sh on the A10, as with ap-test.sh), then writes
# DIR/done-PHASE so the guest counts and moves on. Prints no secret and no address.
set -euo pipefail
. "$(dirname -- "$0")/lib.sh"
kit_gate card-peer.sh
kit_need_root card-peer.sh
phase="" peer="" cardd=$KIT_STATE_DIR/card wait=20
while [ $# -gt 0 ]; do
	case $1 in
	--phase) phase=$2; shift 2 ;;
	--peer-cmd) peer=$2; shift 2 ;;
	--card-dir) cardd=$2; shift 2 ;;
	--wait-minutes) wait=$2; shift 2 ;;
	*) die "unknown argument $1" ;;
	esac
done
case $phase in ap5 | ap24) ;; *) die "--phase ap5 or ap24" ;; esac
[ -n "$peer" ] || die "--peer-cmd is needed"
say "waiting up to $wait min for the guest's access point ($phase)"
for _ in $(seq 1 $((wait * 60))); do [ -e "$cardd/ready-$phase" ] && break; sleep 1; done
[ -e "$cardd/ready-$phase" ] || die "the guest's access point ($phase) did not come up within $wait min"
rc=0
cat "$cardd/ap.ssid" "$cardd/ap.pass" "$cardd/ap.bssid" | bash -c "$peer" 2>&1 | mask || rc=$?
: >"$cardd/done-$phase"
say "peer command finished (exit $rc); the guest counts $phase now"
