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
#   metered-held-pt_BR   the same held problem on a computer whose language is pt_BR (/etc/default/locale): the kept problem, read in Portuguese, says it in Portuguese
#                    (the translation of 0.1.57, restored in 0.1.59, with the size sentence after it), not English
#   metered-menu     a metered connection, started from the menu (the person saw the plan): goes on
#   metered-repair   the Repair of the held problem (--metered-ok): installs
# Continuation 1 (the review of the first hand-back), rows that read the state as a computer does (a busctl in front of the real one,
# no fixture file "metered"):
#   busctl-yes       NetworkManager says metered (u 1): held, and the kept problem says what it would download (read from the maker)
#   busctl-no        not metered (u 2): installs, nothing said about it
#   busctl-unknown   NetworkManager does not answer: the app center's own sentence "Could not tell whether this connection is metered"
#                    is said in the log, and the run goes on and installs
#   busctl-nonet     metered and no network: held, and the problem says the size could not be read (run in a container with no network)
#   stale-button     a kept problem and OpenLogi installed from the app center's own button: the run clears it
#   stale-unplugged  a kept problem and no Logitech device any more: the run clears it
#   stale-solaar     a kept problem and a Solaar there (the plan only offers OpenLogi): the run clears it
#   no-app-center    Stereo APTus removed (Hardware Setup only recommends it): a problem is kept whose sentence says to install it
#   no-app-center-metered   the same on a metered connection, unattended: the kept problem says to install Stereo APTus, not that a size
#                    could not be read (the app center check comes before the held path)
#   window-fr, window-de, window-ja, window-es   the plan window's note in that language (LC_ALL is built as fr.UTF-8 and so on)
#   window-en, window-pt_BR, window-pt_PT   the plan window's note through the real actions/entry size, in the window's language
#                    (the computer's, /etc/default/locale: pt_PT has no file of the window's, so the whole window is English)
#   window-session   the system says English and the person's session says Portuguese: the note is English with the rest of the window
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
shim_busctl() { # VALUE | fail: a busctl in place of the real one, for every program of the run (the app center's action reads it with a PATH of its own)
	[[ -e /usr/bin/busctl.real ]] || cp -p /usr/bin/busctl /usr/bin/busctl.real
	if [[ $1 == fail ]]; then
		printf '#!/bin/sh\necho "Failed to connect to bus: No such file or directory" >&2\nexit 1\n' >/usr/bin/busctl
	else
		printf '#!/bin/sh\necho "%s"\n' "$1" >/usr/bin/busctl
	fi
	chmod +x /usr/bin/busctl
}
keep_old_problem() { sparky-stereo-problems keep --repair '["sparky-stereo-hardware","--auto"]' sparky-stereo-hardware plan-openlogi LOCAL254 openlogi 'an earlier failure' >/dev/null; }
# the plan window's note: the window's own functions (load_strings, plan_entry_note, plan_for_person) run as the script runs them,
# with the real actions/entry size (no fixture file for the size) and a system language chosen by the row; yad itself is not drawn
# (the script refuses a fixture in a window; the note is built by these functions and shown through plan_for_person)
window() { # SYSTEM-LANG SESSION-LANG
	local locale=$work/locale
	printf 'LANG=%s.UTF-8\n' "$1" >"$locale"
	LOCALE_FILE=$locale LANG=${2:-en_US}.UTF-8 bash -c '
		SHARE=/usr/share/sparky/sparky-stereo-hardware; LIB=/usr/lib/sparky-stereo-hardware; WORK=$(mktemp -d); fixture=
		source "$LIB/actions.sh"; source "$LIB/plan-packages.sh"; load_strings
		printf "note\tOpenLogi\t%s\n" "$(plan_entry_note openlogi)" >"$WORK/plan"
		plan_for_person "$WORK/plan"' >"$work/window.txt" 2>"$work/window.err"
	echo "--- the window's note (system language $1, the person's session language ${2:-en_US})"; cat "$work/window.txt" "$work/window.err"
}
case $row in
busctl-yes|busctl-no|busctl-unknown|busctl-nonet)
	fx=$(fixture f); logitech "$fx"
	case $row in busctl-yes|busctl-nonet) shim_busctl 'u 1' ;; busctl-no) shim_busctl 'u 2' ;; busctl-unknown) shim_busctl fail ;; esac
	case $row in
		busctl-yes) hw --auto --fixture "$fx" && status=1
			reject installed
			check problem_kept
			check bash -c "sparky-stereo-problems list --json 2>&1 | grep -Fq 'Download now:'"
			check bash -c "sparky-stereo-problems list 2>&1 | grep -Fq 'Repair: sparky-stereo-hardware --auto --metered-ok'" ;;
		busctl-nonet) hw --auto --fixture "$fx" && status=1
			reject installed
			check problem_kept
			check bash -c "sparky-stereo-problems list --json 2>&1 | grep -Fq 'size could not be read now'" ;;
		busctl-no) hw --auto --fixture "$fx" || true
			check installed
			reject grep -Fq 'metered' "$work/run.log" ;;
		busctl-unknown) hw --auto --fixture "$fx" || true
			check grep -Fq 'NOTE Could not tell whether this connection is metered (NetworkManager did not answer: Failed to connect to bus' "$work/run.log"
			check installed ;;
	esac ;;
