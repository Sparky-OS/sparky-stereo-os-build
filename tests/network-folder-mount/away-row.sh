#!/bin/bash
# Row 681: one server-away row, from the host. Dolphin must already show MOUNTED_PATH in the guest's session.
# Starts guest/away.sh in the guest, presses F5 in Dolphin at 15, 75 and 135 s (a person refreshing the folder), takes a
# capture every 20 s, waits for the end, copies the timeline and the probes into EVIDENCE/away-LABEL and prints a summary.
#   away-row.sh LABEL MOUNTED_PATH SECONDS MODE EVIDENCE_DIR
set -euo pipefail
K=$(cd "$(dirname "$0")" && pwd)
L=${1:?label}; M=${2:?path}; T=${3:?seconds}; MODE=${4:?drop or stop}; EV=${5:?evidence folder}
: "${SCRATCH:?}"
Q="python3 -I $K/qmp.py $SCRATCH/q/qmp.sock"
start=$(date -u +%FT%TZ)
"$K/gcmd.sh" "away-$L" 10 <<CMD >/dev/null
setsid nohup /kit/guest/away.sh '$L' '$M' '$T' '$MODE' >/dev/null 2>&1 &
CMD
mkdir -p "$SCRATCH/q/away-$L"
for s in $(seq 5 5 $((T + 100))); do
	sleep 5
	case $s in 15|75|135) $Q keys f5 ;; esac
	[ $((s % 20)) -eq 0 ] && $Q shot "/q/away-$L/t$(printf %03d "$s").png"
done
for _ in $(seq 1 60); do
	out=$("$K/gcmd.sh" "away-$L-end" 5 <<CMD
cat /tmp/away-$L/timeline.txt
CMD
)
	case $out in *'probes ended'*) break ;; esac
	sleep 5
done
end=$(date -u +%FT%TZ)
mkdir -p "$EV/away-$L"
"$K/gcmd.sh" "away-$L-copy" 20 <<CMD >/dev/null
cp /tmp/away-$L/timeline.txt /tmp/away-$L/probe-*.tsv /results/ 2>/dev/null; true
CMD
for f in timeline.txt probe-dolphin.tsv probe-plasmashell.tsv probe-kded.tsv; do
	[ -e "$SCRATCH/results/$f" ] && mv "$SCRATCH/results/$f" "$EV/away-$L/$f"
done
python3 -I "$K/away-summary.py" "$EV/away-$L" | tee "$EV/away-$L/summary.txt"
echo "$start $end"
