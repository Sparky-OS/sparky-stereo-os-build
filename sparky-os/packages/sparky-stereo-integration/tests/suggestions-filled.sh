#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/09
# Copyright 2026 under the GNU GPL3 License
# The problem "suggestions" ends when an apt update fills command-not-found's index (row 667). Container, root, the
# edition's published repository as an apt source with command-not-found, apt-file and sparky-stereo-integration installed
# from it, network for Debian's Contents; the package under test at /t/pkg.deb.
#   docker run --rm --ulimit core=1 -v DEB:/t/pkg.deb:ro IMAGE bash /t/suggestions-filled.sh
set -u
export DEBIAN_FRONTEND=noninteractive
failed=0
ok() { echo "PASS $*"; }
bad() { echo "FAIL $*"; failed=1; }
DB=/var/lib/command-not-found/commands.db
REC=/var/lib/sparky-stereo-problems/sparky-stereo-integration_suggestions.json
OTHER=/var/lib/sparky-stereo-problems/sparky-stereo-integration_catalogue.json
kept() { [ -e "$REC" ]; }
echo "== the index emptied as the image build leaves it before cnf-update-db: no Contents lists, no index"
rm -f /var/lib/apt/lists/*Contents* "$DB"
dpkg -i /t/pkg.deb >/dev/null 2>&1 || { bad "dpkg -i failed"; exit 1; }
echo "installed: $(dpkg-query -W -f='${Version}' sparky-stereo-integration)"
kept && ok "configured with an empty index: the problem is kept (as the postinst keeps it)" || bad "no problem kept with an empty index"
sparky-stereo-problems keep --machine sparky-stereo-integration catalogue LOCAL12 /x reason y >/dev/null 2>&1
[ -e "$OTHER" ] && echo "control: another problem of the package kept (catalogue)"
echo "== the hook with the index still empty"
[ -x /usr/lib/sparky-stereo/integration-suggestions ] && /usr/lib/sparky-stereo/integration-suggestions
echo "hook exit $?"
kept && ok "index still empty: the problem stays, with its Repair" || bad "cleared although the index is empty"
echo "== apt-get update: apt-file's Contents targets, command-not-found's hook, then this package's"
apt-get update 2>&1 | grep -v "Signature verification" | tail -2
ls -l "$DB"
[ -s "$DB" ] && ok "the update filled the index" || bad "the index is still empty (rig)"
kept && bad "the index is full and the problem is still kept: $(sparky-stereo-problems list 2>&1 | head -3 | tr '\n' ' ')" || ok "the index is full: the problem is over"
[ -e "$OTHER" ] && ok "the package's other problem (catalogue) is untouched" || bad "another problem was cleared"
grep -h 'integration-suggestions' /etc/apt/apt.conf.d/* >/dev/null 2>&1 && ok "the hook is in apt's configuration" || bad "no hook in apt's configuration"
apt-config dump | grep -A0 'APT::Update::Post-Invoke-Success' | sed 's/^/apt-config: /'
exit $failed