stale-button|stale-unplugged|stale-solaar)
	fx=$(fixture f)
	case $row in
		stale-button) logitech "$fx"; printf 'yes\n' >"$fx/openlogi-present" ;;
		stale-solaar) logitech "$fx"; printf 'yes\n' >"$fx/solaar-present" ;;
	esac
	keep_old_problem
	check problem_kept
	hw --auto --fixture "$fx" || true
	reject problem_kept ;;
no-app-center)
	fx=$(fixture f); logitech "$fx"
	dpkg -r --force-depends sparky-aptus-stereo-appcenter >/dev/null 2>&1
	reject test -e /usr/lib/sparky-aptus-stereo-appcenter/actions/entry
	hw --auto --fixture "$fx" && status=1
	reject installed
	check problem_kept
	check bash -c "sparky-stereo-problems list --json 2>&1 | grep -Fq 'Install Stereo APTus'" ;;
no-app-center-metered)
	fx=$(fixture f); logitech "$fx"; shim_busctl 'u 1'
	dpkg -r --force-depends sparky-aptus-stereo-appcenter >/dev/null 2>&1
	reject test -e /usr/lib/sparky-aptus-stereo-appcenter/actions/entry
	hw --auto --fixture "$fx" && status=1
	reject installed
	check problem_kept
	check bash -c "sparky-stereo-problems list --json 2>&1 | grep -Fq 'Install Stereo APTus'"
	reject bash -c "sparky-stereo-problems list --json 2>&1 | grep -Fq 'size could not be read now'" ;;
window-en|window-pt_BR|window-pt_PT|window-session|window-fr|window-de|window-ja|window-es)
	case $row in
		window-fr) window fr_FR fr_FR ;;
		window-de) window de_DE de_DE ;;
		window-ja) window ja_JP ja_JP ;;
		window-es) window es_ES es_ES ;;
		window-en) window en_US en_US ;;
		window-pt_BR) window pt_BR pt_BR ;;
		window-pt_PT) window pt_PT pt_PT ;;
		window-session) window en_US pt_BR ;;
	esac
	check test -s "$work/window.txt"
	case $row in
		window-pt_BR) check grep -Fq 'Download agora:' "$work/window.txt"; reject grep -Fq 'Download now:' "$work/window.txt" ;;
		window-fr) check grep -Fq 'Téléchargement maintenant :' "$work/window.txt"; reject grep -Fq 'Download now:' "$work/window.txt" ;;
		window-de) check grep -Fq 'Download jetzt:' "$work/window.txt"; reject grep -Fq 'Download now:' "$work/window.txt" ;;
		window-ja) check grep -Fq '現在のダウンロード:' "$work/window.txt"; reject grep -Fq 'Download now:' "$work/window.txt" ;;
		window-es) check grep -Fq 'Descarga ahora:' "$work/window.txt"; reject grep -Fq 'Download now:' "$work/window.txt" ;;
		*) check grep -Fq 'Download now:' "$work/window.txt"; reject grep -Fq 'Download agora:' "$work/window.txt" ;;
	esac ;;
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
	check grep -Fq 'NOTE Logitech hardware found. Solaar is already installed and stays as it is, so OpenLogi is not installed beside it.' "$work/run.log" ;;
present)
	fx=$(fixture f); logitech "$fx"; printf 'yes\n' >"$fx/openlogi-present"
	hw --auto --fixture "$fx" || true
	reject grep -Fq openlogi "$work/run.log" ;;
none)
	fx=$(fixture f)
	hw --auto --fixture "$fx" || true
	reject grep -Fq openlogi "$work/run.log"
	reject installed ;;
metered-held|metered-held-pt_BR|metered-menu|metered-repair)
	fx=$(fixture f); logitech "$fx"; printf 'yes\n' >"$fx/metered"
	case $row in
		metered-held-pt_BR) printf 'LANG=pt_BR.UTF-8\n' >"$work/locale"
			LOCALE_FILE=$work/locale hw --auto --fixture "$fx" && status=1
			reject installed
			check problem_kept
			check bash -c "LC_ALL=pt_BR.UTF-8 LANGUAGE= sparky-stereo-problems list --json 2>&1 | grep -Fq 'O OpenLogi, o programa para os seus dispositivos Logitech, não é baixado sozinho em uma conexão limitada'"
			check bash -c "LC_ALL=pt_BR.UTF-8 LANGUAGE= sparky-stereo-problems list --json 2>&1 | grep -Fq 'Download agora:'" ;;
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
