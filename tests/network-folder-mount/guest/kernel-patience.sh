#!/bin/bash
# Row 681, in the guest as root: candidate options of the kernel routes against the sleeping NAS (DELAY s to wake) and
# against a server that is away (packets dropped): the mount, a read after the NAS fell asleep again, a read while away.
#   kernel-patience.sh DELAY KIND OPTIONS...   (KIND nfs or cifs; each OPTIONS is one candidate, tried in turn)
set -u
. /kit/guest/lib.sh
delay=${1:?delay}; kind=${2:?kind}; shift 2
secs() { awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $1}"; }
asleep() { echo "$delay" >/run/mf681-sleepy/delay; touch /run/mf681-sleepy/sleep; sleep 0.5; }
t=/run/mf681-kp; mkdir -p $t
for o in "$@"; do
	[ $kind = nfs ] && { src=sleepy:/srv/nfs/shared; opts="soft,$o,nosuid,nodev"; } || { src=//sleepy/docs; opts="soft,$o,nosuid,nodev,uid=1000,gid=1000"; }
	asleep; t0=$(date +%s.%N)
	if [ $kind = nfs ]; then out=$(mount.nfs $src $t -o "$opts" 2>&1); else out=$(PASSWD_FD=3 USER=person mount.cifs $src $t -o "$opts" 2>&1 3</secrets/smb); fi
	rc=$?; echo "$(now) $kind $o: mount rc=$rc $(secs "$t0")s ${out:0:80}"
	[ $rc -eq 0 ] || continue
	asleep; t0=$(date +%s.%N); out=$(timeout 200 cat $t/readme.txt 2>&1); rc=$?; echo "$(now) $kind $o: read after asleep rc=$rc $(secs "$t0")s ${out:0:40}"
	ip netns exec srv nft add table inet mf681away && ip netns exec srv nft add chain inet mf681away incoming '{ type filter hook input priority 0; policy drop; }'
	for f in Projects/eight-mebibytes.bin readme.txt; do
		t0=$(date +%s.%N); out=$(timeout 200 dd if=$t/$f of=/dev/null bs=64k count=1 skip=$((RANDOM % 100)) 2>&1); rc=$?; echo "$(now) $kind $o: read while away rc=$rc $(secs "$t0")s ${out:0:60}" | tr '\n' ' '; echo
		t0=$(date +%s.%N); out=$(timeout 200 ls $t/Projects/2026 2>&1); rc=$?; echo "$(now) $kind $o: listing while away rc=$rc $(secs "$t0")s ${out:0:60}"
	done
	ip netns exec srv nft delete table inet mf681away
	sleep 5; t0=$(date +%s.%N); umount $t; echo "$(now) $kind $o: unmount rc=$? $(secs "$t0")s"
done
