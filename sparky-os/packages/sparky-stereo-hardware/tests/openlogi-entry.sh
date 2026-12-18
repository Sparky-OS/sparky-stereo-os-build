#!/bin/bash
# Created by Claude Sonnet 5.5 for Daniel Ramos (Capitain Jack), 2026/12/18
# Copyright 2026 under the GNU GPL3 License
# Row 793: Hardware Setup installs OpenLogi through the app center's own entry for a Logitech device.
# Run as root in a disposable container that has sparky-stereo-hardware and sparky-aptus-stereo-appcenter installed, the journal and
# udevd started (the problems service and the maker's postinst need them), and, for the rows that download, the maker's release
# addresses reachable. The device is a fixture (a USB line of lsusb), never a real one. One argument, the row:
#   installed        a Logitech receiver, no OpenLogi: the plan has "entry openlogi", the run installs it and reads it back
#   nonet            the same with no network: named as failed, kept with its Repair, planned again by the next run
#   nonet-again      the next run, with the network back (started from the state nonet left): installs, and the problems are cleared
#   solaar           a Solaar the person installed: nothing installed, the one sentence said, the offer kept
#   present          OpenLogi already installed: nothing planned
#   none             no Logitech device: nothing planned
#   metered-held     a metered connection, nobody started it from the menu: nothing downloaded, a problem kept with its Repair
#   metered-menu     a metered connection, started from the menu (the person saw the plan): goes on
#   metered-repair   the Repair of the held problem (--metered-ok): installs
set -uo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
row=${1:?row}
work=$(mktemp -d /var/tmp/openlogi-entry.XXXXXX)
trap 'rm -rf "$work"' EXIT
fixture() {
	local name=$1 dir=$work/$1
	mkdir -p "$dir"
	for file in lspci cpuinfo firmware-packages input-properties hid-uevents nvidia-detect usb-video; do : >"$dir/$file"; done
	printf '0\n' >"$dir/laptop"; printf 'amd64\n' >"$dir/architecture"; printf 'no\n' >"$dir/openlogi-present"; printf 'no\n' >"$dir/solaar-present"
	printf 'Bus 001 Device 002: ID 8087:0024 Intel Corp. Hub\n' >"$dir/lsusb"
	echo "$dir"
}
logitech() { printf 'Bus 001 Device 002: ID 046d:c52b Logitech, Inc. Unifying Receiver\n' >"$1/lsusb"; }
installed() { [[ $(dpkg-query -W -f '${db:Status-Status}' openlogi 2>/dev/null) == installed ]]; }
status=0
check() { if "$@"; then echo "PASS: $*"; else echo "FAIL: $*"; status=1; fi; }
reject() { if "$@"; then echo "FAIL: unexpectedly true: $*"; status=1; else echo "PASS: not: $*"; fi; }
setup() { mkdir -p "$work/bin"; printf '#!/bin/sh\nexit 0\n' >"$work/bin/sensors-detect"; chmod +x "$work/bin/sensors-detect"; export PATH="$work/bin:$PATH"; }
setup
hw() { sparky-stereo-hardware "$@" >"$work/run.log" 2>&1; local code=$?; cat "$work/run.log"; echo "hardware exit status: $code"; return $code; }
problem_kept() { sparky-stereo-problems list 2>&1 | grep -q 'sparky-stereo-hardware.*plan-openlogi'; }
case $row in
installed)
	fx=$(fixture f); logitech "$fx"
	check bash -c "sparky-stereo-hardware --dry-run --fixture $fx 2>&1 | grep -Fq $'entry\topenlogi\t046d:c52b'"
	reject installed
	hw --auto --fixture "$fx" || true
	check installed
	check test -x /usr/bin/openlogi-desktop
	check grep -Fq 'openlogi installed through its app center entry and read back' "$work/run.log"
	reject problem_kept ;;
nonet)
	fx=$(fixture f); logitech "$fx"
	reject installed
	hw --auto --fixture "$fx" && status=1
	reject installed
	check problem_kept
	check bash -c "sparky-stereo-problems list 2>&1 | grep -Fq 'Repair: sparky-stereo-hardware --auto'"
	check grep -Eq 'ERROR openlogi could not be installed through its app center entry. Its message: OpenLogi: github.com could not be reached' "$work/run.log"
	# the next run plans it again
	check bash -c "sparky-stereo-hardware --dry-run --fixture $fx 2>&1 | grep -Fq $'entry\topenlogi\t046d:c52b'" ;;
nonet-again)
	fx=$(fixture f); logitech "$fx"
	check problem_kept
	reject installed
	hw --auto --fixture "$fx" || true
	check installed
	reject problem_kept
	reject bash -c "sparky-stereo-problems list 2>&1 | grep -q openlogi" ;;
solaar)
	fx=$(fixture f); logitech "$fx"; printf 'yes\n' >"$fx/solaar-present"
	hw --auto --fixture "$fx" || true
	reject installed
	check grep -Fq $'offer\topenlogi\t046d:c52b' "$work/run.log"
	reject grep -Fq $'entry\topenlogi' "$work/run.log"
	check grep -Fq 'NOTE Logitech hardware found. A Solaar you installed yourself stays as it is, so OpenLogi is not installed beside it.' "$work/run.log" ;;
present)
	fx=$(fixture f); logitech "$fx"; printf 'yes\n' >"$fx/openlogi-present"
	hw --auto --fixture "$fx" || true
	reject grep -Fq openlogi "$work/run.log" ;;
none)
	fx=$(fixture f)
	hw --auto --fixture "$fx" || true
	reject grep -Fq openlogi "$work/run.log"
	reject installed ;;
metered-held|metered-menu|metered-repair)
	fx=$(fixture f); logitech "$fx"; printf 'yes\n' >"$fx/metered"
	case $row in
		metered-held) hw --auto --fixture "$fx" && status=1
			reject installed
			check problem_kept
			check grep -Fq 'ERROR OpenLogi, the program for your Logitech devices, is not downloaded by itself on a metered connection' "$work/run.log"
			check bash -c "sparky-stereo-problems list 2>&1 | grep -Fq 'Repair: sparky-stereo-hardware --auto --metered-ok'" ;;
		metered-menu) SPARKY_STEREO_HARDWARE_GUI=1 hw --auto --fixture "$fx" || true
			check installed ;;
		metered-repair) hw --auto --metered-ok --fixture "$fx" || true
			check installed ;;
	esac ;;
*) echo "unknown row $row" >&2; exit 2 ;;
esac
echo "row $row: $([[ $status == 0 ]] && echo PASS || echo FAIL)"
exit $status
