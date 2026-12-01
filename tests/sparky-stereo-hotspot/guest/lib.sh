#!/bin/bash
# Helpers of row 1016's proof guest. The air is mac80211_hwsim: phy0's wlan0 is the card NetworkManager manages; the
# other radios go to network namespaces: "far" holds the other networks (hostapd), "phone" the device that joins
# (wpa_supplicant). Nothing here names a real network or device; test names and test passphrases only.
# hs1016.local=1 (guest-run.sh with RESULT_DISK=1): the results stay in the guest's memory during the case and go to a
# second virtio disk at its end, because the 9p share does not survive a suspend (virtio-9p has no restore, and QEMU
# resets the devices at an S3 wake-up)
if grep -qw 'hs1016.local=1' /proc/cmdline; then HS1016_LOCAL=1; R=/run/results/${SCEN:?}; else HS1016_LOCAL=; R=/results/${SCEN:?}; fi
mkdir -p "$R"
LOG=$R/proof.log
export R LOG
say() { echo "$*" | tee -a "$LOG"; }
check() { # check NAME CONDITION-COMMAND...
	local name=$1; shift
	if "$@" >>"$R/checks.out" 2>&1; then say "CHECK PASS $name"; else say "CHECK FAIL $name"; fi
}

radios() {
	modprobe mac80211_hwsim || return 1
	for _ in $(seq 1 100); do [ -e /sys/class/ieee80211/phy5 ] && break; sleep 0.1; done
	ip netns add far 2>/dev/null || :
	ip netns add phone 2>/dev/null || :
	ip netns add isp 2>/dev/null || :
	for p in 1 2 3 4; do iw phy "phy$p" set netns name far; done
	iw phy phy5 set netns name phone
	for _ in $(seq 1 100); do nmcli -t -f DEVICE,STATE device status 2>/dev/null | grep -q '^wlan0:disconnected' && break; sleep 0.2; done
}

# far_ap N CHANNEL WIDTH [SSID]: an open network on radio wlanN of "far": WIDTH 20, 40 (the channel's pair) or 80
far_ap() {
	local n=$1 ch=$2 w=$3 ssid=${4:-other-$1} conf=/run/hs1016-far-$1.conf
	local mode=a; [ "$ch" -le 14 ] && mode=g
	{
		echo "interface=wlan$n"; echo "driver=nl80211"; echo "ssid=$ssid"; echo "hw_mode=$mode"; echo "channel=$ch"
		echo "country_code=BR"; echo "ieee80211d=1"; echo "ieee80211n=1"; echo "ctrl_interface=/run/hostapd-far"
		case $w in
		40) echo "ht_capab=[HT40$(pair_sign "$ch")]" ;;
		80) echo "ht_capab=[HT40$(pair_sign "$ch")]"; echo "ieee80211ac=1"; echo "vht_oper_chwidth=1"
		    echo "vht_oper_centr_freq_seg0_idx=$(centre80 "$ch")" ;;
		esac
	} >"$conf"
	ip netns exec far hostapd -B -P "/run/hs1016-far-$n.pid" "$conf" >>"$R/hostapd.out" 2>&1
}
far_stop() { [ -f "/run/hs1016-far-$1.pid" ] && kill "$(cat "/run/hs1016-far-$1.pid")" 2>/dev/null; rm -f "/run/hs1016-far-$1.pid"; sleep 0.5; }
pair_sign() { case $1 in 36|44|52|60|100|108|116|124|132|140|149|157) echo "+" ;; *) echo "-" ;; esac; }
centre80() { case $1 in 36|40|44|48) echo 42 ;; 149|153|157|161) echo 155 ;; 52|56|60|64) echo 58 ;; *) echo 0 ;; esac; }

# phone_join SSID PSK SECONDS: the device tries to join; prints "joined" when wpa_supplicant completes, else "not joined"
phone_join() {
	local conf=/run/hs1016-phone.conf
	printf 'ctrl_interface=/run/wpa-phone\nnetwork={\n ssid="%s"\n psk="%s"\n key_mgmt=WPA-PSK\n scan_ssid=1\n}\n' "$1" "$2" >"$conf"
	ip netns exec phone wpa_supplicant -B -i wlan5 -c "$conf" -D nl80211 -P /run/hs1016-phone.pid -f "$R/phone-wpa.log" -t
	local t=0
	while [ "$t" -lt "$3" ]; do
		ip netns exec phone wpa_cli -p /run/wpa-phone -i wlan5 status 2>/dev/null | grep -q '^wpa_state=COMPLETED' && { echo joined; return 0; }
		sleep 1; t=$((t + 1))
	done
	echo "not joined"
}
phone_leave() { [ -f /run/hs1016-phone.pid ] && kill "$(cat /run/hs1016-phone.pid)" 2>/dev/null; rm -f /run/hs1016-phone.pid; sleep 0.5; }

