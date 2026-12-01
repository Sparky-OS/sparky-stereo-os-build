#!/bin/bash
# Row 1016, continuation 4: the staged sources installed with apt in the Plasma guest of the round's set (the published
# tree and the round's pool r1129a installed, no network): apt sees only the stage's repository (/stage/repo, its
# Release with the edition's origin, so the guest's 1001 pin ranks it as the edition's) and what is installed, so
# anything the four sources need that the round's set lacks shows as an error. Steps, one per call (gcmd.sh, as root):
#   hotspot-up   the engine from the stage, a hotspot started by it, a phone joined and pinging (continuation 5)
#   nm-upgrade   network-manager and libnm0 only, while the hotspot is up (item 2): what restarts, the hotspot after
#   after-upgrade  30 s later: the phone still joined, the longest gap in its pings, the hotspot's life
#   all          the four sources together (item 4): sparky-stereo-hotspot, plasma-nm, network-manager, kdeconnect
#   session      plasmashell and the person's kdeconnectd started again on the new packages
#   nm-restart   (continuation 6) with the hotspot the applet's button started, NetworkManager restarted as its upgrade
#                does: the hotspot back by itself, its sentence kept, the applet following it (seen in a capture)
#   SCEN=plasma/together bash /kit/guest/together.sh STEP
set -u
SCEN=${SCEN:-plasma/together}
export SCEN
# the versions the stage holds (continuation 6: the engine 0.1.5 and plasma-nm +stereo3d4)
WANT_ENGINE=${WANT_ENGINE:-0.1.5}
WANT_PNM=${WANT_PNM:-+stereo3d4}
. /kit/guest/lib.sh
APT=(-o Dir::Etc::SourceList=/dev/null -o Dir::Etc::SourceParts=/etc/apt/stage.d)
stage_repo() {
	# the root came from Docker's Debian image, whose policy-rc.d (exit 101) refuses every start and restart a package
	# asks for; an installed edition has none, so it goes before any package of the stage is installed
	[ -e /usr/sbin/policy-rc.d ] && rm -f /usr/sbin/policy-rc.d && say "rig: Docker's policy-rc.d removed, as on an installed edition"
	mkdir -p /etc/apt/stage.d
	printf 'Types: deb\nURIs: file:/stage/repo\nSuites: ./\nTrusted: yes\n' >/etc/apt/stage.d/stage.sources
	apt-get "${APT[@]}" -q update >"$R/apt-update-$1.txt" 2>&1
}
nm_state() { # nm_state LABEL: NetworkManager's process, the access point, the hotspot's life
	{
		echo "$1: NetworkManager $(dpkg-query -W -f='${Version}' network-manager), MainPID $(systemctl show -p MainPID --value NetworkManager), since $(systemctl show -p ActiveEnterTimestamp --value NetworkManager)"
		echo "$1: wlan0 $(iw dev wlan0 info 2>/dev/null | sed -n 's/.*type \(.*\)/\1/p') $(ap_channel)"
		echo "$1: life $(systemctl is-active sparky-stereo-hotspot@wlan0.service), MainPID $(systemctl show -p MainPID --value sparky-stereo-hotspot@wlan0.service)"
	} | tee -a "$LOG"
}
case ${1:?step} in
hotspot-up)
	# continuation 5: the engine from the stage's repository, a hotspot as the applet's button starts it (the start program
	# as root, name and password on its standard input), a phone joined and pinging the internet every half second
	stage_repo up
	DEBIAN_FRONTEND=noninteractive apt-get "${APT[@]}" -y install sparky-stereo-hotspot >"$R/engine-install.txt" 2>&1
	check "the engine 0.1.4 is installed from the stage" sh -c 'dpkg-query -W -f="\${Version}" sparky-stereo-hotspot | grep -qx 0.1.4'
	hs_start x start-up.txt
	grep -E '^(channel|width|exit|say)=' "$R/start-up.txt" | sed 's/^/start: /' | tee -a "$LOG"
	check "the hotspot is up" wait_for 20 is_ap
	say "the phone joins: $(phone_join "hs-$SCEN" test-pass-1016 60)"
	# the rig's uplink (up0) is a veth NetworkManager does not manage; NetworkManager enables forwarding on the devices it
	# manages while a shared connection is active (ipv4.forwarding auto, _dev_ipforwarding4_start), so the rig does it here
	sysctl -qw net.ipv4.conf.up0.forwarding=1; say "rig: up0 forwards as a managed uplink would"
	phone_ping up
	check "the phone reaches the internet through the hotspot" grep -q ' 0% packet loss' "$R/ping-up.txt"
	ip netns exec phone sh -c 'ping -D -i 0.5 -W 1 198.51.100.1 >/results/'"$SCEN"'/phone-ping.log 2>&1 & echo $! >/run/hs1016-ping.pid'
	nm_state up
	;;
