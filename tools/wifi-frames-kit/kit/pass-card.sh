#!/bin/bash
# pass-card.sh --guest DIR [--pci ADDR] [--driver NAME] [--iface IF] [--results DIR] [--phase-minutes M] [--mem MB]
# Hands the Wi-Fi card to a KVM guest without a restart, so the card can run under another kernel (Debian's own):
#   the connection on IF is taken down (recorded), the card's driver lets go of it, vfio-pci takes it, and QEMU boots
#   DIR/{vmlinuz,initrd.gz,root.ext4} (snapshot: the image is never written) with the card passed, the kit shared
#   read only, the results folder and the card folder writable. The card folder ($KIT_STATE_DIR/card, a memory file
#   system) carries the guest's markers and its throwaway access point secrets for card-peer.sh; nothing else.
#   Defaults: --pci 0000:06:00.0 --driver mt7921e --iface wlp6s0 --phase-minutes 10 --mem 2048.
# Undo: return-card.sh (or restore-all.sh). QEMU is $QEMU (default qemu-system-x86_64); the guest proof sets a stand-in.
set -euo pipefail
. "$(dirname -- "$0")/lib.sh"
kit_gate pass-card.sh
kit_need_root pass-card.sh
pci=0000:06:00.0 drv=mt7921e iface=wlp6s0 guest="" results="" pmin=10 mem=2048
qemu=${QEMU:-qemu-system-x86_64}
while [ $# -gt 0 ]; do
	case $1 in
	--guest) guest=$2; shift 2 ;;
	--pci) pci=$2; shift 2 ;;
	--driver) drv=$2; shift 2 ;;
	--iface) iface=$2; shift 2 ;;
	--results) results=$2; shift 2 ;;
	--phase-minutes) pmin=$2; shift 2 ;;
	--mem) mem=$2; shift 2 ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$guest" ] || die "--guest DIR is needed"
[ -n "$results" ] || results=$PWD/card-run-$(date +%Y%m%d-%H%M%S)
state=$KIT_STATE_DIR/card.state
cardd=$KIT_STATE_DIR/card
[ ! -e "$state" ] || die "the card is already passed ($state): run return-card.sh first"
dev=/sys/bus/pci/devices/$pci
[ -e "$dev" ] || die "no PCI device $pci"
cur=$(basename -- "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null || true)
[ "$cur" = "$drv" ] || die "$pci is driven by '${cur:-nothing}', not $drv: nothing changed"
[ -e "$dev/iommu_group" ] || die "$pci has no IOMMU group (the IOMMU is off): nothing changed"
grp=$(basename -- "$(readlink -f "$dev/iommu_group")")
others=$(ls "$dev/iommu_group/devices" | grep -vx -- "$pci" || true)
[ -z "$others" ] || die "IOMMU group $grp also holds $(echo "$others" | tr '\n' ' '): not passing"
for f in vmlinuz initrd.gz root.ext4; do [ -f "$guest/$f" ] || die "no $guest/$f"; done
command -v "$qemu" >/dev/null || die "no $qemu"
[ -e /dev/kvm ] || die "no /dev/kvm"
case $pmin in *[!0-9]* | "") die "--phase-minutes wants a number" ;; esac

before=$(nm_active_uuid "$iface")
if [ -z "$before" ] && nm_connected "$iface"; then die "$iface is connected but its connection could not be named: nothing changed"; fi
kit_state_init
mkdir -p -m 0700 "$cardd"
rm -f -- "$cardd"/*
mkdir -p "$results"
printf 'pci\t%s\ndriver\t%s\niface\t%s\nbefore\t%s\ngroup\t%s\nresults\t%s\n' "$pci" "$drv" "$iface" "$before" "$grp" "$results" >"$state"
kit_journal "do card $pci"
say "card $pci ($drv, $iface, IOMMU group $grp alone): handing it to the guest in $guest"

back_out() { # anything failed before QEMU runs: give the card back at once
	say "putting the card back"
	bash "$KIT_DIR/return-card.sh" || true
	exit 1
}
if [ -n "$before" ]; then
	nmcli connection down uuid "$before" >/dev/null 2>&1 || true
	say "the connection on $iface taken down (recorded; not brought back afterwards: the Wi-Fi baseline is disconnected)"
fi
modprobe vfio-pci || { say "modprobe vfio-pci failed"; back_out; }
echo "$pci" >"$dev/driver/unbind" || { say "the unbind failed"; back_out; }
echo vfio-pci >"$dev/driver_override"
echo "$pci" >/sys/bus/pci/drivers_probe 2>/dev/null || true
now=$(basename -- "$(readlink -f "$dev/driver" 2>/dev/null)" 2>/dev/null || true)
[ "$now" = vfio-pci ] || { say "vfio-pci did not take $pci (driver now '${now:-none}')"; back_out; }
[ -e "/dev/vfio/$grp" ] || { say "no /dev/vfio/$grp"; back_out; }
say "$pci is on vfio-pci; starting the guest (console in $results/console.log)"

"$qemu" -enable-kvm -cpu host -machine q35 -m "$mem" -smp 2 -display none -no-reboot -nic none \
	-kernel "$guest/vmlinuz" -initrd "$guest/initrd.gz" \
	-append "console=ttyS0 root=/dev/vda rw panic=-1 mt1019.scenario=card mt1019.phase_minutes=$pmin" \
	-drive "file=$guest/root.ext4,if=virtio,format=raw,snapshot=on" \
	-virtfs "local,path=$KIT_DIR,mount_tag=kit,security_model=none,readonly=on" \
	-virtfs "local,path=$results,mount_tag=results,security_model=none" \
	-virtfs "local,path=$cardd,mount_tag=card,security_model=none" \
	-device "vfio-pci,host=$pci" \
	-serial "file:$results/console.log" -monitor "unix:$KIT_STATE_DIR/qemu.mon,server,nowait" \
	-daemonize -pidfile "$KIT_STATE_DIR/qemu.pid" || { say "QEMU did not start"; back_out; }
say "guest running (pid $(cat "$KIT_STATE_DIR/qemu.pid" 2>/dev/null)); markers and secrets for card-peer.sh in $cardd"
say "when it is finished: return-card.sh (the guest's own last line in console.log is 'PROOF card PASS|FAIL')"
