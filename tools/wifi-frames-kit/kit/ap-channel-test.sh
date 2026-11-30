#!/bin/bash
# ap-channel-test.sh --iface IF [--role ROLES] [--channels "149 36 44 1"] [--joins N] [--timeout S] [--deadline S]
#                    [--lock-wait S] [--security wpa2|transition] [--out DIR] [--no-probes]
#                    [--peer-cmd 'COMMAND'] [--mirror-cmd 'COMMAND'] [--profile NAME --ap LABEL=BSSID ...]
# The card's 5 GHz fault, told apart per channel and per role, for one module set, in one command (row 1019,
# continuation 4). ROLES is a comma list of:
#   ap      the card as access point on each channel (ap-test.sh), the A10 joining it (--peer-cmd: peer-join.sh on
#           the A10, which takes the A10's bench lock); the record (trace-joins.sh) runs around each channel, the
#           card's counters and power table are read while the access point is up, before the first join and after
#           the last (cardsnap.py)
#   mirror  the A10 as access point on each channel (--mirror-cmd: ap-test.sh --serve on the A10, which takes the
#           A10's bench lock), the card joining it as a client (peer-join.sh here) under the record: the A10's
#           supplicant says whether the card's frames reached it and at what level, the card's trace says what the
#           card sent and what came back
#   client  RETIRED against the home router (2026-11-30: the home network is not to be connected on Wi-Fi on the
#           station or the A10): the card as a client of a throwaway or named test network only, measure.sh's pinned
#           joins (--profile with --test-network, --ap LABEL=BSSID) under the record. A shared channel is measured
#           with the card as access point on it (ap) and the A10 and the phone as peers
#   both = client,ap   all = client,ap,mirror   (default: ap)
# A channel the radio, the regulatory domain, NetworkManager or the driver refuses is reported as refused with the
# reason the machine gave, and the run goes on to the next. Per channel DIR/<role>-ch<N>/ keeps every file; DIR/
# summary.txt has one block per channel and role, one line per join. Addresses masked everywhere.
# What it changes and how that is undone: only what the scripts it runs change, each journalled and undone by itself
# (and by restore-all.sh after a kill): the tracefs instance and probes (trace-joins.sh), the volatile access point
# profile and the supplicant's debug level (ap-test.sh), the volatile client profile (peer-join.sh), the client
# joins (measure.sh); no connection is brought back after a step (the Wi-Fi baseline is disconnected).
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface="" roles=ap channels="149 36 44 1" joins=5 timeout=30 deadline=900 lock_wait=300 out="" probes=() security=wpa2
peer="" mirror="" profile="" aps=() test_network=no
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--role) roles=$2; shift 2 ;;
	--channels) channels=$2; shift 2 ;;
	--joins) joins=$2; shift 2 ;;
	--timeout) timeout=$2; shift 2 ;;
	--deadline) deadline=$2; shift 2 ;;
	--lock-wait) lock_wait=$2; shift 2 ;;
	--out) out=$2; shift 2 ;;
	--no-probes) probes=(--no-probes); shift ;;
	--security) security=$2; shift 2 ;;
	--peer-cmd) peer=$2; shift 2 ;;
	--mirror-cmd) mirror=$2; shift 2 ;;
	--profile) profile=$2; shift 2 ;;
	--test-network) test_network=yes; shift ;;
	--ap) aps+=(--ap "$2"); shift 2 ;;
	*) die "unknown argument $1" ;;
	esac
done
case $roles in both) roles=client,ap ;; all) roles=client,ap,mirror ;; esac
[ -n "$iface" ] && [ -e "/sys/class/net/$iface" ] || die "--iface names no interface"
case $joins$timeout$deadline$lock_wait in *[!0-9]*) die "--joins, --timeout, --deadline and --lock-wait want numbers" ;; esac
for r in ${roles//,/ }; do
	case $r in
	ap) [ -n "$peer" ] || die "--role ap needs --peer-cmd" ;;
	mirror) [ -n "$mirror" ] || die "--role mirror needs --mirror-cmd" ;;
	client) [ "$test_network" = yes ] || die "the client role against the home router is retired (2026-11-30: the home network is not to be connected on Wi-Fi); give --test-network with --profile of a throwaway or named test network"
		[ -n "$profile" ] && [ ${#aps[@]} -gt 0 ] || die "--role client needs --profile and --ap LABEL=BSSID" ;;
	*) die "unknown role $r (ap, mirror, client, both, all)" ;;
	esac
done
for c in $channels; do case $c in *[!0-9]*) die "--channels wants channel numbers" ;; esac; done
out=${out:-$PWD/ap-channel-test-$(date +%Y%m%d-%H%M%S)}
mkdir -p -- "$out"
S=$out/summary.txt
t_start=$(date +%s)
band_of() { [ "$1" -gt 14 ] && echo a || echo bg; }
freq_of() { if [ "$1" -gt 14 ]; then echo $((5000 + 5 * $1)); elif [ "$1" = 14 ]; then echo 2484; else echo $((2407 + 5 * $1)); fi; }
rt_minus_mono() { python3 -I -c 'import time; print("%.6f" % (time.time() - time.monotonic()))'; }