after-upgrade)
	sleep 30
	nm_state after30s
	check "the phone is still joined" sh -c 'ip netns exec phone wpa_cli -p /run/wpa-phone -i wlan5 status | grep -q "^wpa_state=COMPLETED"'
	kill "$(cat /run/hs1016-ping.pid)" 2>/dev/null; sleep 1
	python3 -I - "$R/phone-ping.log" <<'GAP' | tee -a "$LOG"
import re, sys
times = [float(m.group(1)) for m in re.finditer(r'^\[(\d+\.\d+)\] \d+ bytes from', open(sys.argv[1]).read(), re.M)]
gaps = [b - a for a, b in zip(times, times[1:])]
print(f"phone's pings answered: {len(times)}; the longest gap between two answers: {max(gaps) if gaps else 0:.1f} s")
GAP
	journalctl -b --no-pager -u 'sparky-stereo-hotspot@*' --since "-5min" | tail -15 >"$R/life-after-upgrade.txt"
	journalctl -b --no-pager -u NetworkManager --since "-5min" | grep -E 'exiting|starting|wlan0: state change|hotspot|ap-' | tail -25 >"$R/nm-journal-after.txt"
	;;
nm-upgrade)
	stage_repo nm
	nm_state before
	systemctl show -p MainPID --value NetworkManager >"$R/nm-pid-before.txt"
	ap_channel >"$R/ap-before.txt"
	apt-get "${APT[@]}" -s install network-manager >"$R/nm-sim.txt" 2>&1
	grep -E '^(Inst|Remv|Conf)' "$R/nm-sim.txt" | tee -a "$LOG"
	check "apt plans to remove nothing" sh -c '! grep -q "^Remv" "$1"' sh "$R/nm-sim.txt"
	DEBIAN_FRONTEND=noninteractive apt-get "${APT[@]}" -y install network-manager >"$R/nm-install.txt" 2>&1
	echo "exit $?" >>"$R/nm-install.txt"
	check "the upgrade ends well" grep -qx "exit 0" "$R/nm-install.txt"
	sleep 10
	nm_state after
	check "the edition's network-manager is installed" sh -c 'dpkg-query -W -f="\${Version}" network-manager | grep -q "+stereo3d1"'
	say "NetworkManager restarted by the upgrade: $([ "$(systemctl show -p MainPID --value NetworkManager)" != "$(cat "$R/nm-pid-before.txt")" ] && echo yes || echo no)"
	say "the hotspot after the upgrade: $(is_ap && echo "up, $(ap_channel)" || echo down) (before: $(cat "$R/ap-before.txt"))"
	journalctl -b --no-pager -u NetworkManager --since "-3min" | grep -E "starting|exiting|shutdown|hotspot|wlan0: state change|caught SIGTERM" | tail -20 >"$R/nm-journal-upgrade.txt"
	sed -n '/^Setting up network-manager/,$p' "$R/nm-install.txt" | head -8 >>"$LOG"
	;;
all)
	stage_repo all
	dpkg-query -W -f='${Package} ${Version}\n' sparky-stereo-hotspot plasma-nm network-manager libnm0 kdeconnect kdeconnect-libs 2>&1 | tee "$R/before.txt" >>"$LOG"
	apt-get "${APT[@]}" -s install sparky-stereo-hotspot plasma-nm network-manager kdeconnect >"$R/sim.txt" 2>&1
	grep -E '^(Inst|Remv)' "$R/sim.txt" | tee -a "$LOG"
	check "apt plans to remove nothing" sh -c '! grep -q "^Remv" "$1"' sh "$R/sim.txt"
	check "apt finds every dependency in the round's set and the stage" sh -c '! grep -qE "^E:|unmet" "$1"' sh "$R/sim.txt"
	DEBIAN_FRONTEND=noninteractive apt-get "${APT[@]}" -y install sparky-stereo-hotspot plasma-nm network-manager kdeconnect >"$R/install.txt" 2>&1
	echo "exit $?" >>"$R/install.txt"
	check "the install ends well" grep -qx "exit 0" "$R/install.txt"
	dpkg-query -W -f='${Package} ${Version}\n' sparky-stereo-hotspot plasma-nm network-manager libnm0 kdeconnect kdeconnect-libs | tee "$R/after.txt" >>"$LOG"
	check "sparky-stereo-hotspot $WANT_ENGINE" grep -qx "sparky-stereo-hotspot $WANT_ENGINE" "$R/after.txt"
	check "plasma-nm $WANT_PNM" grep -q "^plasma-nm .*$WANT_PNM" "$R/after.txt"
	check "network-manager +stereo3d1" grep -q "^network-manager .*+stereo3d1" "$R/after.txt"
	check "kdeconnect +stereo3d5" grep -q "^kdeconnect .*+stereo3d5" "$R/after.txt"
	dpkg --audit >"$R/audit.txt" 2>&1
	check "dpkg --audit finds nothing half installed" test ! -s "$R/audit.txt"
	;;
