#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The upgrade from the helper to the empty package, case by case, in a throwaway container with the edition's apt sources
# (the helper's own dependencies are installed from them), started with --cap-add LINUX_IMMUTABLE for the removals that fail.
# Usage: retire.sh OLD_DEB NEW_DEB [CASE...]       (the helper as published, the empty package; without CASE every case runs)
# CASE is one of the functions row_NAME below, by NAME.
# Each case installs the helper, writes files as the helper does (its own write-pin and sparky-stereo-problems) and as a
# person could, upgrades, and compares what is left and what was said. Exit 0 only when every case passes.
[ -f /.dockerenv ] || { echo "runs only inside a throwaway container" >&2; exit 2; }
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
OLD=$(realpath "$1") NEW=$(realpath "$2"); shift 2; ME=sparky-stereo-ffmpeg-fdk
PIN=/etc/apt/preferences.d/$ME STATE=/var/lib/$ME HOOK=/etc/apt/apt.conf.d/99$ME BASE='10:9.1-dmo1+stereo3d18+lc1'
bad=0
sh /run/https-only-apt.sh || exit 1    # tools/https-only-apt.sh, mounted: apt over HTTPS only
apt-get -y --error-on=any update >/dev/null || exit 1
apt-get -y --allow-downgrades install "$OLD" >/tmp/old.log 2>&1 || { tail -20 /tmp/old.log; exit 1; }

start() { # the helper installed, nothing of an earlier case left
	dpkg --purge $ME >/dev/null 2>&1; rm -rf /var/lib/sparky-stereo-ffmpeg-fdk /var/tmp/sparky-stereo-ffmpeg-fdk.* /tmp/elsewhere /tmp/shim
	rm -f "$PIN" "$HOOK"* /var/log/$ME.log /run/$ME.lock; sparky-stereo-problems clear --all $ME
	dpkg -i "$OLD" >/dev/null 2>&1 || { echo "the helper does not install"; exit 1; }
	mkdir -p $STATE/stage
}
state() { # what a finished local build leaves; the pin by the helper's own function
	printf "LOCAL_BASE='%s'\nLOCAL_VERSION='%s+fdk1'\nLOCAL_USER='p'\nLOCAL_PACKAGES='ffmpeg:amd64 libavcodec63:amd64 libavcodec63:i386'\nBUILT_AT='x'\n" "$BASE" "$BASE" >$STATE/installed
	echo 'accepted Sat, 26 Dec 2026 02:26:41 +0000 by p' >$STATE/consent; echo log >$STATE/last-build.log; echo log >/var/log/$ME.log; : >/run/$ME.lock
	: >"$STATE/stage/libavcodec63_10%3a9.1-dmo1+stereo3d18+lc1+fdk1_amd64.deb"
	bash -c '. /usr/lib/sparky-stereo-ffmpeg-fdk/common.sh; write_pin' || { echo "the helper's write_pin failed"; exit 1; }
}
# What a build leaves in its folder when it is killed: the names of a whole build of ffmpeg-dmo with the helper's profile.
folder() {
	local v=9.1-dmo1+stereo3d18+lc1 n
	mkdir -p "$1"/{home/.cache,tmp/lc-build-x,other,shim,lc/scratch,ffmpeg-dmo-9.1/debian,ffmpeg-dmo_9.1.orig.tar.xz.tmp-extract.aB3_x,relabel.k3_x9ab2/x/DEBIAN}
	echo mine >"$1/home/thesis.odt"; : >"$1/entry"; : >"$1/build.log"
	for n in 9.1.orig.tar.xz 9.1.orig.tar.xz.asc $v.dsc $v.debian.tar.xz ${v}+fdk1_amd64.buildinfo ${v}+fdk1_amd64.changes ${v}+fdk1_amd64.sparky-build.json; do : >"$1/ffmpeg-dmo_$n"; done
	for n in ffmpeg ffplay lib{avcodec63,avutil61,avformat63,avdevice63,avfilter12,swresample7,swscale10}; do : >"$1/${n}_${v}+fdk1_amd64.deb"; : >"$1/$n-dbgsym_${v}+fdk1_amd64.deb"; done
	for n in lib{avcodec,avutil,avformat,avdevice,avfilter,swresample,swscale}-dev lib{avcodec,avutil}-dev-lc-hr; do : >"$1/${n}_${v}+fdk1_amd64.deb"; done
}
upgrade() { dpkg -i "$NEW" >/tmp/up.log 2>&1; rc=$?; }
is() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; bad=1; fi; }
case_() { echo "== $*"; }
said() { grep -qF -- "$1" /tmp/up.log; }
kept() { # FILE [REASON]: a person's file, unchanged and named by its own path
	is "$1 kept" "[ \"\$(cat '$1' 2>/dev/null)\" = mine ]"
	is "$1 named by its own path${2:+, $2}" "grep -E '^$ME: left as it is' /tmp/up.log | grep -F '${2:-}' | grep -qF ': $1'"
}
lines() { grep "^$ME: " /tmp/up.log | sed 's/^/       /'; }