# the internet of the guest: a veth pair to the "isp" namespace, 198.51.100.1 there, the default route through it
uplink() {
	ip link add up0 type veth peer name isp0
	ip link set isp0 netns isp
	ip addr add 198.51.100.2/24 dev up0; ip link set up0 up
	ip netns exec isp ip addr add 198.51.100.1/24 dev isp0
	ip netns exec isp ip link set isp0 up; ip netns exec isp ip link set lo up
	ip route add default via 198.51.100.1 dev up0 2>/dev/null || :
}

end_guest() {
	if [ "$HS1016_LOCAL" = 1 ]; then
		tar -c -C /run/results "$SCEN" | dd of=/dev/vdb bs=1M oflag=direct 2>/dev/null
		echo "results written to the results disk ($(du -sk "$R" | cut -f1) KiB)"
		# the 9p shares are gone after a suspend and a normal shutdown waits on them for ever: power off at once
		sync; systemctl poweroff -ff
	fi
	sync; systemctl poweroff --no-block
}

# ---- row 1016's package and the requests that start a hotspot
install_pkg() {
	dpkg -i "${STAGE_DIR:-/stage}"/sparky-stereo-hotspot_*_amd64.deb >"$R/install.txt" 2>&1
	check "package installed" dpkg-query -W sparky-stereo-hotspot
}
# hs_start NAME OUTFILE [CHANNEL]: the network applet's request after row 1016 (the start program, as root)
hs_start() {
	printf 'ssid=%s\npsk=%s\nchannel=%s\n' "hs-$SCEN" test-pass-1016 "${3:-0}" | sparky-stereo-hotspot start --iface wlan0 >"$R/$2" 2>&1
	echo "exit $?" >>"$R/$2"
}
# plasma_nm_start FLAGS [BAND]: plasma-nm 6.7.4's own request (libs/handler.cpp createHotspotInternal): a volatile
# profile, mode ap, ipv4 shared, no band, no channel, the password with psk-flags FLAGS (plasma-nm: 1, AgentOwned)
plasma_nm_start() {
	local dev uuid band=""
	dev=$(nmcli -g GENERAL.DBUS-PATH device show wlan0)
	uuid=$(cat /proc/sys/kernel/random/uuid)
	[ -n "${2:-}" ] && band=", 'band': <'$2'>"
	gdbus call --system --dest org.freedesktop.NetworkManager --object-path /org/freedesktop/NetworkManager \
		--method org.freedesktop.NetworkManager.AddAndActivateConnection2 \
		"{'connection': {'id': <'hs-$SCEN'>, 'uuid': <'$uuid'>, 'type': <'802-11-wireless'>, 'autoconnect': <false>}, '802-11-wireless': {'ssid': <b'hs-$SCEN'>, 'mode': <'ap'>$band}, '802-11-wireless-security': {'key-mgmt': <'wpa-psk'>, 'psk': <'test-pass-1016'>, 'psk-flags': <uint32 $1>}, 'ipv4': {'method': <'shared'>}}" \
		"$dev" "/" "{'persist': <'volatile'>}"
}
ap_channel() { iw dev wlan0 info 2>/dev/null | sed -n 's/.*channel \([0-9]*\) .*width: \([0-9]*\) MHz.*/\1 \2/p'; }
wait_for() { # wait_for SECONDS COMMAND...
	local s=$1; shift
	local t=0
	while [ "$t" -lt "$((s * 4))" ]; do "$@" >/dev/null 2>&1 && return 0; sleep 0.25; t=$((t + 1)); done
	return 1
}
problems() { sparky-stereo-problems list --json sparky-stereo-hotspot 2>/dev/null; }
has_problem() { problems | python3 -I -c 'import json,sys; k=sys.argv[1]; d=json.load(sys.stdin); sys.exit(0 if any(r.get("key")==k for r in d) else 1)' "$1"; }
problem_text() { problems | python3 -I -c 'import json,sys; k=sys.argv[1]; d=json.load(sys.stdin); print("".join(r.get("text","") for r in d if r.get("key")==k))' "$1"; }
docker_rules() { iptables -w -S DOCKER-USER 2>/dev/null | grep -c 'sparky-stereo-hotspot'; }
phone_ping() { ip netns exec phone ip addr add 10.42.0.50/24 dev wlan5 2>/dev/null; ip netns exec phone ip route add default via 10.42.0.1 2>/dev/null; ip netns exec phone ping -c 3 -W 2 198.51.100.1 >"$R/ping-$1.txt" 2>&1; }
not() { ! "$@"; }
is_ap() { iw dev wlan0 info 2>/dev/null | grep -q "type AP"; }
channel_is() { [ "$(ap_channel | cut -d' ' -f1)" = "$1" ]; }
ap_is() { [ "$(ap_channel)" = "$1" ]; }
channel_in() { local c; c=$(ap_channel | cut -d' ' -f1); [ -n "$c" ] && [ "$c" -ge "$1" ] && [ "$c" -le "$2" ]; }
rules_are() { [ "$(docker_rules)" = "$1" ]; }
problem_has() { problem_text "$1" | grep -q -- "$2"; }
unit_active() { systemctl is-active --quiet sparky-stereo-hotspot@wlan0.service; }

