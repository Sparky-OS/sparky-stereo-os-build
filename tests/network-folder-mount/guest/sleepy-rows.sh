#!/bin/bash
# Row 681, in the guest as root: the sleeping NAS (guest/sleepy.py at "sleepy", 10.68.1.3) against each route's
# patience. Every row puts the NAS to sleep first, then times the first answer a person would wait for.
#   sleepy-rows.sh DELAY [CONTIMEOUT TIMEOUT]   (DELAY: seconds the NAS takes to wake; rclone's two timeouts, default
#                                                 the launcher's 15s and 40s)
set -u
. /kit/guest/lib.sh
delay=${1:?delay}; ct=${2:-15s}; to=${3:-40s}
H=/usr/lib/x86_64-linux-gnu/libexec/kio-mount-folder-admin
say() { echo "$(now) [delay $delay, rclone $ct/$to] $*"; }
secs() { awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $1}"; }
asleep() { echo "$delay" >/run/mf681-sleepy/delay; touch /run/mf681-sleepy/sleep; sleep 0.5; }
timed() { local t0; t0=$(date +%s.%N); local out; out=$(P timeout 120 bash -c "$1" 2>&1); local rc=$?; say "$2 rc=$rc $(secs "$t0")s ${out:0:120}"; }
mkdir -p /run/mf681-sleepy
# 1. KIO's own workers (the launcher's first connection goes through them): Samba's open share, nothing asked
asleep; timed "kioclient ls smb://sleepy/public" "KIO smb listing"
# 2. rclone's mount at the launcher's options: the mount, its first listing, and a read after the NAS fell asleep again
mp=/home/person/sleepy-rclone; P mkdir -p $mp
asleep
pw=$(rclone obscure - </secrets/smb)
t0=$(date +%s.%N)
runuser -u person -- env HOME=/home/person PW="$pw" MP=$mp CT=$ct TO=$to sh -c \
	'printf "[network]\ntype = smb\nhost = sleepy\nuser = person\npass = %s\n" "$PW" | exec env -u PW rclone mount network:docs "$MP" --config /dev/stdin --vfs-cache-mode writes --cache-dir /home/person/.cache/kio-mount-folder/sleepy --contimeout "$CT" --timeout "$TO" --low-level-retries 2 -v --log-file /tmp/sleepy-rclone.log' &
unset pw
for _ in $(seq 1 600); do grep -q " $mp " /proc/self/mountinfo && break; sleep 0.1; done
say "rclone mount in the table after $(secs "$t0")s"
timed "ls $mp" "rclone first listing (asleep at the mount)"
asleep; timed "cat $mp/readme.txt" "rclone read after the NAS fell asleep again"
asleep; timed "ls $mp/Projects/2026" "rclone listing after the NAS fell asleep again"
asleep; timed "echo x > $mp/sleepy-write.txt && sleep 8 && test -s /srv/samba/docs/sleepy-write.txt" "rclone save, then on the server 8 s later"
grep -c ERROR /tmp/sleepy-rclone.log | sed "s/^/$(now) [delay $delay] rclone ERROR lines (each would be an outage notification): /"
kill -TERM "$(pgrep -u person -n -x rclone)"; sleep 2; rm -f /srv/samba/docs/sleepy-write.txt
# 3. the kernel's routes through the helper, with its fixed options
for k in nfs cifs; do
	t=/home/person/Network/sleepy-$k; runuser -u person -- mkdir -p "$t"
	src=$([ $k = nfs ] && echo sleepy:/srv/nfs/shared || echo //sleepy/docs)
	asleep; t0=$(date +%s.%N)
	err=$(printf 'person\n\n%s\n' "$(head -n1 /secrets/smb)" | env -i PKEXEC_UID=1000 "$H" mount $k "$src" "$t" 2>&1); rc=$?
	say "kernel $k mount rc=$rc $(secs "$t0")s $err"
	[ $rc -eq 0 ] || continue
	asleep; timed "cat $t/readme.txt" "kernel $k read after the NAS fell asleep again"
	asleep; timed "ls $t/Projects" "kernel $k listing after the NAS fell asleep again"
	env -i PKEXEC_UID=1000 "$H" unmount "$t"; say "kernel $k unmount rc=$?"
done
journalctl -u srv-sleepy -o cat --no-pager | grep -cE "waking" | sed "s/^/wake-ups in this run and before: /"
