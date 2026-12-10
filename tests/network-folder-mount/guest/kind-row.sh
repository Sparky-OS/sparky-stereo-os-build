#!/bin/bash
# Row 681, in the guest as root: one kind of network folder through the action's own route, without the dialog's clicks:
# the entry the dialog writes (kio-mountfolderrc), the unit it starts, then what a person does with the folder.
#   kind-row.sh LABEL URL MOUNT_POINT SERVER_FOLDER [ROUTE [keep]]   (ROUTE rclone, the default, or admin)
# Prints: the time from start to mounted, the unit's status text, a listing, a read, a write and where it landed on the
# server, and the time Unmount (the unit's stop) takes.
set -u
. /kit/guest/lib.sh
label=${1:?label}; url=${2:?url}; mp=${3:?mount point}; srvdir=${4:?server folder}; route=${5:-rclone}
unit=kio-mount-folder$([ "$route" = admin ] && echo -admin)@$(systemd-escape --path "$mp").service
say() { echo "$(now) [$label] $*"; }
secs() { awk "BEGIN{printf \"%.1f\", $(date +%s.%N) - $1}"; }
P kwriteconfig6 --file kio-mountfolderrc --group "$mp" --key Url "$url"
P kwriteconfig6 --file kio-mountfolderrc --group "$mp" --key AtLogin false
P kwriteconfig6 --file kio-mountfolderrc --group "$mp" --key Route "$route"
t0=$(date +%s.%N)
timeout 300 systemctl --user -M person@ start "$unit"; rc=$?
say "start rc=$rc after $(secs "$t0")s; type $(awk -v m="$mp" '$5==m{for(i=6;i<=NF;i++) if($i=="-"){print $(i+1); break}}' /proc/self/mountinfo)"
say "status: $(systemctl --user -M person@ show -P StatusText "$unit")"
[ $rc -eq 0 ] || { journalctl --user -M person@ -u "$unit" --no-pager -o cat | tail -5; exit 1; }
t0=$(date +%s.%N); say "list: $(P timeout 60 ls "$mp" | tr '\n' ' ') ($(secs "$t0")s)"
t0=$(date +%s.%N); say "read: $(P timeout 60 cat "$mp/readme.txt") ($(secs "$t0")s)"
t0=$(date +%s.%N); P timeout 60 sh -c "echo written-by-$label > '$mp/row-$label.txt'"; say "write rc=$? ($(secs "$t0")s)"
sleep 8
say "on the server: $(cat "$srvdir/row-$label.txt" 2>&1)"
# Places is read on a capture (the guest has no solid-hardware6); KEEP leaves the folder mounted for an away row
[ "${6:-}" = keep ] && { say "kept mounted"; exit 0; }
t0=$(date +%s.%N)
timeout 120 systemctl --user -M person@ stop "$unit"
say "unmount rc=$? after $(secs "$t0")s; still mounted: $(awk -v m="$mp" '$5==m' /proc/self/mountinfo | wc -l)"
rm -f "$srvdir/row-$label.txt"
P kwriteconfig6 --file kio-mountfolderrc --group "$mp" --key Url --delete
