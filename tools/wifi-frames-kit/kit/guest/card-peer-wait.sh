#!/bin/bash
# card-peer-wait.sh CARD_DIR PHASE MINUTES: ap-test.sh's peer command inside a card guest. Takes the access point's
# name, passphrase and BSSID on standard input, leaves them for the host's card-peer.sh (mode 0600, removed after),
# marks the phase ready, and waits for the host's done marker (or MINUTES).
set -euo pipefail
umask 077
d=${1:?card dir}; phase=${2:?phase}; minutes=${3:-10}
IFS= read -r ssid; IFS= read -r pass; IFS= read -r bssid || true
printf '%s\n' "$ssid" >"$d/ap.ssid"; printf '%s\n' "$pass" >"$d/ap.pass"; printf '%s\n' "$bssid" >"$d/ap.bssid"
rm -f -- "$d/done-$phase"
: >"$d/ready-$phase"
echo "$(date +%H:%M:%S) $phase: access point ready for the host's peer; waiting up to $minutes min"
for _ in $(seq 1 $((minutes * 60))); do [ -e "$d/done-$phase" ] && break; sleep 1; done
rm -f -- "$d/ap.ssid" "$d/ap.pass" "$d/ap.bssid" "$d/ready-$phase"
[ -e "$d/done-$phase" ] && echo "$(date +%H:%M:%S) peer joins: host side done" || echo "$(date +%H:%M:%S) peer joins: host side did not finish within $minutes min"
