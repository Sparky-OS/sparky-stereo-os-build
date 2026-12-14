#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/14
# Copyright 2026 under the GNU GPL3 License
# The Cooling page of System Settings for a computer an older Hardware Setup gave to CoolerControl, once per installed system (row 790).
# Container, root, no network: apt reads two file sources the runner mounts, the edition's published tree at /repo (signed, with its
# key /repo/sparky-stereo-repo.asc; the published sparky-stereo-hardware and its dependencies) and a flat folder of the packages under
# test at /stage (sparky-stereo-hardware, coolercontrold, coolercontrol, sparky-stereo-cooling: the successors); /old holds the earlier
# coolercontrold and coolercontrol the older Hardware Setup installed. The image has the layer's dependencies and sparky-stereo-problems.
# No systemd runs: the step is run as its unit runs it (cooling-page first), and the unit's enablement is read from the disk.
# CASE is one of:
#   upgrade        the published layer, the older service and upstream's window installed; the layer upgraded from /stage: the page
#                  arrives, the window stays (upgraded beside the service, its mark kept), no package removed, stamp; a second run
#                  does nothing, and a page removed after it stays removed
#   service-only   the older service without the window: the page arrives, the window is not brought in
#   no-service     no coolercontrold (CoolerControl does not drive this computer's cooling): nothing installed, stamp
#   there          the page already installed: left as it is, stamp
#   metered        a metered connection: nothing downloaded, LOCAL249 kept with its Repair; the Repair installs the page and clears it
#   offline        the packages cannot be fetched: LOCAL248 kept with the output and its Repair; once they can, the Repair installs it
#   docker run --rm --network none --ulimit core=1 -e CASE=upgrade -v TREE:/repo:ro -v DEBS:/stage:ro -v OLD:/old:ro \
#     -v TESTS:/t:ro IMAGE bash /t/cooling-page.sh
set -u
export DEBIAN_FRONTEND=noninteractive
failed=0
ok() { echo "PASS $CASE: $*"; }
bad() { echo "FAIL $CASE: $*"; failed=1; }
S=/usr/lib/sparky-stereo-hardware/cooling-page
FIRST=/var/lib/sparky-stereo-hardware/cooling-page-first
REC=/var/lib/sparky-stereo-problems/sparky-stereo-hardware_cooling-page.json
version() { dpkg-query -W -f='${db:Status-Status} ${Version}' "$1" 2>/dev/null | sed -n 's/^installed //p'; }
key() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["message"], json.dumps(d.get("repair")))' "$REC" 2>/dev/null; }
mark() { if [ -n "$(apt-mark showauto "$1" 2>/dev/null)" ]; then echo auto; else echo manual; fi; }
state() { echo "coolercontrold=$(version coolercontrold) coolercontrol=$(version coolercontrol) page=$(version sparky-stereo-cooling) layer=$(version sparky-stereo-hardware)"; }
# the two file sources; the stage gets its index here (a flat repository)
mkdir -p /run/stage-repo
cp /stage/*.deb /run/stage-repo/
(cd /run/stage-repo && dpkg-scanpackages --multiversion . /dev/null > Packages 2>/dev/null)
printf 'deb [signed-by=/repo/sparky-stereo-repo.asc] file:/repo mashtabba main\n' > /etc/apt/sources.list.d/edition.list
printf 'deb [trusted=yes] file:/run/stage-repo ./\n' > /etc/apt/sources.list.d/stage.list
# the packages under test above the published tree's pin of 1001 (the image's preferences.d/edition): the newest version of each wins
printf 'Package: sparky-stereo-hardware coolercontrold coolercontrol sparky-stereo-cooling\nPin: version *\nPin-Priority: 1002\n' > /etc/apt/preferences.d/zz-under-test
rm -f /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list.d/dmo.sources /etc/apt/sources.list
apt-get -q update > /run/apt-update.log 2>&1 || { tail /run/apt-update.log; bad "apt-get update"; exit 1; }
old() { dpkg -i "$@" > /run/dpkg-old.log 2>&1 || { tail /run/dpkg-old.log; bad "install the older packages"; exit 1; }
	for d in "$@"; do apt-mark manual "$(dpkg-deb -f "$d" Package)" > /dev/null; done; }
# the published layer, as a computer has it before the upgrade
apt-get -y -q install sparky-stereo-hardware=0.1.55+lc1 > /run/apt-published.log 2>&1 || { tail /run/apt-published.log; bad "install the published layer"; exit 1; }
case $CASE in
upgrade|metered|offline) old /old/coolercontrold_*_amd64.deb /old/coolercontrol_*_amd64.deb ;;
service-only) old /old/coolercontrold_*_amd64.deb ;;
there) old /old/coolercontrold_*_amd64.deb; apt-get -y -q install sparky-stereo-cooling > /dev/null 2>&1 ;;
esac
case $CASE in
metered) mkdir -p /usr/local/bin && printf '#!/bin/sh\necho "u 1"\n' > /usr/local/bin/busctl && chmod 755 /usr/local/bin/busctl ;;
esac
echo "before: $(state); window $( [ -n "$(version coolercontrol)" ] && mark coolercontrol)"
apt-get -y -q install sparky-stereo-hardware > /run/apt-upgrade.log 2>&1 || { tail /run/apt-upgrade.log; bad "upgrade the layer"; exit 1; }
grep -E '^(Unpacking|Removing) ' /run/apt-upgrade.log | sed 's/^/  dpkg: /'
# nothing below means anything unless the layer under test is the one installed now
[ "$(version sparky-stereo-hardware)" != 0.1.55+lc1 ] && [ -x "$S" ] && ok "the layer upgraded to $(version sparky-stereo-hardware)" || { bad "the layer was not upgraded ($(version sparky-stereo-hardware))"; exit 1; }
[ -L /etc/systemd/system/multi-user.target.wants/sparky-stereo-hardware-cooling-page.service ] && ok "the unit is enabled by the upgrade (multi-user.target wants it)" || bad "the unit is not enabled"
grep -q 'systemctl --no-block start sparky-stereo-hardware-cooling-page.service' /var/lib/dpkg/info/sparky-stereo-hardware.postinst && ok "the postinst starts it after the apt run" || bad "the postinst does not start it"
if [ "$CASE" = offline ]; then
	# the packages cannot be fetched: the stage source points to nothing until the Repair
	mv /run/stage-repo /run/stage-repo.away
fi
lines=$(wc -l < /var/log/dpkg.log)
"$S" first > /run/first.log 2>&1; code=$?
tail -n +"$((lines + 1))" /var/log/dpkg.log > /run/dpkg-step.log
echo "first exit $code: $(tail -1 /run/first.log)"
echo "after: $(state); stamp $([ -e $FIRST ] && echo yes || echo no); problem $(key || echo none)"
[ -e $FIRST ] && ok "stamp written" || bad "no stamp"
case $CASE in
upgrade)
	[ -n "$(version sparky-stereo-cooling)" ] && ok "the page arrived ($(version sparky-stereo-cooling))" || bad "no page"
	[ -n "$(version coolercontrol)" ] && ok "the window stays ($(version coolercontrol), $(mark coolercontrol))" || bad "the window left"
	[ "$(mark coolercontrol)" = manual ] && ok "the window keeps its mark" || bad "the window's mark changed"
	[ ! -e $REC ] && ok "no problem kept" || bad "a problem is kept: $(key)"
	grep -E ' (remove|purge) ' /run/dpkg-step.log && bad "the step removed a package" || ok "no package removed (dpkg's log of the step: $(grep -c ' upgrade ' /run/dpkg-step.log) upgraded, $(grep -c ' install ' /run/dpkg-step.log) installed)"
	apt-get -y -q remove sparky-stereo-cooling > /dev/null 2>&1
	"$S" first; [ -z "$(version sparky-stereo-cooling)" ] && ok "a second run does nothing: the page the person removed stays removed" || bad "the second run installed it again" ;;
service-only)
	[ -n "$(version sparky-stereo-cooling)" ] && ok "the page arrived" || bad "no page"
	[ -z "$(version coolercontrol)" ] && ok "the window is not brought in" || bad "the window was installed" ;;
no-service)
	[ -z "$(version sparky-stereo-cooling)$(version coolercontrold)" ] && ok "nothing installed" || bad "installed: $(state)" ;;
there)
	[ -n "$(version sparky-stereo-cooling)" ] && [ ! -e $REC ] && ok "the page left as it was" || bad "$(state) $(key)" ;;
metered)
	[ -z "$(version sparky-stereo-cooling)" ] && ok "metered: nothing downloaded" || bad "downloaded on a metered connection"
	[ "$(key)" = 'LOCAL249 [["/usr/lib/sparky-stereo-hardware/cooling-page", "install"]]' ] && ok "LOCAL249 kept with its Repair" || bad "problem: $(key)"
	sparky-stereo-problems list 2>&1 | grep -i cooling | sed 's/^/  list: /'
	"$S" install > /run/repair.log 2>&1; echo "repair exit $?"
	[ -n "$(version sparky-stereo-cooling)" ] && ok "the Repair installs it" || bad "the Repair did not install it"
	[ -n "$(version coolercontrol)" ] && ok "the window stays" || bad "the window left"
	[ ! -e $REC ] && ok "the Repair clears the problem" || bad "problem still kept: $(key)" ;;
offline)
	[ -z "$(version sparky-stereo-cooling)" ] && ok "nothing installed" || bad "installed although it could not be fetched"
	case "$(key)" in 'LOCAL248 [["/usr/lib/sparky-stereo-hardware/cooling-page", "install"]]') ok "LOCAL248 kept with its Repair" ;; *) bad "problem: $(key)" ;; esac
	sparky-stereo-problems list 2>&1 | grep -i -A2 cooling | sed 's/^/  list: /'
	mv /run/stage-repo.away /run/stage-repo
	"$S" install > /run/repair.log 2>&1; echo "repair exit $?"
	[ -n "$(version sparky-stereo-cooling)" ] && ok "once the packages can be fetched, the Repair installs it" || bad "the Repair did not install it"
	[ ! -e $REC ] && ok "the Repair clears the problem" || bad "problem still kept: $(key)" ;;
esac
dpkg --audit > /run/audit.log 2>&1 && [ ! -s /run/audit.log ] && ok "dpkg --audit clean" || bad "dpkg --audit: $(head -3 /run/audit.log)"
exit $failed