four)
	# continuation 7: the four sources with a chosen plasma-nm (PNM_VERSION, e.g. 4:6.7.4-2+stereo3d4+lc1 for the red)
	stage_repo four
	DEBIAN_FRONTEND=noninteractive apt-get "${APT[@]}" -y install sparky-stereo-hotspot plasma-nm="${PNM_VERSION:?}" network-manager kdeconnect \
		sparky-stereo-problems-plasma kdialog wl-clipboard >"$R/install-four.txt" 2>&1
	echo "exit $?" >>"$R/install-four.txt"
	check "the install ends well" grep -qx "exit 0" "$R/install-four.txt"
	check "nothing removed" sh -c '! grep -qE "^(Remv|Removing) " "$1"' sh "$R/install-four.txt"
	dpkg-query -W -f='${Package} ${Version}\n' sparky-stereo-hotspot plasma-nm network-manager libnm0 kdeconnect | tee -a "$LOG"
	;;
pw-reset)
	# a fresh account for the hotspot's settings: no plasma-nm configuration, System Settings closed, the applet's
	# process started again (it reads the configuration afresh)
	pkill -u person -x systemsettings; pkill -u person -x kcmshell6; sleep 1
	rm -f /home/person/.config/plasma-nm
	systemctl --user -M person@ restart plasma-plasmashell.service; sleep 10
	check "no plasma-nm configuration" test ! -e /home/person/.config/plasma-nm
	;;
settings)
	# System Settings on the Wi-Fi & Internet page, as the person opens it
	systemd-run --user -M person@ --collect --unit="hs1016-settings-$$" /usr/bin/systemsettings kcm_networkmanagement >/dev/null 2>&1
	sleep 8
	;;
pw-hashes)
	# what each holder has, as short SHA-256 prefixes (never the password): the clipboard (copied from the dialog's
	# field as a person copies it), plasma-nm's saved configuration, and the hotspot NetworkManager serves
	clip=$(runuser -u person -- env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 wl-paste -n 2>/dev/null | sha256sum | cut -c1-12)
	file=$(sed -n 's/^HotspotPassword=//p' /home/person/.config/plasma-nm 2>/dev/null | head -n1 | tr -d '\n' | sha256sum | cut -c1-12)
	grep -q '^HotspotPassword=' /home/person/.config/plasma-nm 2>/dev/null || file=none
	uuid=$(nmcli -t -f UUID,TYPE,DEVICE connection show --active | awk -F: '$2 == "802-11-wireless" && $3 == "wlan0" { print $1 }')
	hot=none; [ -n "$uuid" ] && hot=$(nmcli -s -g 802-11-wireless-security.psk connection show uuid "$uuid" | tr -d '\n' | sha256sum | cut -c1-12)
	say "HASHES ${LABEL:-}: dialog-copied=$clip saved=$file hotspot=$hot"
	;;
nm-restart)
	nm_state before
	uuid=$(sparky-stereo-hotspot status --iface wlan0 | sed -n 's/^uuid=//p' | head -1)
	echo "$(date +%s.%N) restart" >>"$R/restart-times.txt"
	systemctl restart NetworkManager.service
	check "after the restart: the hotspot comes back by itself" wait_for 90 is_ap
	nm_state after
	check "after the restart: the same profile (the applet follows it by its UUID)" sh -c '[ -n "$1" ] && nmcli -t -f UUID connection show --active | grep -qx "$1"' sh "$uuid"
	check "after the restart: said" wait_for 30 problem_has back "^NetworkManager restarted; the hotspot is on again on channel"
	problem_text back | tee "$R/said-back.txt" >>"$LOG"
	journalctl -b --no-pager -u 'sparky-stereo-hotspot*' --since "-3min" >"$R/units-after-restart.txt"
	;;
session)
	systemctl --user -M person@ restart plasma-plasmashell.service
	pkill -u person -x kdeconnectd
	sleep 2
	systemd-run --user -M person@ --collect --unit=hs1016-kdeconnectd --setenv=QT_LOGGING_RULES='kdeconnect.*.debug=true' \
		/usr/bin/kdeconnectd >/dev/null 2>&1
	sleep 8
	check "plasmashell runs on the new plasma-nm" pgrep -u person -x plasmashell
	check "the person's kdeconnectd runs on the new kdeconnect" pgrep -u person -x kdeconnectd
	;;
esac
