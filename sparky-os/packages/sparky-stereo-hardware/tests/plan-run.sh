#!/bin/bash
# Run inside a disposable systemd Docker container serving the edition archive.
# Install the Hardware Setup package first. The published control changes only
# the fixture guard in a copy of the released entry point.
set -euo pipefail
[[ -e /.dockerenv && $(ps -p 1 -o comm=) == systemd && $EUID == 0 ]]
mode=$1
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
work=$(mktemp -d /var/tmp/sparky-hardware-test.XXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
cd "$work"
exe=/usr/bin/sparky-stereo-hardware
if [[ $mode == published ]]; then
	sed '/^if \[\[ -n "$fixture" \]\] && ! $dry; then echo .*Fixtures require.*; fi$/d' "$exe" > "$work/released-runner"
	chmod +x "$work/released-runner"
	exe=$work/released-runner
fi
# Keep unrelated sensor probing away from the host. The firmware double below
# is used only for the case whose installer must leave its package missing.
printf '#!/bin/sh\nexit 0\n' > bin/sensors-detect
chmod +x bin/sensors-detect
export PATH="$work/bin:$PATH"
mkdir base
for name in lspci lsusb cpuinfo firmware-packages input-properties hid-uevents nvidia-detect; do : >"base/$name"; done
printf '1\n' >base/laptop
printf 'amd64\n' >base/architecture
printf '0000:01:00.0 VGA compatible controller [0300]: AMD [1002:67df]\n' >amd-pci

installed() { [[ $(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null) == installed ]]; }
reject() {
	if "$@"; then
		echo "FAIL: unexpectedly succeeded: $*" >&2
		return 1
	fi
}
run_case() {
	local name=$1 expected=$2 status=0
	echo "=== $mode $name"
	"$exe" --auto --fixture "$work/$name" > "$name.log" 2>&1 || status=$?
	cat "$name.log"
	echo "exit=$status"
	[[ $status == "$expected" ]]
}
assert_plan_installed() {
	local name
	while IFS= read -r name; do
		installed "$name" || { echo "FAIL: planned package $name has no installed dpkg status"; return 1; }
	done < <(awk -F '\t' '$1 == "package" {print $2}' "$1")
}

cp -r base laptop
printf '0\n' >laptop/laptop
cp -r base logitech
printf 'Bus 001 Device 002: ID 046d:c52b Logitech receiver\n' >logitech/lsusb
cp -r base amd
cp amd-pci amd/lspci
cp -r base firmware
printf 'firmware-iwlwifi\n' >firmware/firmware-packages
cp -r base cooler
printf 'nct6798\t2\n' >cooler/hwmon-fans

if installed lact; then apt-get -y purge lact >/dev/null; fi
if [[ $mode == published ]]; then
	run_case laptop 1
	grep -F 'task-laptop' laptop.log
	run_case amd 0
	grep -F $'package\tlact' amd.log
	reject assert_plan_installed amd.log
	reject systemctl is-active --quiet lactd
	run_case logitech 0
	reject grep -F $'offer\topenlogi' logitech.log
	run_case cooler 0
	grep -F $'package\tcoolercontrold' cooler.log
	reject assert_plan_installed cooler.log
	printf '#!/bin/sh\nexit 0\n' >bin/isenkram-autoinstall-firmware
	chmod +x bin/isenkram-autoinstall-firmware
	run_case firmware 0
	reject assert_plan_installed firmware.log
	exit 0
fi
[[ $mode == successor ]]
run_case laptop 0
reject grep -F $'package\ttask-laptop' laptop.log
assert_plan_installed laptop.log
run_case logitech 0
grep -F $'offer\topenlogi\t046d:c52b' logitech.log
reject installed openlogi
reject grep -E '^package[[:space:]]+(openlogi|solaar)($|[[:space:]])' logitech.log
assert_plan_installed logitech.log

# The installed CoreCtrl package supplies this fact. The /usr/local executable
# serves as the separate personal LACT case.
apt-get -y --no-install-recommends --no-remove install corectrl sparky-stereo-corectrl=0.1.1+lc1 >/tmp/corectrl-apt.log 2>&1
test -x /usr/bin/corectrl
cp -r amd corectrl
printf 'yes\n' >corectrl/corectrl
run_case corectrl 0
grep -F 'Keeping your CoreCtrl installation.' corectrl.log
reject grep -F $'package\tlact' corectrl.log
dpkg-query -W corectrl sparky-stereo-corectrl
assert_plan_installed corectrl.log
apt-get -y purge sparky-stereo-corectrl corectrl >/dev/null

cp -r amd personal-lact
printf '#!/bin/sh\nexit 0\n' > /usr/local/bin/lact
chmod +x /usr/local/bin/lact
sha256sum /usr/local/bin/lact >local.sha256
printf 'yes\n' >personal-lact/lact-local
run_case personal-lact 0
grep -F 'Keeping your LACT installation.' personal-lact.log
reject grep -F $'package\tlact' personal-lact.log
reject installed lact
sha256sum -c local.sha256
rm /usr/local/bin/lact

# This container has no AMD PCI device, so the readback must fail by address.
run_case amd 1
assert_plan_installed amd.log
systemctl is-enabled lactd --quiet
systemctl is-active lactd --quiet
grep -F 'did not report these detected AMD cards: 0000:01:00.0' amd.log
sparky-stereo-problems list | tee amd-problems
grep -F '0000:01:00.0' amd-problems
apt-get -y purge lact >/dev/null

run_case cooler 1
# the Cooling page with the service, never upstream's window (row 790)
reject grep -Fx $'package\tcoolercontrol' cooler.log
for package in coolercontrold sparky-stereo-cooling; do
	grep -F "The configured repositories do not carry $package." cooler.log
	reject installed "$package"
done
sparky-stereo-problems list

printf '#!/bin/sh\nexit 0\n' >bin/isenkram-autoinstall-firmware
chmod +x bin/isenkram-autoinstall-firmware
run_case firmware 1
grep -F 'firmware-iwlwifi is still missing after the install step.' firmware.log
! installed firmware-iwlwifi
sparky-stereo-problems list
