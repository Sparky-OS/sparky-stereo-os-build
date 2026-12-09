#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/09
# Copyright 2026 under the GNU GPL3 License
# thermald on an Intel machine without Hardware Setup, once per installed system (row 667). Container, root, network for
# apt, sparky-stereo-problems installed, the built package unpacked at /t/hw, a cpuinfo fixture mounted over /proc/cpuinfo.
# CASE is one of:
#   intel-new        Intel, thermald never installed: installed (manual), stamp, no problem kept; a second run does nothing
#   intel-there      Intel, thermald installed: left as it is, stamp
#   intel-removed    Intel, thermald installed then removed (configuration kept): not installed again, stamp
#   other            another CPU: nothing installed, stamp
#   intel-metered    Intel on a metered connection: nothing downloaded, LOCAL216 kept with its Repair; the Repair installs it
#   intel-offline    Intel, the download fails: LOCAL215 kept with the output and its Repair, stamp; the Repair, once the
#                    network is back, installs it and clears the problem
#   docker run --rm --ulimit core=1 -e CASE=intel-new -v DIR:/t:ro -v CPUINFO:/proc/cpuinfo:ro IMAGE bash /t/thermald-first.sh
set -u
export DEBIAN_FRONTEND=noninteractive
failed=0
ok() { echo "PASS $CASE: $*"; }
bad() { echo "FAIL $CASE: $*"; failed=1; }
cp -a /t/hw/usr/lib/sparky-stereo-hardware /usr/lib/
cp /t/hw/usr/lib/systemd/catalog/sparky-stereo-hardware*.catalog /usr/lib/systemd/catalog/ 2>/dev/null || true
S=/usr/lib/sparky-stereo-hardware/thermald-manual
FIRST=/var/lib/sparky-stereo-hardware/thermald-first
REC=/var/lib/sparky-stereo-problems/sparky-stereo-hardware_thermald.json
status() { dpkg-query -W -f='${db:Status-Status}' thermald 2>/dev/null || echo not-installed; }
is_manual() { [ -n "$(apt-mark showmanual thermald)" ]; }
key() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["message"], json.dumps(d.get("repair")))' "$REC" 2>/dev/null; }
apt-get -qq update >/dev/null 2>&1
echo "== $CASE: $(grep -m1 '^vendor_id' /proc/cpuinfo)"
case $CASE in
intel-there) apt-get -qq install -y thermald >/dev/null 2>&1 ;;
intel-removed) apt-get -qq install -y thermald >/dev/null 2>&1 && apt-get -qq remove -y thermald >/dev/null 2>&1 ;;
intel-metered) mkdir -p /usr/local/bin && printf '#!/bin/sh\necho "u 1"\n' >/usr/local/bin/busctl && chmod 755 /usr/local/bin/busctl ;;
intel-offline) printf 'Acquire::https::Proxy "http://127.0.0.1:9";\nAcquire::http::Proxy "http://127.0.0.1:9";\n' >/etc/apt/apt.conf.d/99offline
	apt-get clean ;;
esac
before=$(status)
echo "before: thermald $before"
"$S" first; echo "first exit $?"
after=$(status)
echo "after: thermald $after; stamp $([ -e $FIRST ] && echo yes || echo no); problem $(key || echo none)"
[ -e $FIRST ] && ok "stamp written" || bad "no stamp"
case $CASE in
intel-new)
	[ "$after" = installed ] && is_manual && ok "thermald installed, marked manual" || bad "thermald not installed ($after)"
	[ ! -e $REC ] && ok "no problem kept" || bad "a problem is kept: $(key)"
	apt-get -qq remove -y thermald >/dev/null 2>&1; apt-get -qq purge -y thermald >/dev/null 2>&1
	"$S" first; [ "$(status)" != installed ] && ok "second run does nothing (stamp): the person's later removal stays" || bad "second run installed it again" ;;
intel-there) [ "$after" = installed ] && ok "thermald left as it was" || bad "thermald changed ($after)" ;;
intel-removed) [ "$after" = config-files ] && ok "removed before, configuration kept: not installed again" || bad "installed again ($after)" ;;
other) [ "$after" = "$before" ] && [ "$after" != installed ] && ok "another CPU: nothing installed" || bad "installed on another CPU" ;;
intel-metered)
	[ "$after" != installed ] && ok "metered: nothing downloaded" || bad "downloaded on a metered connection"
	[ "$(key)" = 'LOCAL216 [["/usr/lib/sparky-stereo-hardware/thermald-manual", "install"]]' ] && ok "LOCAL216 kept with its Repair" || bad "problem: $(key)"
	sparky-stereo-problems list 2>&1 | sed 's/^/list: /'
	"$S" install >/dev/null 2>&1; echo "repair exit $?"
	[ "$(status)" = installed ] && ok "the Repair installs it" || bad "the Repair did not install it"
	[ ! -e $REC ] && ok "the Repair clears the problem" || bad "problem still kept: $(key)" ;;
intel-offline)
	[ "$after" != installed ] && ok "the download failed: nothing installed" || bad "installed although offline"
	[ "$(key)" = 'LOCAL215 [["/usr/lib/sparky-stereo-hardware/thermald-manual", "install"]]' ] && ok "LOCAL215 kept with its Repair" || bad "problem: $(key)"
	sparky-stereo-problems list 2>&1 | sed 's/^/list: /' | head -8
	"$S" first; [ "$(status)" != installed ] && ok "second run does nothing (stamp)" || bad "second run installed it"
	rm -f /etc/apt/apt.conf.d/99offline
	"$S" install >/dev/null 2>&1; echo "repair exit $?"
	[ "$(status)" = installed ] && ok "the Repair, with the network back, installs it" || bad "the Repair did not install it"
	[ ! -e $REC ] && ok "the Repair clears the problem" || bad "problem still kept: $(key)" ;;
esac
exit $failed
