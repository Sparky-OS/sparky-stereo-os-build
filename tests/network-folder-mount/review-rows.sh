#!/bin/bash
# Row 681: the reviewer's rows, from a stopped state. Starts the guest (the kept disk and secrets), logs the person in
# at SDDM as a person types, installs the staged kio-extras, and runs: the administrator helper's rows (green and red),
# the record that cannot be written, the target swapped for a link between the check and the move, and one kind row per
# route that needs no typed password (Samba's open share by rclone; SFTP through the person's agent, with the server's
# key written to known_hosts as accepting it in Dolphin does). Writes OUT/results.tsv (row, expected, result, verdict)
# and the guest's raw output beside it; stops the guest at the end.
#   review-rows.sh
# Environment:
#   DOCKER_HOST   the socket (the reviewer's ordinary one, or the lane's)
#   PREFIX        the container name prefix (default mf681-)
#   OUT           the result folder (made if missing)
#   SCRATCH       the kept guest folder with guest/ and secrets/ (default /var/lib/sparky-lanes/mount-this-folder-681)
#   STAGE         the folder with the staged debs (default SCRATCH/stage/kio-extras_26.08.3-1+stereo3d5+lc1)
#   IMAGE         the QEMU image (default mf681-tools:forky)
set -euo pipefail
: "${DOCKER_HOST:?the socket}" "${OUT:?the result folder}"
K=$(cd "$(dirname "$0")" && pwd)
export SCRATCH=${SCRATCH:-/var/lib/sparky-lanes/mount-this-folder-681}
export STAGE=${STAGE:-$SCRATCH/stage/kio-extras_26.08.3-1+stereo3d5+lc1}
export PREFIX=${PREFIX:-mf681-} IMAGE=${IMAGE:-mf681-tools:forky}
mkdir -p "$OUT"
export RUN=$OUT/run IDS=$OUT/container-ids
Q="python3 -I $K/qmp.py $RUN/q/qmp.sock"
g() { "$K/gcmd.sh" "$@"; }
tsv=$OUT/results.tsv
printf 'row\texpected\tresult\tverdict\n' >"$tsv"
row() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$([ "$2" = "$3" ] && echo PASS || echo FAIL)" >>"$tsv"; }
echo "$(date -u +%FT%TZ) start"
"$K/guest-run.sh" stop >/dev/null
"$K/guest-run.sh" start
for _ in $(seq 1 180); do grep -q 'MF681 srv-sleepy' "$RUN/q/console.log" 2>/dev/null && break; sleep 1; done
for _ in $(seq 1 60); do g greeter 10 <<<'loginctl list-sessions --no-legend | grep -c greeter' | grep -q '^1$' && break; sleep 2; done
sleep 3
$Q typefile "$SCRATCH/secrets/person"; $Q keys ret
for _ in $(seq 1 60); do g desktop 10 <<<'. /kit/guest/lib.sh; P qdbus6 org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && echo up' | grep -q '^up$' && break; sleep 2; done
$Q shot /q/desktop.png
g install 120 <<'CMD' | tee "$OUT/install.txt"
dpkg -i /stage/kio-extras_*_amd64.deb /stage/kio-extras-data_*_all.deb 2>&1 | grep -E '^(Setting up|dpkg: error)'
dpkg-query -W -f='${Package} ${Version}\n' kio-extras kio-extras-data rclone
pkaction --action-id org.sparkylinux.sparkystereo.mountfolder.admin --verbose | grep -E 'implicit|exec.path'
CMD
grep -q 'kio-extras 4:26.08.3-1+stereo3d' "$OUT/install.txt" && row install "the staged kio-extras installed" "the staged kio-extras installed" || row install "the staged kio-extras installed" "not installed"
H=/usr/lib/x86_64-linux-gnu/libexec/kio-mount-folder-admin
g admin 400 <<'CMD' >"$OUT/admin-rows.txt"
bash /kit/guest/admin-rows.sh
CMD
while read -r name want got; do row "helper: $name" "rc $want" "rc $got"; done < <(awk '$2=="want" && $4=="got" {print $1, $3, $5}' "$OUT/admin-rows.txt")
printf 'H=%q\n' "$H" | cat - <(cat <<'CMD'
bash /kit/guest/record-row.sh final "$H"
CMD
) | g record 120 >"$OUT/record-row.txt"
rc=$(sed -n 's/.*\[final\] mount rc=\([0-9]*\).*/\1/p' "$OUT/record-row.txt")
row "record cannot be written: the helper's answer" "rc 22" "rc ${rc:-none}"
left=$(sed -n 's/.*\[final\] at the target afterwards: \(.*\)$/\1/p' "$OUT/record-row.txt")
row "record cannot be written: mounted afterwards" "nothing" "${left:-nothing}"
printf 'H=%q\n' "$H" | cat - <(cat <<'CMD'
bash /kit/guest/race-row.sh "$H"
CMD
) | g race 180 >"$OUT/race-row.txt"
row "race: the swap happened at move_mount" "yes" "$(grep -q 'SWAPPED-AT-move_mount' "$OUT/race-row.txt" && echo yes || echo no)"
row "race: the checked folder holds the mount" "nfs4" "$(sed -n 's/^the checked folder.*: \([a-z0-9]*\) .*/\1/p' "$OUT/race-row.txt")"
row "race: nothing mounted at the link or its destination" "none" "$(grep -q 'mounted there:  (none expected)' "$OUT/race-row.txt" && echo none || echo something)"
row "race: unmount through the link refused" "rc 11" "rc $(sed -n 's/^unmount through the link: rc=\([0-9]*\).*/\1/p' "$OUT/race-row.txt")"
row "race: unmount of the checked folder" "rc 0" "rc $(sed -n 's/^unmount of the checked folder: rc=\([0-9]*\).*/\1/p' "$OUT/race-row.txt")"
g kinds 300 <<'CMD' >"$OUT/kind-rows.txt"
. /kit/guest/lib.sh
P sh -c 'ssh-keyscan -t ed25519 fileserver 2>/dev/null >> /home/person/.ssh/known_hosts'
bash /kit/guest/kind-row.sh public smb://fileserver/public /home/person/Network/public /srv/samba/public
bash /kit/guest/kind-row.sh sftp sftp://fileserver/srv/samba/docs /home/person/Network/sftp /srv/samba/docs
CMD
# Samba's open share is read only for a guest: it mounts and lists, and a save there is refused by the server and said
row "kind public (Samba, rclone, as guest): mounted" "start rc=0" "$(grep -o "\[public\] start rc=[0-9]*" "$OUT/kind-rows.txt" | sed 's/.*\] //')"
row "kind public: lists the share" "welcome.txt" "$(sed -n 's/.*\[public\] list: \([^ ]*\) .*/\1/p' "$OUT/kind-rows.txt")"
row "kind public: unmounted" "still mounted: 0" "$(grep -o "\[public\] unmount rc=0 .*still mounted: [0-9]*" "$OUT/kind-rows.txt" | grep -o 'still mounted: [0-9]*')"
row "kind sftp (rclone, the agent's key): mounted" "start rc=0" "$(grep -o "\[sftp\] start rc=[0-9]*" "$OUT/kind-rows.txt" | sed 's/.*\] //')"
row "kind sftp: the write reached the server" "written-by-sftp" "$(sed -n 's/.*\[sftp\] on the server: \(.*\)$/\1/p' "$OUT/kind-rows.txt")"
row "kind sftp: unmounted" "still mounted: 0" "$(grep -o "\[sftp\] unmount rc=0 .*still mounted: [0-9]*" "$OUT/kind-rows.txt" | grep -o 'still mounted: [0-9]*')"
$Q shot /q/end.png
cp "$RUN/q/desktop.png" "$RUN/q/end.png" "$OUT/" 2>/dev/null || true
"$K/guest-run.sh" stop
echo "$(date -u +%FT%TZ) end"
column -t -s "$(printf '\t')" "$tsv"
echo "verdicts: $(grep -c 'PASS$' "$tsv") PASS, $(grep -c 'FAIL$' "$tsv") FAIL"
