#!/bin/bash
# Row 681: a mounted network folder whose server goes away. In the guest, as root, in the background:
#   away.sh LABEL MOUNTS [SECONDS] [MODE]      MOUNTS: one mounted path, or NAME=PATH,NAME=PATH,...
# MODE drop (default): the server's namespace drops every packet (a computer switched off or out of reach);
# MODE stop: the Samba server is stopped (the computer answers, the service refuses).
# The desktop's answers are probed all along (probe.py: Dolphin, plasmashell, kded6). After 10 s the server goes away;
# every 30 s a round of file calls is timed as the person, each in the background with the time left as its limit:
# a new file created (always needs the server), a listing of a sub-folder, 64 KiB read at a new offset of a large file.
# After 20 s an unrelated mount changes the mount table (what makes Solid look at every mount again). After SECONDS
# the server comes back and one more round is timed. Everything lands in /tmp/away-LABEL (timeline.txt, probe-*.tsv).
. /kit/guest/lib.sh
L=${1:?label}; M=${2:?mounted path}; T=${3:-210}; MODE=${4:-drop}
case $M in *=*) IFS=, read -r -a MOUNTS <<<"$M" ;; *) MOUNTS=("m=$M") ;; esac
O=/tmp/away-$L; rm -rf "$O"; mkdir -p "$O"; chmod 777 "$O"
log() { echo "$(now) $*" >>"$O/timeline.txt"; }
timed() { # NAME LIMIT COMMAND...: run as the person, log the exit status and the milliseconds it took
	local n=$1 lim=$2; shift 2
	local s e rc
	s=$(date +%s%N); P timeout "$lim" "$@" >/dev/null 2>>"$O/$n.err"; rc=$?; e=$(date +%s%N)
	log "$n rc=$rc ms=$(( (e - s) / 1000000 ))$( [ $rc -eq 124 ] && echo ' (gave up at the limit)')"
}
round() { # TAG LIMIT: the three calls on every mount
	local e n m
	for e in "${MOUNTS[@]}"; do
		n=${e%%=*}; m=${e#*=}
		timed "$n-create-$1" "$2" touch "$m/away-$1-$RANDOM" &
		timed "$n-list-$1" "$2" ls -la "$m/Projects/2026" &
		timed "$n-read-$1" "$2" dd if="$m/Projects/eight-mebibytes.bin" of=/dev/null bs=64k count=1 skip=$(( RANDOM % 120 )) &
	done
}
for t in dolphin plasmashell kded; do P python3 -I /kit/guest/probe.py $((T + 80)) "$O/probe-$t.tsv" "$t" & done
log "start $L on $M, mode $MODE, $T s away"
round before 30; sleep 10
if [ "$MODE" = stop ]; then
	systemctl stop srv-smbd srv-sshd srv-dav 2>/dev/null; log "away: servers stopped (refused)"
else
	ip netns exec srv nft add table inet mf681away && ip netns exec srv nft add chain inet mf681away incoming \
		'{ type filter hook input priority 0; policy drop; }' && log "away: srv drops every packet" || { log "away: nft FAILED"; exit 1; }
fi
left=$T
for i in 1 2 3 4 5 6 7; do
	round "away$i" "$left"
	[ "$i" = 1 ] && { sleep 20; mkdir -p /mnt/mf681-trigger && mount -t tmpfs mf681-trigger /mnt/mf681-trigger && log "mount table changed"; sleep 10; } || sleep 30
	left=$((left - 30)); [ $left -le 0 ] && break
done
sleep $(( left > 0 ? left : 0 ))
if [ "$MODE" = stop ]; then systemctl start srv-smbd srv-sshd srv-dav 2>/dev/null; else ip netns exec srv nft delete table inet mf681away; fi
log "back: server reachable again"
round back 120
sleep 60
umount /mnt/mf681-trigger 2>/dev/null
log "done"
wait
log "probes ended"
