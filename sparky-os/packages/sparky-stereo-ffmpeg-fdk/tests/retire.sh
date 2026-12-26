#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The upgrade from the helper to the empty package, case by case, in a throwaway container with the edition's apt sources
# (the helper's own dependencies are installed from them).
# Usage: retire.sh OLD_DEB NEW_DEB       (the helper as published, the empty package)
# Each case installs the helper, writes files as the helper does (its own write-pin and sparky-stereo-problems) and as a
# person could, upgrades, and compares what is left and what was said. Exit 0 only when every case passes.
[ -f /.dockerenv ] || { echo "runs only inside a throwaway container" >&2; exit 2; }
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
OLD=$(realpath "$1") NEW=$(realpath "$2") ME=sparky-stereo-ffmpeg-fdk
PIN=/etc/apt/preferences.d/$ME STATE=/var/lib/$ME HOOK=/etc/apt/apt.conf.d/99$ME BASE='10:9.1-dmo1+stereo3d18+lc1'
bad=0
sh /run/https-only-apt.sh || exit 1    # tools/https-only-apt.sh, mounted: apt over HTTPS only
apt-get -y --error-on=any update >/dev/null || exit 1
apt-get -y --allow-downgrades install "$OLD" >/tmp/old.log 2>&1 || { tail -20 /tmp/old.log; exit 1; }

start() { # the helper installed, nothing of an earlier case left
	dpkg --purge $ME >/dev/null 2>&1; rm -rf /var/lib/sparky-stereo-ffmpeg-fdk /var/tmp/sparky-stereo-ffmpeg-fdk.* /tmp/elsewhere
	rm -f "$PIN" "$HOOK"* /var/log/$ME.log /run/$ME.lock; sparky-stereo-problems clear --all $ME
	dpkg -i "$OLD" >/dev/null 2>&1 || { echo "the helper does not install"; exit 1; }
	mkdir -p $STATE/stage
}
state() { # what a finished local build leaves; the pin by the helper's own function
	printf "LOCAL_BASE='%s'\nLOCAL_VERSION='%s+fdk1'\nLOCAL_USER='p'\nLOCAL_PACKAGES='ffmpeg:amd64 libavcodec63:amd64 libavcodec63:i386'\nBUILT_AT='x'\n" "$BASE" "$BASE" >$STATE/installed
	echo accepted >$STATE/consent; echo log >$STATE/last-build.log; echo log >/var/log/$ME.log; : >/run/$ME.lock
	: >"$STATE/stage/libavcodec63_10%3a9.1-dmo1+stereo3d18+lc1+fdk1_amd64.deb"
	bash -c '. /usr/lib/sparky-stereo-ffmpeg-fdk/common.sh; write_pin' || { echo "the helper's write_pin failed"; exit 1; }
}
folder() { mkdir -p "$1"/{home,tmp,other,shim,lc/scratch,ffmpeg-dmo-9.1/debian}; : >"$1/entry"; : >"$1/build.log"; : >"$1/ffmpeg-dmo_9.1.orig.tar.xz"; : >"$1/x.deb"; }
upgrade() { dpkg -i "$NEW" >/tmp/up.log 2>&1; rc=$?; }
is() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; bad=1; fi; }
case_() { echo "== $*"; }
said() { grep -qF -- "$1" /tmp/up.log; }

case_ "a finished local build: everything of the helper goes"
start; state; folder /var/tmp/$ME.aB3xY9; upgrade
is "the upgrade ends 0" '[ $rc = 0 ]'
is "pin, hook, state, log, lock and build folder are gone" '! ls -d $PIN $HOOK* $STATE /var/log/$ME.log /run/$ME.lock /var/tmp/$ME.* 2>/dev/null | grep .'
is "the person is told what the next full-upgrade does" 'said "the next full-upgrade installs"'
is "nothing is named as left" '! said "left as it is"'
is "the package holds no program" '! dpkg -L $ME | grep -vE "^/(\.|usr|usr/share|usr/share/(doc|dpkg-stereo).*)$"'
is "a removal and a purge leave nothing" 'dpkg --purge $ME >/dev/null 2>&1 && ! dpkg -s $ME >/dev/null 2>&1'

case_ "the person's own files in the helper's places stay and are named"
start; state; folder /var/tmp/$ME.aB3xY9; echo mine >$STATE/notes.txt; echo mine >$STATE/stage/mine.deb; echo mine >/var/tmp/$ME.aB3xY9/keep.txt
mkdir /var/tmp/$ME.notes1; echo mine >/var/tmp/$ME.notes1/a; echo mine >/var/tmp/$ME.txt; upgrade
is "the upgrade ends 0" '[ $rc = 0 ]'
for f in $STATE/notes.txt $STATE/stage/mine.deb; do is "$f kept and named" "[ \"\$(cat $f)\" = mine ] && said 'left as it is, not written by $ME: $f'"; done
is "a file in a build folder kept, the folder named" '[ "$(cat /var/tmp/$ME.aB3xY9/keep.txt)" = mine ] && said ": /var/tmp/$ME.aB3xY9" && [ "$(ls /var/tmp/$ME.aB3xY9)" = keep.txt ]'
is "a folder that is no build folder kept and named" '[ -f /var/tmp/$ME.notes1/a ] && said ": /var/tmp/$ME.notes1"'
is "a file beside them kept and named" '[ -f /var/tmp/$ME.txt ] && said ": /var/tmp/$ME.txt"'
is "the helper's own files are gone" '! ls $STATE/installed $STATE/consent $STATE/stage/*fdk1* $PIN 2>/dev/null | grep .'

