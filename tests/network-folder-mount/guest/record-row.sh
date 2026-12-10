#!/bin/bash
# Row 681, in the guest as root: the helper's record cannot be written (its folder a 4 KiB tmpfs already full, so the
# record's file is made and its one line cannot be written). The helper must not report success with a mount it can
# never unmount: it undoes the mount and says so with its own code (22).
#   record-row.sh LABEL HELPER       (HELPER: the helper binary under test)
set -u
label=${1:?label}; H=${2:?helper}
N=/home/person/Network; t=$N/record-$label; R=/run/kio-mount-folder
runuser -u person -- mkdir -p "$t"
mkdir -p "$R"
mount -t tmpfs -o size=4k,mode=700 mf681-full "$R" && dd if=/dev/zero of="$R/filler" bs=4096 count=1 status=none 2>/dev/null
echo "[$label] the records' folder: $(df -B1 --output=avail "$R" | tail -1 | tr -d ' ') bytes free"
err=$(env -i PKEXEC_UID=1000 "$H" mount nfs fileserver:/srv/nfs/shared "$t" 2>&1); rc=$?
echo "[$label] mount rc=$rc ${err##*: }"
echo "[$label] at the target afterwards: $(awk -v m="$t" '$5==m{for(i=6;i<=NF;i++) if($i=="-"){print $(i+1), $(i+2); break}}' /proc/self/mountinfo)"
echo "[$label] records: $(ls "$R" | grep -v -e filler -e stage | tr '\n' ' ')(sizes: $(for f in "$R"/[0-9]*; do [ -e "$f" ] && stat -c %s "$f"; done | tr '\n' ' '))"
if awk -v m="$t" '$5==m' /proc/self/mountinfo | grep -q .; then
	err=$(env -i PKEXEC_UID=1000 "$H" unmount "$t" 2>&1); echo "[$label] the helper's own unmount: rc=$? ${err##*: }"
	awk -v m="$t" '$5==m' /proc/self/mountinfo | grep -q . && umount -l "$t" && echo "[$label] left mounted, removed by root"
fi
umount "$R"; rmdir "$t"