{
	echo "# ap-channel-test.sh $(date -u +%FT%TZ): roles $roles, channels $channels, $joins joins each"
	echo "kernel $(uname -r), $iface driver $(iface_driver "$iface")"
	for m in mt7921e mt7921_common mt792x_lib mt76_connac_lib mt76; do
		[ -d "/sys/module/$m" ] && echo "module $m: srcversion $(cat "/sys/module/$m/srcversion" 2>/dev/null || echo -), taint '$(mod_taint "$m")'"
	done
	journalctl -k -b --no-pager -o cat 2>/dev/null | grep -E 'mt7921e.*(HW/SW Version|WM Firmware Version)' | tail -n 2 | mask || true
} | tee "$S"

run_client() {
	local d=$out/client
	mkdir -p -- "$d"
	echo "## the card as a client of a test network (measure.sh, pinned joins)" >>"$S"
	python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$d/snap" before >/dev/null || true
	bash "$KIT_DIR/trace-joins.sh" --iface "$iface" --out "$d/trace" "${probes[@]}" -- \
		bash "$KIT_DIR/measure.sh" --iface "$iface" --profile "$profile" --test-network "${aps[@]}" --joins "$joins" \
		--timeout "$timeout" --out "$d/measure" || say "the client run ended with an error (its files are kept)"
	python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$d/snap" after >/dev/null || true
	python3 -I "$KIT_DIR/cardsnap.py" diff "$d/snap" before after >"$d/snap/changes.txt" 2>&1 || true
	{
		grep -E '^band |^attempts on another band' "$d/measure/summary.txt" 2>/dev/null | sed 's/^/client /' || true
		grep -E '^band ' "$d/trace/attempts.txt" 2>/dev/null | sed 's/^/client trace /' || true
		grep -E '^(attempt|records of attempt) ' "$d/trace/attempts.txt" 2>/dev/null | sed 's/^/client trace /' || true
		sed 's/^/card /' "$d/snap/changes.txt" 2>/dev/null || true
	} >>"$S"
}

run_ap() { # CHANNEL
	local ch=$1 b f d rc=0
	b=$(band_of "$ch") f=$(freq_of "$ch") d=$out/ap-ch$ch
	mkdir -p -- "$d"
	say "channel $ch ($f MHz): the card as access point"
	bash "$KIT_DIR/trace-joins.sh" --iface "$iface" --out "$d/trace" "${probes[@]}" -- \
		bash "$KIT_DIR/ap-test.sh" --iface "$iface" --band "$b" --channel "$ch" --joins "$joins" --timeout "$timeout" \
		--deadline "$deadline" --lock-wait "$lock_wait" --security "$security" --snapshot "$d/snap" --out "$d/ap" \
		--peer-cmd "$peer" || rc=$?
	if [ "$rc" != 4 ] && [ -s "$d/ap/peer.txt" ]; then
		python3 -I "$KIT_DIR/channel_report.py" windows "$d/ap/peer.txt" >"$d/windows.txt"
		local off skew phy
		skew=$(python3 -I "$KIT_DIR/channel_report.py" skew "$d/ap/peer.txt")
		off=$(python3 -I -c 'import sys; print("%.6f" % (float(sys.argv[1]) + float(sys.argv[2])))' "$(rt_minus_mono)" "$skew")
		phy=$(cat "/sys/class/net/$iface/phy80211/name" 2>/dev/null || true)
		if grep -q '\[mono\]' "$d/trace/clock.txt" 2>/dev/null; then
			python3 -I "$KIT_DIR/read-trace.py" "$d/trace/trace.txt" --kernel "$d/trace/kernel.txt" ${phy:+--phy "$phy"} \
				--netdev "$iface" --windows "$d/windows.txt" --clock-offset "$off" >"$d/reader.txt" 2>&1 || true
			grep '^join ' "$d/reader.txt" >"$d/per-join.txt" || true
			echo "clock: the peer's clock runs ${skew} s ahead of this machine's (from its clock line)" >"$d/clock-note.txt"
		else
			echo "join -: the trace's clock is not mono: the peer's windows were not placed on it" >"$d/per-join.txt"
		fi
	fi
	python3 -I "$KIT_DIR/channel_report.py" ap "$d" "$ch" "$f" >>"$S"
}

