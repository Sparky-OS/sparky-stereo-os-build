#!/bin/bash
# Row 681, in the guest as root: the checked target swapped for a link to another folder between the check and the
# move. The helper (the shipped binary, unchanged) runs under gdb, stopped at move_mount; at that moment the person
# renames the checked folder away and puts a link to another of their folders in its place; then the helper goes on.
#   race-row.sh HELPER
set -u
H=${1:?helper}
N=/home/person/Network
runuser -u person -- mkdir -p "$N/race" "$N/elsewhere"
runuser -u person -- sh -c "echo untouched > $N/elsewhere/mark.txt"
swap="runuser -u person -- sh -c 'mv $N/race $N/race.checked && ln -s $N/elsewhere $N/race' && echo SWAPPED-AT-move_mount"
out=$(gdb -q -batch -ex 'set breakpoint pending on' -ex 'set follow-exec-mode same' -ex 'break move_mount' -ex run \
	-ex "shell $swap" -ex continue \
	--args env -i PKEXEC_UID=1000 "$H" mount nfs fileserver:/srv/nfs/shared "$N/race" 2>&1)
echo "$out" | grep -E 'SWAPPED|Breakpoint 1,|exited' | sed 's/^/  gdb: /'
mt() { awk -v m="$1" '$5==m{for(i=6;i<=NF;i++) if($i=="-"){print $(i+1), $(i+2); break}}' /proc/self/mountinfo; }
echo "the checked folder (now $N/race.checked): $(mt "$N/race.checked")"
echo "the link $N/race -> $(readlink "$N/race"): mounted there: $(mt "$N/race")$(mt "$N/elsewhere") (none expected)"
echo "the link's destination holds: $(ls "$N/elsewhere" | tr '\n' ' ')"
err=$(env -i PKEXEC_UID=1000 "$H" unmount "$N/race" 2>&1); echo "unmount through the link: rc=$? ${err##*: }"
err=$(env -i PKEXEC_UID=1000 "$H" unmount "$N/race.checked" 2>&1); echo "unmount of the checked folder: rc=$? ${err##*: }"
echo "left: $(mt "$N/race.checked")$(mt "$N/elsewhere") (none expected)"
rm -f "$N/race" "$N/elsewhere/mark.txt"; rmdir "$N/race.checked" "$N/elsewhere"