# Files of a person whose names look like the helper's: each kept and named.
row_pin_backup() {
	case_ "a person's pin.backup in the state folder"
	start; state; echo mine >$STATE/pin.backup; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'; kept $STATE/pin.backup
}
row_pin_other_text() {
	case_ "a pin.XXXXXX that holds other text, a link and a folder of such a name"
	start; state; echo mine >$STATE/pin.aB3xY9; mkdir $STATE/pin.folder; echo mine >$STATE/pin.folder/a; cp $PIN /tmp/pin; ln -s /tmp/pin $STATE/pin.linked; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'; kept $STATE/pin.aB3xY9; kept $STATE/pin.folder/a
	is "the link is kept and named" '[ -L $STATE/pin.linked ] && said ": $STATE/pin.linked"'
}
row_pin_own() {
	case_ "a temporary pin with the helper's text, and an empty one"
	start; state; cp $PIN $STATE/pin.aB3xY9; : >$STATE/pin.zZ0009; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "both are gone with the state, nothing named as left" '[ ! -e $STATE ] && ! said "left as it is"'
}
row_build_folder() {
	local d=/var/tmp/$ME.aB3xY9 f
	case_ "a person's packages and files at the top of a build folder"
	start; state; folder $d; mkdir $d/ffmpeg-dmo-notes "$d/two words"
	for f in my-own.deb mine.changes mine.buildinfo mine.sparky-build.json ffmpeg_10.0-1_amd64.deb ffmpeg-dmo_notes.txt relabel.notes .hidden ffmpeg-dmo-notes/a "two words/a"; do echo mine >"$d/$f"; done
	upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	for f in my-own.deb mine.changes mine.buildinfo mine.sparky-build.json ffmpeg_10.0-1_amd64.deb ffmpeg-dmo_notes.txt relabel.notes .hidden; do kept "$d/$f"; done
	is "the folders are kept and named" '[ "$(cat "$d/ffmpeg-dmo-notes/a" "$d/two words/a")" = "mine
mine" ] && said ": $d/ffmpeg-dmo-notes" && said ": $d/two words"'
	is "nothing the build made is left" '[ "$(ls -A "$d" | wc -l)" = 10 ]'
}
row_keep() {
	case_ "keep.txt in a build folder is named, and the folder stays because of it"
	start; state; folder /var/tmp/$ME.aB3xY9; echo mine >/var/tmp/$ME.aB3xY9/keep.txt; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'; kept /var/tmp/$ME.aB3xY9/keep.txt
	is "the folder is not called foreign" '! grep -E "not written by .*: /var/tmp/$ME.aB3xY9\$" /tmp/up.log'
	is "the folder is said to stay for what is in it" 'said "/var/tmp/$ME.aB3xY9 stays"'
	is "nothing else is in it" '[ "$(ls -A /var/tmp/$ME.aB3xY9)" = keep.txt ]'
	upgrade; is "installed once more: the file is still kept, the folder still named truly" '[ $rc = 0 ] && [ -f /var/tmp/$ME.aB3xY9/keep.txt ] && said "/var/tmp/$ME.aB3xY9" && ! said "not written by $ME: /var/tmp/$ME.aB3xY9"'
}
row_stage_link() {
	case_ "stage as a link to a folder that holds a +fdk1 package"
	start; state; rm -rf /var/lib/sparky-stereo-ffmpeg-fdk/stage; mkdir -p /tmp/elsewhere; echo mine >/tmp/elsewhere/ffmpeg_9.1-dmo1+stereo3d18+lc1+fdk1_amd64.deb; ln -s /tmp/elsewhere $STATE/stage; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the package behind the link is untouched" '[ "$(cat /tmp/elsewhere/ffmpeg_9.1-dmo1+stereo3d18+lc1+fdk1_amd64.deb 2>/dev/null)" = mine ]'
	is "the link is kept and named" '[ -L $STATE/stage ] && said ": $STATE/stage"'
}
row_stage_foreign() {
	case_ "in stage: a package that is not one of the source's, though its name ends in +fdk1"
	start; state; echo mine >$STATE/stage/mine+fdk1.deb; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'; kept $STATE/stage/mine+fdk1.deb
}
row_no_python3() {
	case_ "python3 is absent and the engine keeps the record of a cleanup that did not end"
	start; state
	sparky-stereo-problems keep --machine --details '{"data": {"packages": ["nasm", "libfdk-aac-dev"]}}' $ME cleanup LOCAL73 a b nasm >/dev/null 2>&1
	mv /usr/bin/python3 /usr/bin/python3.away; upgrade; sparky-stereo-problems list --json $ME >/tmp/list; mv /usr/bin/python3.away /usr/bin/python3; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the record is still kept" 'sparky-stereo-problems list --json $ME | grep -q nasm'
	is "the line says it could not be read, how to read it and how to clear it" 'said "could not be read" && said "sparky-stereo-problems list --json $ME" && said "sparky-stereo-problems clear --all $ME"'
	is "the command the line gives shows the tools, without python3 too" 'grep -q "\"packages\".*libfdk-aac-dev" /tmp/list'
	sparky-stereo-problems clear --all $ME
}
row_no_python3_other() {
	case_ "python3 is absent and the engine keeps only the record of a failed build"
	start; state; sparky-stereo-problems keep --machine $ME build LOCAL79 >/dev/null 2>&1
	is "the engine keeps the record before the upgrade" 'sparky-stereo-problems list --json $ME | grep -q build'
	mv /usr/bin/python3 /usr/bin/python3.away; upgrade; mv /usr/bin/python3.away /usr/bin/python3; lines
	is "the upgrade ends 0 and the record is gone" '[ $rc = 0 ] && [ "$(sparky-stereo-problems list --json $ME)" = "[]" ]'
}
row_damaged_record() {
	local f
	case_ "the engine has a record it cannot read"
	start; state; sparky-stereo-problems keep --machine $ME cleanup LOCAL73 a b nasm >/dev/null 2>&1
	f=$(sparky-stereo-problems list --json $ME | python3 -c 'import json, sys; print(json.load(sys.stdin)[0]["file"])'); echo damaged >"$f"; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the record is untouched, and the line says it cannot be read" "[ \"\$(cat '$f' 2>/dev/null)\" = damaged ] && said 'cannot be read (its file is damaged)' && said \"sparky-stereo-problems list --json $ME\""
	is "the command the line gives shows the file" "sparky-stereo-problems list --json $ME | grep -qF '$f'"
	is "the line names the file" "grep '^$ME: ' /tmp/up.log | grep -qF '$f'"
	is "it says that the program the kept advice names is gone" 'said "that program is gone"'
	rm -f "$f"; start; state; echo damaged >"$f"; mv /usr/bin/python3 /usr/bin/python3.away; upgrade; mv /usr/bin/python3.away /usr/bin/python3
	is "without python3 the same lines" "[ \$rc = 0 ] && [ -f '$f' ] && grep '^$ME: ' /tmp/up.log | grep -qF 'The damaged file: $f.' && said 'that program is gone'"
	is "the command it gives removes the file" "sh -c \"\$(grep -o 'rm /var/lib/sparky-stereo-problems/[^ ]*' /tmp/up.log)\" && [ ! -e '$f' ]"
	rm -f "$f"
}
row_failed_removal() {
	case_ "a removal that fails names the file that failed"
	start; state; folder /var/tmp/$ME.aB3xY9; mkdir /tmp/shim
	printf '#!/bin/sh\ncase "$*" in *"/%s.log"* | *./build.log*) echo "rm: refused: $*" >&2; exit 1 ;; esac\nexec /usr/bin/rm "$@"\n' $ME >/tmp/shim/rm; chmod 755 /tmp/shim/rm
	PATH=/tmp/shim:$PATH upgrade; lines
	is "the upgrade ends other than 0" '[ $rc != 0 ]'
	is "the log is named" 'grep -qE "could not remove /var/log/$ME.log\$" /tmp/up.log'
	is "the file in the build folder is named" 'grep -qE "could not remove /var/tmp/$ME.aB3xY9/build.log\$" /tmp/up.log'
	dpkg --configure $ME >/tmp/up.log 2>&1; rc=$?; lines
	is "with the cause gone dpkg --configure ends 0 and nothing is left" '[ $rc = 0 ] && ! ls -d /var/log/$ME.log /var/tmp/$ME.* 2>/dev/null | grep .'
}

# The helper's fixed names: each goes only as the plain file the helper wrote there.
row_consent_folder() {
	case_ "a folder called consent"
	start; state; rm $STATE/consent; mkdir $STATE/consent; echo mine >$STATE/consent/x.txt; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the folder is named" 'said ": $STATE/consent"'; kept $STATE/consent/x.txt
	is "the helper's other files are gone" '[ "$(ls -A $STATE)" = consent ]'
	upgrade; is "installed once more: the same end" '[ $rc = 0 ] && [ -f $STATE/consent/x.txt ]'
}
row_last_failure_folder() {
	case_ "an empty folder called last-failure"
	start; state; mkdir $STATE/last-failure; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the folder is kept and named once" '[ -d $STATE/last-failure ] && [ "$(grep -cF ": $STATE/last-failure" /tmp/up.log)" = 1 ]'
}
row_installed_link() {
	case_ "installed as a link to a person's file"
	start; state; mv $STATE/installed /tmp/elsewhere; cp /tmp/elsewhere /tmp/same; ln -s /tmp/elsewhere $STATE/installed; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the link is kept and named, the file behind it untouched" '[ -L $STATE/installed ] && said ": $STATE/installed" && cmp /tmp/elsewhere /tmp/same'
}
row_last_failure_link() {
	case_ "last-failure as a link that leads nowhere"
	start; state; ln -s /tmp/nowhere $STATE/last-failure; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the link is kept and named" '[ -L $STATE/last-failure ] && said ": $STATE/last-failure"'
}
row_log_folder() {
	case_ "a folder at the log's path, and one at the lock's"
	start; state; rm /var/log/$ME.log /run/$ME.lock; mkdir /var/log/$ME.log /run/$ME.lock; echo mine >/var/log/$ME.log/x.txt; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the log's folder is kept and named" '[ "$(cat /var/log/$ME.log/x.txt)" = mine ] && said ": /var/log/$ME.log"'
	is "the lock's folder is kept and named" '[ -d /run/$ME.lock ] && said ": /run/$ME.lock"'
	is "the state is gone" '[ ! -e $STATE ]'
	rm -r /var/log/sparky-stereo-ffmpeg-fdk.log /run/sparky-stereo-ffmpeg-fdk.lock
}
row_other_text() {
	local f
	case_ "a person's own words in the files whose form the helper's source gives"
	start; state; for f in installed consent last-failure last-cleanup-error cleanup-packages; do echo 'My own words.' >$STATE/$f; done; echo 'My own words.' >/run/$ME.lock; upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	for f in $STATE/{installed,consent,last-failure,last-cleanup-error,cleanup-packages} /run/$ME.lock; do
		is "$f kept, unchanged and named" "[ \"\$(cat $f 2>/dev/null)\" = 'My own words.' ] && said ': $f'"
	done
	start; state; echo '# my note' >>$STATE/installed; echo '# my note' >>$STATE/consent; upgrade
	is "the helper's text with a line of the person's added is kept and named too" '[ $rc = 0 ] && grep -q "my note" $STATE/installed && grep -q "my note" $STATE/consent && said ": $STATE/installed" && said ": $STATE/consent"'
}
row_own_text() {
	case_ "the files earlier versions of the helper wrote, in their own form, and empty ones"
	start; state; echo "$BASE" >$STATE/last-failure; printf 'libfdk-aac-dev\nlibstdc++-15-dev\nnasm\n' >$STATE/cleanup-packages
	echo "FFmpeg dependency cleanup failed (apt-get purge). Build tools may remain. See /var/log/$ME.log and review $STATE/cleanup-packages before removing packages." >$STATE/last-cleanup-error
	upgrade; lines
	is "the upgrade ends 0 and nothing of them is left or named as left" '[ $rc = 0 ] && [ ! -e $STATE ] && ! said "left as it is"'
	is "no tool of the script complains" '! grep -E "awk|perl|grep:|find:" /tmp/up.log'
	is "the two logs, free text, go with a line each" 'said "$STATE/last-build.log" && said "/var/log/$ME.log" && [ ! -e /var/log/$ME.log ]'
	start; state; for f in installed consent last-failure last-cleanup-error cleanup-packages last-build.log; do : >$STATE/$f; done; upgrade
	is "empty ones go too" '[ $rc = 0 ] && [ ! -e $STATE ] && ! said "left as it is"'
}
row_mark() {
	local d=/var/tmp/$ME.aB3xY9 f
	case_ "packages whose version goes on after +fdk and its figures"
	start; state; folder $d
	for f in ffmpeg_10.0+fdk1-mine_amd64.deb ffmpeg_1+fdk2.old_backup.deb ffmpeg_10.0+fdk_amd64.deb ffmpeg_10.0+fdk1_my_copy.deb; do echo mine >"$d/$f"; echo mine >"$STATE/stage/$f"; done
	upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	for f in ffmpeg_10.0+fdk1-mine_amd64.deb ffmpeg_1+fdk2.old_backup.deb ffmpeg_10.0+fdk_amd64.deb ffmpeg_10.0+fdk1_my_copy.deb; do kept "$d/$f"; kept "$STATE/stage/$f"; done
	is "nothing the build made is left" '[ "$(ls -A "$d" "$STATE/stage" | grep -c fdk1_amd64)" = 0 ]'
}
row_newline() {
	local d=/var/tmp/$ME.aB3xY9 nl='
' f
	case_ "names with a newline, a tab and an escape character"
	start; state; folder $d
	f="two${nl}lines"; echo mine >"$STATE/$f"; echo mine >"$d/$f"; echo mine >"/var/tmp/$ME.$f"; echo mine >"$STATE/$(printf 'a\tb\033c')"; echo mine >"$STATE/a\\b ï"
	upgrade; lines
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the files are kept" '[ -f "$STATE/$f" ] && [ -f "$d/$f" ] && [ -f "/var/tmp/$ME.$f" ]'
	is "each name is on one line, the character escaped" 'grep -qxF "$ME: left as it is, not written by $ME: $STATE/two\\012lines" /tmp/up.log && said ": $d/two\\012lines" && said ": /var/tmp/$ME.two\\012lines" && said ": $STATE/a\\011b\\033c"'
	is "no line begins with the second half of a name" '! grep -q "^lines" /tmp/up.log'
	is "a name without such a character is printed as it is" 'said ": $STATE/a\\b ï"'
	rm -f "/var/tmp/sparky-stereo-ffmpeg-fdk.$f"
}
row_whole_folder() {
	local d=/var/tmp/$ME.aB3xY9
	case_ "a build folder that goes whole"
	start; state; folder $d; upgrade; lines
	is "the upgrade ends 0 and the folder is gone" '[ $rc = 0 ] && [ ! -e $d ]'
	is "one line names it as a stopped build's folder that is removed" '[ "$(grep "^$ME: " /tmp/up.log | grep -F "stopped build" | grep "removed" | grep -cF "$d")" = 1 ]'
}
row_immutable() {
	case_ "a removal the file system refuses (immutable files) is said, fails the package, and goes through once the cause is gone"
	start; state; folder /var/tmp/$ME.aB3xY9
	chattr +i $STATE/last-build.log /var/log/$ME.log /var/tmp/$ME.aB3xY9/build.log || { echo "  FAIL chattr +i does not work here: start the container with --cap-add LINUX_IMMUTABLE"; bad=1; }
	upgrade; lines
	is "the upgrade ends other than 0" '[ $rc != 0 ]'
	for f in $STATE/last-build.log /var/log/$ME.log /var/tmp/$ME.aB3xY9/build.log; do is "$f is named" "grep -qE 'could not remove $f\$' /tmp/up.log"; done
	is "the rest of the state is gone" '[ "$(ls -A $STATE)" = last-build.log ]'
	chattr -i $STATE/last-build.log /var/log/$ME.log /var/tmp/$ME.aB3xY9/build.log
	dpkg --configure $ME >/tmp/up.log 2>&1; rc=$?; lines
	is "with the cause gone dpkg --configure ends 0 and nothing is left" '[ $rc = 0 ] && ! ls -d $STATE /var/log/$ME.log /var/tmp/$ME.* 2>/dev/null | grep .'
}

if [ $# -gt 0 ]; then
	for c; do "row_$c"; done
	[ $bad = 0 ] && echo "retire: passes: $*" || echo "retire: FAILED: $*"
	exit $bad
fi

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
is "a file in a build folder kept and named" '[ "$(cat /var/tmp/$ME.aB3xY9/keep.txt)" = mine ] && said ": /var/tmp/$ME.aB3xY9/keep.txt" && [ "$(ls /var/tmp/$ME.aB3xY9)" = keep.txt ]'
is "a folder that is no build folder kept and named" '[ -f /var/tmp/$ME.notes1/a ] && said ": /var/tmp/$ME.notes1"'
is "a file beside them kept and named" '[ -f /var/tmp/$ME.txt ] && said ": /var/tmp/$ME.txt"'
is "the helper's own files are gone" '! ls $STATE/installed $STATE/consent $STATE/stage/*fdk1* $PIN 2>/dev/null | grep .'

for edit in 's/1002/1003/' '3s/$/ mpv/;$a # mine' '4s/version .*/version 10:*/'; do
	case_ "a pin the person edited ($edit) stays, and the consequence is said"
	start; state; sed -i "$edit" $PIN; cp $PIN /tmp/pin; upgrade
	is "the upgrade ends 0" '[ $rc = 0 ]'
	is "the pin is the person's, byte for byte" 'cmp -s $PIN /tmp/pin'
	is "named, with what it does" 'said "left as it is, not the text $ME wrote: $PIN" && said "apt does not install the edition"'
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

case_ "installed on a computer that never had the helper"
start; dpkg --purge $ME >/dev/null 2>&1; rm -rf /var/lib/sparky-stereo-ffmpeg-fdk; upgrade
is "the installation ends 0 and says nothing of its own" '[ $rc = 0 ] && ! grep -q "^$ME: " /tmp/up.log'
is "dpkg --audit is empty" '[ -z "$(dpkg --audit)" ]'
for c in pin_backup pin_other_text pin_own build_folder keep stage_link stage_foreign no_python3 no_python3_other damaged_record failed_removal \
	consent_folder last_failure_folder installed_link last_failure_link log_folder other_text own_text mark newline whole_folder immutable; do "row_$c"; done
[ $bad = 0 ] && echo "retire: every case passes" || { echo "retire: FAILED"; exit 1; }
