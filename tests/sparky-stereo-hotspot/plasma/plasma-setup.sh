#!/bin/bash
# Row 1016, continuation 2: the air for the network applet's proof (the proof guest's radios and uplink), then the
# command channel: the lane drops /results/cmd/NN.sh (its own scripts only) and this runs each once as root, writing
# NN.out and NN.rc beside it; the person's acts (clicks, keys) come from QEMU's own input, not from here.
SCEN=plasma
export SCEN
. /kit/guest/lib.sh
say "PLASMA setup $(date -u +%FT%TZ) kernel $(uname -r)"
radios && say "radios ready"
uplink && say "uplink ready"
mkdir -p /results/cmd
while :; do
	for f in /results/cmd/*.sh; do
		[ -e "$f" ] || continue
		[ -e "${f%.sh}.rc" ] && continue
		bash "$f" >"${f%.sh}.out" 2>&1
		echo $? >"${f%.sh}.rc"
	done
	sleep 1
done
