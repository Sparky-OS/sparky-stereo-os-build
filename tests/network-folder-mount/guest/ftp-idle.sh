#!/bin/bash
# Row 681, in the guest as root: an rclone FTP mount left idle, then listed again, with rclone's options as given
#   ftp-idle.sh LABEL IDLE_SECONDS RCLONE_OPTIONS...
set -u
. /kit/guest/lib.sh
label=$1; idle=$2; shift 2
mp=/home/person/ftpidle-$label; P mkdir -p "$mp"
pw=$(rclone obscure - </secrets/person)
runuser -u person -- env HOME=/home/person PW="$pw" MP="$mp" sh -c 'printf "[network]\ntype = ftp\nhost = fileserver\nuser = person\npass = %s\n" "$PW" | exec env -u PW rclone mount network:/srv/ftp "$MP" --config /dev/stdin --vfs-cache-mode writes --cache-dir /home/person/.cache/kio-mount-folder/ftpidle-'"$label"' '"$*" &
unset pw
for _ in $(seq 1 100); do grep -q " $mp " /proc/self/mountinfo && break; sleep 0.2; done
rpid=$(pgrep -u person -n -x rclone)
t() { local t0; t0=$(date +%s.%N); local out; out=$(P timeout 90 ls "$mp/$2" 2>&1); local rc=$?; echo "$(now) [$label] $1 rc=$rc $(awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $t0}")s ${out:0:60}" | tr '\n' ' '; echo; }
t "root listing at once" .
P sh -c "echo idle > $mp/idle-$label.txt"; sleep 7
sleep "$idle"; t "first listing of Projects after ${idle} s idle" Projects
t "first listing of Projects/2026 right after" Projects/2026
rm -f /srv/ftp/idle-$label.txt
kill -TERM "$rpid"; sleep 2