# ---- the cable (continuation 3): a phone's USB tethering, simulated. dummy_hcd gives a USB bus with a device side;
# a configfs gadget with Android's tethering function (rndis or ncm) is the phone; its network interface goes into the
# phone's namespace with a DHCP server, as Android's tethering serves one; this computer's side is the host driver
# (rndis_host or cdc_ncm), which NetworkManager sees as a wired device
G=/sys/kernel/config/usb_gadget/hs1016phone
gadget_up() { # gadget_up rndis|ncm [plain]: plain is a USB network that does not announce itself metered (a dock's)
	local fn=$1 announce=--dhcp-option-force=43,ANDROID_METERED
	[ "${2:-}" = plain ] && announce=--dhcp-option=option:router,192.168.42.129
	modprobe dummy_hcd; modprobe libcomposite
	mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config
	mkdir -p "$G"
	echo 0x18d1 >"$G/idVendor"; echo 0x4ee3 >"$G/idProduct"
	mkdir -p "$G/strings/0x409" "$G/configs/c.1/strings/0x409" "$G/functions/$fn.usb0"
	echo "test phone" >"$G/strings/0x409/product"; echo "$fn" >"$G/configs/c.1/strings/0x409/configuration"
	ln -s "$G/functions/$fn.usb0" "$G/configs/c.1/" 2>/dev/null || :
	ls /sys/class/udc | head -n1 >"$G/UDC"
	local phoneif; phoneif=$(cat "$G/functions/$fn.usb0/ifname")
	for _ in $(seq 1 50); do [ -n "$(cable_hostif)" ] && break; sleep 0.2; done
	ip link set "$phoneif" netns phone
	ip netns exec phone ip addr add 192.168.42.129/24 dev "$phoneif"
	ip netns exec phone ip link set "$phoneif" up
	ip netns exec phone dnsmasq --port=0 --interface="$phoneif" --bind-interfaces --dhcp-range=192.168.42.10,192.168.42.40,1h \
		--dhcp-option=option:router,192.168.42.129 "$announce" \
		--pid-file=/run/hs1016-phone-dnsmasq.pid --dhcp-leasefile=/run/hs1016-phone.leases
}
gadget_down() {
	[ -f /run/hs1016-phone-dnsmasq.pid ] && kill "$(cat /run/hs1016-phone-dnsmasq.pid)" 2>/dev/null; rm -f /run/hs1016-phone-dnsmasq.pid
	[ -d "$G" ] || return 0
	echo "" >"$G/UDC" 2>/dev/null || :
	rm -f "$G"/configs/c.1/*.usb0
	rmdir "$G"/configs/c.1/strings/0x409 "$G"/configs/c.1 "$G"/functions/*.usb0 "$G"/strings/0x409 "$G" 2>/dev/null || :
}
# this computer's side of the cable: the interface whose driver is a host driver of a phone's USB network
cable_hostif() {
	local n d
	for n in /sys/class/net/*; do
		d=$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)" 2>/dev/null)
		case $d in rndis_host | cdc_ncm | cdc_ether | ipheth) basename "$n"; return 0 ;; esac
	done
	return 1
}
default_via() { ip route show default | grep -q "dev $1"; }

# ---- NetworkManager's own access point of a given width (continuation 3, item 1): nm_ap CHANNEL WIDTH; ap_off
nm_ap() {
	nmcli connection delete hs1016-width >/dev/null 2>&1 || :
	nmcli connection add type wifi ifname wlan0 con-name hs1016-width autoconnect no ssid "hs-$SCEN" mode ap \
		802-11-wireless.band a 802-11-wireless.channel "$1" 802-11-wireless.channel-width "$2mhz" ipv4.method shared \
		wifi-sec.key-mgmt wpa-psk wifi-sec.psk test-pass-1016 >/dev/null
	timeout 60 nmcli --wait 45 connection up hs1016-width >/dev/null 2>&1
}
ap_off() { nmcli connection down hs1016-width >/dev/null 2>&1 || :; nmcli connection delete hs1016-width >/dev/null 2>&1 || :; wait_for 15 not is_ap; sleep 3; }

# ---- a restart of NetworkManager (continuation 6): what it keeps, what the dispatcher says, what comes back
# disp_log_on: a dispatcher script that writes every event with NetworkManager's unit state at that moment (no secret:
# the event, the interface, the profile's UUID and name)
disp_log_on() {
	cat >/etc/NetworkManager/dispatcher.d/01-hs1016-log <<'EOS'
#!/bin/sh
job=$(systemctl list-jobs --no-legend 2>/dev/null | awk '$2 == "NetworkManager.service" { print $3 }')
echo "$(date +%s.%N) event=$2 iface=$1 uuid=${CONNECTION_UUID:-} id=${CONNECTION_ID:-} NetworkManager=$(systemctl show -P ActiveState NetworkManager.service) job=${job:-none}" >>/run/hs1016-dispatcher.log
EOS
	chmod 0755 /etc/NetworkManager/dispatcher.d/01-hs1016-log
}
# probe_unit_on: a unit wanted by NetworkManager.service, to see whether a restart of NetworkManager starts it
# continuation 7: the dispatcher's events with what a suspend and a crash leave visible at that moment: NetworkManager's
# own State (10 is asleep), logind's PreparingForSleep, and the device's state and reason (37 is sleeping)
disp_log_sleep_on() {
	cat >/etc/NetworkManager/dispatcher.d/01-hs1016-log <<'EOS'
job=$(systemctl list-jobs --no-legend 2>/dev/null | awk '$2 == "NetworkManager.service" { print $3 }')
nmstate=$(busctl get-property org.freedesktop.NetworkManager /org/freedesktop/NetworkManager org.freedesktop.NetworkManager State 2>/dev/null | cut -d' ' -f2)
sleeping=$(busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager PreparingForSleep 2>/dev/null | cut -d' ' -f2)
dev=$(busctl call org.freedesktop.NetworkManager /org/freedesktop/NetworkManager org.freedesktop.NetworkManager GetDeviceByIpIface s "$1" 2>/dev/null | cut -d'"' -f2)
reason=$([ -n "$dev" ] && busctl get-property org.freedesktop.NetworkManager "$dev" org.freedesktop.NetworkManager.Device StateReason 2>/dev/null | cut -d' ' -f2-)
echo "$(date +%s.%N) event=$2 iface=$1 uuid=${CONNECTION_UUID:-} id=${CONNECTION_ID:-} NetworkManager=$(systemctl show -P ActiveState NetworkManager.service) pid=$(systemctl show -P MainPID NetworkManager.service) job=${job:-none} nm-state=${nmstate:-?} preparing-for-sleep=${sleeping:-?} device-state-reason=${reason:-?}" >>/run/hs1016-dispatcher.log
EOS
	chmod 0755 /etc/NetworkManager/dispatcher.d/01-hs1016-log
}
# a suspend as a person's: logind's suspend (so NetworkManager hears PrepareForSleep), woken by the clock after $1 s
sleep_wake() {
	local n0 b0 b1
	n0=$(journalctl -k -b --no-pager | grep -c 'PM: suspend exit')
	echo "$(date +%s.%N) suspend $2" >>/run/hs1016-dispatcher.log
	echo 0 >/sys/class/rtc/rtc0/wakealarm 2>/dev/null
	echo "+$1" >/sys/class/rtc/rtc0/wakealarm
	b0=$(cut -d' ' -f1 /proc/uptime)
	systemctl suspend
	# systemctl returns once the job is queued; the guest is back when the kernel says so once more
	wait_for $(($1 + 90)) sh -c '[ "$(journalctl -k -b --no-pager | grep -c "PM: suspend exit")" -gt '"$n0"' ]' || :
	b1=$(cut -d' ' -f1 /proc/uptime)
	echo "$(date +%s.%N) woke $2 (uptime $b0 -> $b1; suspend exits $n0 -> $(journalctl -k -b --no-pager | grep -c 'PM: suspend exit'))" >>/run/hs1016-dispatcher.log
	wait_for 30 sh -c 'nmcli -t general status >/dev/null 2>&1'
}
# NetworkManager killed (a crash), restarted by systemd as its unit says
nm_crash() {
	local pid
	pid=$(systemctl show -P MainPID NetworkManager.service)
	echo "$(date +%s.%N) kill -$1 $pid $2 (Restart=$(systemctl show -P Restart NetworkManager.service))" >>/run/hs1016-dispatcher.log
	kill -s "$1" "$pid"
	wait_for 60 sh -c '[ "$(systemctl show -P MainPID NetworkManager.service)" != "'"$pid"'" ] && [ "$(systemctl show -P MainPID NetworkManager.service)" != 0 ]'
	wait_for 30 sh -c 'nmcli -t general status >/dev/null 2>&1'
	echo "$(date +%s.%N) NetworkManager back as $(systemctl show -P MainPID NetworkManager.service) after $2 (result of the old: $(journalctl -b -u NetworkManager.service --no-pager | grep -o 'Main process exited.*\|Failed with result.*' | tail -2 | tr '\n' ' '))" >>/run/hs1016-dispatcher.log
}
probe_unit_on() {
	cat >/etc/systemd/system/hs1016-probe.service <<'EOS'
[Unit]
After=NetworkManager.service
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo "$(date +%%s.%%N) probe ran, NetworkManager $(systemctl show -P ActiveState NetworkManager.service)" >>/run/hs1016-probe.log'
EOS
	mkdir -p /etc/systemd/system/NetworkManager.service.wants
	ln -sf ../hs1016-probe.service /etc/systemd/system/NetworkManager.service.wants/hs1016-probe.service
	systemctl daemon-reload
}
# nm_profiles TAG: the profiles NetworkManager keeps in /run and /etc: file, UUID, its meta lines, and how many psk=
# lines it holds (counted, never printed)
nm_profiles() {
	local f
	{
		echo "== $1 $(date +%s.%N)"
		for f in /run/NetworkManager/system-connections/* /etc/NetworkManager/system-connections/*; do
			[ -f "$f" ] || continue
			echo "$f uuid=$(sed -n 's/^uuid=//p' "$f") psk-lines=$(grep -c '^psk=' "$f") mode=$(stat -c %a "$f") meta=$(sed -n '/^\[\.nmmeta\]/,/^\[/p' "$f" | grep '=' | tr '\n' ' ')"
		done
		nmcli -t -f NAME,UUID,TYPE,AUTOCONNECT,ACTIVE,STATE connection show 2>&1 | grep -v loopback
	} >>"$R/profiles.txt"
}
# nm_restart TAG: what a NetworkManager upgrade does (its postinst: deb-systemd-invoke restart), then NetworkManager
# answering again
nm_restart() {
	echo "$(date +%s.%N) restart $1" >>/run/hs1016-dispatcher.log
	systemctl restart NetworkManager.service
	wait_for 30 sh -c 'nmcli -t general status >/dev/null 2>&1'
}
phone_state() { ip netns exec phone wpa_cli -p /run/wpa-phone -i wlan5 status 2>/dev/null | sed -n 's/^wpa_state=//p'; }
hotspot_off() { # stops whatever access point is up on wlan0 and forgets the test profiles
	sparky-stereo-hotspot stop --iface wlan0 >/dev/null 2>&1 || :
	nmcli -t -f UUID,TYPE connection show --active | grep wireless | cut -d: -f1 | xargs -r -n1 nmcli connection down uuid >/dev/null 2>&1
	for c in hs-saved-yes hs-saved-no; do nmcli connection delete "$c" >/dev/null 2>&1 || :; done
	wait_for 15 not is_ap; sleep 3
}
# the hotspot's profile file in NetworkManager's memory (/run): exists? (its secret is counted by nm_profiles, never shown)
run_profile() { grep -lqs "^uuid=$1" /run/NetworkManager/system-connections/* 2>/dev/null; }
engine_uuid() { sparky-stereo-hotspot status --iface wlan0 2>/dev/null | sed -n 's/^uuid=//p' | head -1; }
# the phone stays configured for the hotspot's name and rejoins by itself, as a phone that saved the network does
phone_rejoined() { [ "$(phone_state)" = COMPLETED ]; }
problem_keys() { problems | python3 -I -c 'import json,sys; print(" ".join(sorted(r.get("key","") for r in json.load(sys.stdin))) or "none")' 2>/dev/null; }
no_problem() { ! has_problem "$1"; }
none_kept() { local k; k=$(problem_keys); echo "kept: $k"; [ "$k" = none ]; }