run_mirror() { # CHANNEL
	local ch=$1 b f d line ssid="" pass="" bssid="" freq="" ready=no
	b=$(band_of "$ch") f=$(freq_of "$ch") d=$out/mirror-ch$ch
	mkdir -p -- "$d"
	say "channel $ch ($f MHz): the mirror, the A10 as access point"
	: >"$d/mirror.txt"
	coproc MIRROR { bash -c "$mirror --band $b --channel $ch --deadline $deadline --lock-wait $lock_wait --security $security" 2>&1; }
	# copies of the two pipe ends, the originals closed: bash closes a coprocess's descriptors when it reaps it, and
	# the A10's end must see end-of-input only when this side closes its copy
	local rfd wfd mpid=$MIRROR_PID
	exec {rfd}<&"${MIRROR[0]}" {wfd}>&"${MIRROR[1]}"
	eval "exec ${MIRROR[0]}<&- ${MIRROR[1]}>&-"
	while IFS= read -r -t "$((lock_wait + 120))" -u "$rfd" line; do
		case $line in
		"MT1019-SERVE ssid "*) ssid=${line#MT1019-SERVE ssid } ;;
		"MT1019-SERVE pass "*) pass=${line#MT1019-SERVE pass } ;;
		"MT1019-SERVE bssid "*) bssid=${line#MT1019-SERVE bssid } ;;
		"MT1019-SERVE freq "*) freq=${line#MT1019-SERVE freq } ;;
		"MT1019-SERVE ready") ready=yes; break ;;
		*) printf '%s\n' "$line" | mask >>"$d/mirror.txt" ;;
		esac
	done
	if [ "$ready" = yes ]; then
		# the card's permanent address (peer-join.sh's profile joins with it), for the A10's count only (kept in its
		# memory, never printed)
		printf 'card %s\n' "$(cat "/sys/class/net/$iface/phy80211/macaddress")" >&"$wfd" || true
		python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$d/snap" before >/dev/null || true
		printf '%s\n%s\n%s\n%s\n' "$ssid" "$pass" "$bssid" "$freq" |
			bash "$KIT_DIR/trace-joins.sh" --iface "$iface" --out "$d/trace" "${probes[@]}" -- \
			env MAIN_SESSION_RUNS_THIS=1 bash "$KIT_DIR/peer-join.sh" --iface "$iface" --client nmcli --joins "$joins" \
			--timeout "$timeout" --deadline "$deadline" --lock /run/mt1019-mirror-card.lock --lock-wait 5 2>&1 |
			mask >"$d/card-peer.txt" || true
		pass=""
		python3 -I "$KIT_DIR/cardsnap.py" take "$iface" "$d/snap" after >/dev/null || true
		python3 -I "$KIT_DIR/cardsnap.py" diff "$d/snap" before after >"$d/snap/changes.txt" 2>&1 || true
	else
		echo "refused: the A10 did not serve (its lines above)" >>"$d/mirror.txt"
	fi
	exec {wfd}>&-
	while IFS= read -r -t 120 -u "$rfd" line; do printf '%s\n' "$line"; done 2>/dev/null | mask >>"$d/mirror.txt" || true
	exec {rfd}<&-
	wait "$mpid" 2>/dev/null || true
	rm -f /run/mt1019-mirror-card.lock
	python3 -I "$KIT_DIR/channel_report.py" mirror "$d" "$ch" "$f" >>"$S"
}

for r in ${roles//,/ }; do
	case $r in
	client) run_client ;;
	ap) for ch in $channels; do run_ap "$ch"; done ;;
	mirror) for ch in $channels; do run_mirror "$ch"; done ;;
	esac
done
echo "# took $(($(date +%s) - t_start)) s; every file under $out" >>"$S"
say "summary:"
cat -- "$S"
