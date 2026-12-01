#!/bin/bash
# Row 1016: run a script (standard input) in the Plasma guest through its command channel, as root; wait up to
# SECONDS (default 60) for it to end, then print its output and its exit status. usage: gcmd.sh NAME [SECONDS] < script
C=/var/lib/sparky-lanes/hotspot-links-the-phone-1016/results/cmd
n=${1:?name}; t=${2:-60}
mkdir -p "$C"; rm -f "$C/$n.sh" "$C/$n.out" "$C/$n.rc"
cat >"$C/$n.tmp" && mv "$C/$n.tmp" "$C/$n.sh"
for _ in $(seq 1 "$t"); do [ -e "$C/$n.rc" ] && break; sleep 1; done
cat "$C/$n.out" 2>/dev/null
echo "[$n: exit $(cat "$C/$n.rc" 2>/dev/null || echo 'still running')]"
