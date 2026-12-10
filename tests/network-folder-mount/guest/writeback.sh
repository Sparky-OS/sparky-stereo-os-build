#!/bin/bash
# Row 681, in the guest as root: what rclone does with a file saved while the server is away, in the launcher's mode
# (the options are read from the work build's kio-mount-folder: same cache mode, cache folder rule and timeouts).
# usage: writeback.sh LABEL unmount-first|return-first
# Prints each step with its UTC time, the result each program got, the files rclone marks as waiting, and what reached
# the server. The Samba password reaches rclone only in its environment, obscured, never printed.
set -u
. /kit/guest/lib.sh
label=${1:?label}; mode=${2:?unmount-first or return-first}
mp=/home/person/wb-$label; cache=/home/person/.cache/kio-mount-folder/wb-$label; log=/tmp/wb-$label.rclone.log
srv=/srv/samba/docs
say() { echo "$(now) $*"; }
drop() { ip netns exec srv nft add table inet mf681away && ip netns exec srv nft add chain inet mf681away incoming '{ type filter hook input priority 0; policy drop; }'; }
restore() { ip netns exec srv nft delete table inet mf681away; }
op() { # NAME COMMAND: run as the person, bounded at 120 s, print the result the program got and how long it took
	local name=$1; shift
	local t0; t0=$(date +%s.%N)
	local out; out=$(P timeout 120 bash -c "$*" 2>&1); local rc=$?
	say "op $name rc=$rc $(awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $t0}")s ${out:0:160}"
}
dirty() { python3 -I - "$cache" <<'PY'
import json, os, sys
n = []
for root, _, files in os.walk(os.path.join(sys.argv[1], "vfsMeta")):
    for f in files:
        try:
            d = json.load(open(os.path.join(root, f)))
        except Exception:
            continue
        if d.get("Dirty"):
            n.append(os.path.relpath(os.path.join(root, f), sys.argv[1]))
print(len(n), " ".join(sorted(n)))
PY
}
ismounted() { grep -q " $mp " /proc/self/mountinfo; }
start() {
	P mkdir -p "$mp"
	pw=$(rclone obscure - </secrets/smb)
	# the remote "network" from a configuration the person's own process writes into a pipe (rclone --config
	# /dev/stdin), as the launcher does: a remote from a configuration keeps its cache under its name; a remote built
	# from the environment or a connection string gets a hash of its options, which changes with every obscured password
	# (measured: the next mount did not find the waiting files)
	runuser -u person -- env HOME=/home/person PW="$pw" MP="$mp" CACHE="$cache" LOG="$log" sh -c \
		'printf "[network]\ntype = smb\nhost = fileserver\nuser = person\npass = %s\n" "$PW" | exec env -u PW rclone mount network:docs "$MP" \
		--config /dev/stdin --vfs-cache-mode writes --cache-dir "$CACHE" --contimeout 15s --timeout 40s --low-level-retries 2 -v --log-file "$LOG"' &
	local ru=$!
	unset pw
	for _ in $(seq 1 100); do ismounted && break; sleep 0.2; done
	rpid=$(pgrep -u person -n -x rclone)
	say "mounted: $(ismounted && echo yes || echo no), rclone $rpid"
}
stop() {
	local t0; t0=$(date +%s.%N)
	kill -TERM "$rpid"
	while kill -0 "$rpid" 2>/dev/null; do sleep 0.2; done
	say "rclone $rpid ended $(awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $t0}")s after TERM; still mounted: $(ismounted && echo yes || echo no)"
}
head -c 1048576 /dev/urandom >/tmp/wb-1m.bin; chmod 644 /tmp/wb-1m.bin
rm -f "$srv/wb-$label-"*
start
op list "ls $mp >/dev/null"
op read "cat $mp/readme.txt"
drop && say "server away (packets dropped)"
op overwrite-existing "echo changed-$label >> $mp/readme.txt"
op create-in-listed "echo new-$label > $mp/wb-$label-root.txt"
op create-in-unlisted "echo sub-$label > $mp/Projects/2026/wb-$label-sub.txt"
op copy-1MiB "cp /tmp/wb-1m.bin $mp/wb-$label-big.bin"
op save-as-editor "cp /tmp/wb-1m.bin $mp/.wb-$label-tmp && mv $mp/.wb-$label-tmp $mp/wb-$label-renamed.bin"
say "waiting files: $(dirty)"
sleep 60
say "after 60 s away: waiting files: $(dirty)"
grep -E 'ERROR|upload|retry|Failed' "$log" | tail -6 | cut -c1-200
if [ "$mode" = unmount-first ]; then
	stop
	say "after unmount: waiting files: $(dirty)"
	restore && say "server back"
	start
	sleep 30
	say "after the next mount: waiting files: $(dirty)"
else
	restore && say "server back"
	sleep 45
	say "after return: waiting files: $(dirty)"
	stop
fi
say "on the server: $(ls -l --time-style=+%T "$srv" | grep -c "wb-$label") of 4 new files; readme: $(grep -c "changed-$label" $srv/readme.txt); sub: $(ls $srv/Projects/2026 | grep -c "wb-$label")"
ls -l --time-style=+%T "$srv" "$srv/Projects/2026" | grep "wb-$label" | awk '{print $5, $6, $7}'
cmp -s /tmp/wb-1m.bin "$srv/wb-$label-big.bin" && say "big.bin arrived whole" || say "big.bin did not arrive whole"
say "waiting files at the end: $(dirty)"
ismounted && stop
grep -E 'vfs cache|upload|Copied|ERROR' "$log" | cut -c1-180 | tail -25