for edit in 's/1002/1003/' '3s/$/ mpv/;$a # mine' '4s/version .*/version 10:*/'; do
	case_ "a pin the person edited ($edit) stays, and the consequence is said"
	start; state; sed -i "$edit" $PIN; cp $PIN /tmp/pin; upgrade
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the pin is the person's, byte for byte" 'cmp -s $PIN /tmp/pin'
	is "named, with what it does" 'said "left as it is, not written by $ME: $PIN" && said "apt does not install the edition"'
	rm -f $PIN
done

case_ "an edited apt hook is kept beside, unread by apt"
start; state; echo '// mine' >>$HOOK; upgrade
is "the upgrade ends 0" '[ $rc = 0 ]'
is "only the .dpkg-bak copy is there" '[ "$(ls $HOOK*)" = "$HOOK.dpkg-bak" ]'
is "apt reads no hook of the helper" '! apt-config dump 2>&1 | grep -i "ffmpeg-fdk"'

case_ "links in the world-writable folder and in place of the state lead nowhere"
start; state; mkdir -p /tmp/elsewhere/{home,tmp,other}; echo mine >/tmp/elsewhere/home/f; ln -s /tmp/elsewhere /var/tmp/$ME.aB3xY9
rm -rf /var/lib/sparky-stereo-ffmpeg-fdk; ln -s /tmp/elsewhere $STATE; : >/tmp/elsewhere/installed; upgrade
is "the upgrade ends 0" '[ $rc = 0 ]'
is "what the links lead to is untouched" '[ "$(cat /tmp/elsewhere/home/f)" = mine ] && [ -e /tmp/elsewhere/installed ]'
is "both links are named" 'said ": /var/tmp/$ME.aB3xY9" && said ": $STATE"'

case_ "a cleanup the helper could not finish: its build tools are named, the records go"
start; state
sparky-stereo-problems keep --machine --details '{"data": {"packages": ["nasm", "libfdk-aac-dev"]}}' $ME cleanup LOCAL73 a b nasm >/dev/null 2>&1
is "the engine keeps the record before the upgrade" 'sparky-stereo-problems list --json $ME | grep -q nasm'
upgrade
is "the upgrade ends 0" '[ $rc = 0 ]'
is "the tools are named with the command" 'said "apt-mark auto nasm libfdk-aac-dev && apt autoremove"'
is "no record is left" '[ "$(sparky-stereo-problems list --json $ME)" = "[]" ]'

case_ "a build that is running stops the upgrade, the helper stays; after it the upgrade goes through"
start; state; flock /run/$ME.lock sleep 75 & sleep 1; upgrade
is "the upgrade ends other than 0 and says why" '[ $rc != 0 ] && said "is being built on this computer now"'
is "the helper is still installed, with its pin" '[ "$(dpkg-query -W -f "\${db:Status-Abbrev}\${Version}" $ME)" = "ii $(dpkg-deb -f "$OLD" Version)" ] && [ -f $PIN ] && [ -f $HOOK ]'
wait; upgrade
is "then the upgrade ends 0 and the pin is gone" '[ $rc = 0 ] && [ ! -e $PIN ]'

case_ "a removal that fails is said and fails the package, and goes through once the cause is gone"
start; state; mkdir -p /tmp/ro; rm -f $PIN.x; mkdir $STATE/last-failure; upgrade
is "the upgrade ends other than 0 and names the file" '[ $rc != 0 ] && said "could not remove $STATE/last-failure"'
rmdir $STATE/last-failure; dpkg --configure $ME >/tmp/up.log 2>&1; rc=$?
is "dpkg --configure then ends 0 with nothing left" '[ $rc = 0 ] && [ ! -e $STATE ]'

case_ "installed on a computer that never had the helper"
start; dpkg --purge $ME >/dev/null 2>&1; rm -rf /var/lib/sparky-stereo-ffmpeg-fdk; upgrade
is "the installation ends 0 and says nothing of its own" '[ $rc = 0 ] && ! grep -q "^$ME: " /tmp/up.log'
is "dpkg --audit is empty" '[ -z "$(dpkg --audit)" ]'
[ $bad = 0 ] && echo "retire: every case passes" || { echo "retire: FAILED"; exit 1; }
