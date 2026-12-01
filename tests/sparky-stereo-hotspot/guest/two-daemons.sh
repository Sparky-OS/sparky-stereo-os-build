#!/bin/bash
# Row 1016, continuation 4: two real KDE Connect daemons on a real link, in the Plasma guest. The computer's is the
# person's own kdeconnectd (the staged kdeconnect +stereo3d5, started in the person's Plasma session, so pkexec meets an
# active local session as on a desktop); the phone's is kdeconnectcore's Daemon with its LAN link provider in the
# "phone" namespace (the asker, tests/sparky-stereo-hotspot/kdc-asker, from /stage/asker), on a veth pair: the network
# both are on. Pairing is the person's act: the asker asks, the person accepts on the computer (QEMU's pointer, from
# the host). Steps, one per call (gcmd.sh, as root): link | pair | start | stop | unpaired | log
#   SCEN=plasma/two bash /kit/guest/two-daemons.sh STEP
set -u
SCEN=${SCEN:-plasma/two}
export SCEN
. /kit/guest/lib.sh
# the computer as KDE Connect names it to a peer: DeviceInfo::filterName (core/deviceinfo.h) drops "',;:.!?()[]<> and
# keeps 32 characters, so a host name with a dot (localhost.localdomain) is seen as localhostlocaldomain
PC=$(hostname | tr -d "\"',;:.!?()[]<>" | cut -c1-32)
ask() { # ask CONF NAME MODE [ARGS...]: one asker run in the phone's namespace, its own identity in /run/CONF
	local conf=$1 name=$2 mode=$3; shift 3
	# the asker sets Qt's library paths to its plugin folder only (so the system's KDE Connect plugins stay out of the
	# phone), which also hides Qt's TLS backends (plugins/tls): no key can be made. Its folder here holds both.
	local plugins=/run/hs1016-asker-plugins
	if [ ! -d "$plugins/tls" ]; then
		mkdir -p "$plugins/kdeconnect" "$plugins/tls"
		cp /stage/asker/plugins/kdeconnect/*.so "$plugins/kdeconnect/"
		ln -s /usr/lib/x86_64-linux-gnu/qt6/plugins/tls/*.so "$plugins/tls/"
	fi
	mkdir -p "/run/$conf/config" "/run/$conf/data" "/run/$conf/run"; chmod 700 "/run/$conf" "/run/$conf/run"
	ip netns exec phone env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME="/run/$conf" XDG_CONFIG_HOME="/run/$conf/config" \
		XDG_DATA_HOME="/run/$conf/data" XDG_RUNTIME_DIR="/run/$conf/run" QT_QPA_PLATFORM=offscreen \
		LD_LIBRARY_PATH=/stage/asker/lib ASKER_PLUGINS="$plugins" ASKER_ANSWERS="$R/answers-$conf.jsonl" \
		ASKER_SECRET="/run/$conf/secret" QT_LOGGING_RULES='kdeconnect.*.debug=true' \
		dbus-run-session -- /stage/asker/bin/hotspot-asker --pc "$PC" --name "$name" --address 192.168.77.1 --mode "$mode" "$@"
}
last_answer() { tail -n1 "$R/answers-$1.jsonl" 2>/dev/null; }
field() { python3 -I -c 'import json,sys; print(json.loads(sys.argv[1]).get(sys.argv[2], ""))' "$(last_answer "$1")" "$2"; }
case ${1:?step} in
link)
	# the network both are on (a router's, here a veth pair): the computer 192.168.77.1, the phone 192.168.77.2
	ip link show lan0 >/dev/null 2>&1 || {
		ip link add lan0 type veth peer name lan1
		ip link set lan1 netns phone
		ip addr add 192.168.77.1/24 dev lan0; ip link set lan0 up
		ip -n phone addr add 192.168.77.2/24 dev lan1; ip -n phone link set lan1 up; ip -n phone link set lo up
	}
	check "the phone reaches the computer on the network both are on" ip netns exec phone ping -c 2 -W 2 192.168.77.1
	pgrep -u person -x kdeconnectd >"$R/pc-daemon.txt"
	check "the person's kdeconnectd runs" test -s "$R/pc-daemon.txt"
	dpkg-query -W -f='${Package} ${Version}\n' kdeconnect kdeconnect-libs sparky-stereo-hotspot >>"$LOG"
	;;
pair)
	# the phone's person asks to pair; the computer's person accepts (or not) on the screen: up to 150 s
	ask phone1 "Test phone" pair --timeout 150 >"$R/pair.txt" 2>"$R/pair.err"
	echo "exit $?" >>"$R/pair.txt"
	cat "$R/pair.txt" >>"$LOG"
	check "paired by the person's act" grep -qx "paired with $PC" "$R/pair.txt"
	;;
start)
	# the paired phone asks for a link; its link on the network both are on is limited (54 Mbit/s): the hotspot
	ask phone1 "Test phone" start --channels "36 40 44 48 149 153 157 161 165" --timeout 90 >"$R/start.txt" 2>"$R/start.err"
	echo "exit $?" >>"$R/start.txt"
	cat "$R/start.txt" >>"$LOG"; last_answer phone1 >>"$LOG"
	check "the request was answered over the link" grep -qx answered "$R/start.txt"
	check "the answer: the hotspot is up" test "$(field phone1 state)" = up
	check "the answer names the channel served" test "$(field phone1 channel)" = "$(ap_channel | cut -d' ' -f1)"
	check "the answer carries this computer's address on the hotspot" test -n "$(field phone1 address)"
	check "the answer's password is kept for the phone only (masked in the results)" test "$(field phone1 password)" = "(set)"
	check "no window asked the person anything (polkit allowed the active session)" sh -c '! journalctl -b --no-pager -u polkit | grep -qi "authentication agent"'
	# the phone saves the network and joins it, as the app does with the answer
	ssid=$(sed -n 1p /run/phone1/secret); psk=$(sed -n 2p /run/phone1/secret)
	say "the phone joins the hotspot: $(phone_join "$ssid" "$psk" 60)"
	addr=$(field phone1 address)
	ip netns exec phone dhclient -1 -4 wlan5 >/dev/null 2>&1 || ip netns exec phone ip addr add 10.42.0.50/24 dev wlan5 2>/dev/null
	check "on the hotspot the phone reaches this computer's answered address" ip netns exec phone ping -c 3 -W 2 "$addr"
	;;
stop)
	# the casting ends: the phone's daemon comes back (its link had dropped when the asker ended) and asks to stop
	phone_leave
	ask phone1 "Test phone" stop --timeout 60 >"$R/stop.txt" 2>"$R/stop.err"
	echo "exit $?" >>"$R/stop.txt"
	cat "$R/stop.txt" >>"$LOG"; last_answer phone1 >>"$LOG"
	check "the stop was answered" test "$(field phone1 state)" = stopped
	check "the hotspot the request started is down" wait_for 20 not is_ap
	;;
unpaired)
	# a daemon nobody paired asks for the link: the computer's core gives its packet to no plugin
	is_ap && { say "a hotspot is up before the unpaired request"; }
	ask stranger "Unpaired phone" start-unpaired --channels "36 40 44 48 149 153 157 161 165" --quiet 25 --timeout 90 >"$R/unpaired.txt" 2>"$R/unpaired.err"
	echo "exit $?" >>"$R/unpaired.txt"
	cat "$R/unpaired.txt" >>"$LOG"
	check "the unpaired request went over the link" grep -q "request start sent to $PC (not paired)$" "$R/unpaired.txt"
	check "the unpaired daemon gets no answer" grep -qx "no answer in 25 s" "$R/unpaired.txt"
	check "no hotspot was started for it" not is_ap
	check "the plugin never asked it to pair" sh -c '! grep -q "pairing asked by" "$1"' sh "$R/unpaired.txt"
	;;
log)
	journalctl -b --no-pager _COMM=kdeconnectd >"$R/pc-kdeconnectd.journal" 2>&1
	journalctl -b --no-pager -u 'sparky-stereo-hotspot@*' >"$R/life.journal" 2>&1
	grep -c . "$R/pc-kdeconnectd.journal"
	;;
esac
