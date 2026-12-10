#!/bin/bash
# Row 681: what Dolphin's main thread waits on while a mounted folder's server is away. In the guest, as root:
#   freeze-trace.sh SECONDS        (Dolphin must show the mounted folder; F5 comes from the host)
# strace follows only the main thread (TID = PID) and keeps the file system calls with their durations (-T).
. /kit/guest/lib.sh
T=${1:-90}; O=/tmp/freeze-trace; rm -rf "$O"; mkdir -p "$O"
d=$(pgrep -u person -x dolphin | head -n1)
timeout $((T + 20)) strace -tt -T -p "$d" -e trace=%file,%desc -o "$O/dolphin-main.strace" &
sleep 5
ip netns exec srv nft add table inet mf681away && ip netns exec srv nft add chain inet mf681away incoming '{ type filter hook input priority 0; policy drop; }'
echo "$(now) away" >"$O/timeline.txt"
sleep "$T"
ip netns exec srv nft delete table inet mf681away
echo "$(now) back" >>"$O/timeline.txt"
wait
awk -F'<' '{t=$NF; sub(/>.*/,"",t); if (t+0 >= 1.0) print}' "$O/dolphin-main.strace" >"$O/slow-calls.txt"
echo "$(now) done" >>"$O/timeline.txt"
