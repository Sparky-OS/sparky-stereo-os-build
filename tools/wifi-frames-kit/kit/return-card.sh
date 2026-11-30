#!/bin/bash
# return-card.sh: undo pass-card.sh. Stops the guest (a power-down asked on QEMU's monitor, then a kill after 90 s),
# lets vfio-pci go of the card, gives it back to its driver, waits for the interface, and leaves it disconnected (the
# Wi-Fi baseline since 2026-11-30: no connection is brought back); originally it brought the recorded connection
# back (three tries, then NetworkManager's own choice) and says plainly whether each step worked. Exit 1 if not.
set -euo pipefail
. "$(dirname -- "$0")/lib.sh"
kit_gate return-card.sh
kit_need_root return-card.sh
state=$KIT_STATE_DIR/card.state
[ -e "$state" ] || { say "no card is passed (no $state): nothing to return"; exit 0; }
get() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$state"; }
pci=$(get pci); drv=$(get driver); iface=$(get iface); before=$(get before)
dev=/sys/bus/pci/devices/$pci
fail=0

pidf=$KIT_STATE_DIR/qemu.pid
if [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; then
	pid=$(cat "$pidf")
	python3 -I -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.sendall(b"system_powerdown\n")' \
		"$KIT_STATE_DIR/qemu.mon" 2>/dev/null || true
	for _ in $(seq 1 90); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
	if kill -0 "$pid" 2>/dev/null; then
		say "the guest did not power down within 90 s: stopping QEMU"
		kill -TERM "$pid" 2>/dev/null || true
		for _ in $(seq 1 10); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
		kill -KILL "$pid" 2>/dev/null || true
	fi
	say "guest stopped"
fi
rm -f -- "$pidf" "$KIT_STATE_DIR/qemu.mon"

cur=$(basename -- "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null || true)
[ "$cur" != vfio-pci ] || echo "$pci" >/sys/bus/pci/drivers/vfio-pci/unbind || { say "vfio-pci did not let go of $pci"; fail=1; }
printf '\n' >"$dev/driver_override"
cur=$(basename -- "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null || true)
if [ "$cur" != "$drv" ]; then
	modprobe "$drv" 2>/dev/null || true
	echo "$pci" >/sys/bus/pci/drivers_probe 2>/dev/null || true
fi
for _ in $(seq 1 60); do
	cur=$(basename -- "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null || true)
	[ "$cur" = "$drv" ] && [ -e "/sys/class/net/$iface" ] && break
	sleep 1
done
if [ "$cur" = "$drv" ] && [ -e "/sys/class/net/$iface" ]; then
	say "$pci is on $drv again, $iface is back"
else
	say "NOT RESTORED: $pci is driven by '${cur:-nothing}' and $iface is $( [ -e "/sys/class/net/$iface" ] && echo present || echo missing); a driver reload (modprobe -r $drv; modprobe $drv) or a restart gives it back"
	fail=1
fi
if [ "$fail" = 0 ]; then
	nmcli device set "$iface" managed yes >/dev/null 2>&1 || true
	say "$(nm_leave_disconnected "$iface" "$before")"
fi
rm -rf -- "${KIT_STATE_DIR:?}/card"
rm -f -- "$state"
kit_journal "undo card $pci"
[ "$fail" = 0 ] && say "card returned" || { say "FAILED: some steps of the return did not work; see the lines above"; exit 1; }
