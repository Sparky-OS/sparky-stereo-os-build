#!/bin/bash
# Row 681, from the host: a real second login in the guest. The person's session is ended, SDDM's greeter comes back,
# the password is typed as a person types it, and guest/login-watch.sh records when the session started, when the
# desktop was usable and what each "Mount again at login" unit did; captures at 10, 30, 60 and 120 s after Enter.
#   login-row.sh LABEL SECONDS EVIDENCE_DIR
set -euo pipefail
K=$(cd "$(dirname "$0")" && pwd)
L=${1:?label}; T=${2:?seconds}; EV=${3:?evidence}
: "${SCRATCH:?}"
Q="python3 -I $K/qmp.py $SCRATCH/q/qmp.sock"
mkdir -p "$EV/login-$L"
# the guest's part is fixed text; only the label and the seconds are put in, as quoted words
{
	printf 'L=%q T=%q\n' "$L" "$T"
	cat <<'CMD'
. /kit/guest/lib.sh
# a person's logout, through Plasma's own (ending the session from outside made SDDM's helper crash and no greeter came)
s=$(loginctl list-sessions --no-legend | awk '$3=="person" && $4=="seat0"{print $1}' | head -n1)
[ -n "$s" ] && P qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout
for _ in $(seq 1 120); do loginctl list-sessions --no-legend | awk '$3=="person" && $4=="seat0"' | grep -q . || break; sleep 0.5; done
for _ in $(seq 1 60); do loginctl list-sessions --no-legend | grep -q greeter && break; sleep 0.5; done
setsid nohup bash /kit/guest/login-watch.sh "$L" "$T" >/dev/null 2>&1 &
CMD
} | "$K/gcmd.sh" "login-$L-start" 30 >/dev/null
sleep 8
$Q shot "/q/login-$L-greeter.png"
$Q typefile "$SCRATCH/secrets/person"
$Q keys ret
start=$(date +%s)
for at in 10 30 60 120; do
	[ "$at" -le "$T" ] || break
	while [ $(( $(date +%s) - start )) -lt "$at" ]; do sleep 1; done
	$Q shot "/q/login-$L-${at}s.png"
done
while [ $(( $(date +%s) - start )) -lt $(( T + 8 )) ]; do sleep 2; done
printf 'cat /tmp/login-%q.txt\n' "$L" | "$K/gcmd.sh" "login-$L-result" 30 | tee "$EV/login-$L/watch.txt"
cp "$SCRATCH/q/login-$L-"*.png "$EV/login-$L/"
