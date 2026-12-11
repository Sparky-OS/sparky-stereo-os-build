#!/bin/bash
# Queue row 705: one row of the proof, inside a fresh container of the old-state image (prepare.sh), started by run.sh.
# The package under test is the .deb in /new (the new build: every row passes; the published one: the rows that need
# the migration fail). The last pipeline's status is never the verdict: every check counts in FAIL, the exit status is FAIL != 0.
set -u
ROW=$1
FAIL=0
ok() { echo "PASS $*"; }
bad() { echo "FAIL $*"; FAIL=$((FAIL + 1)); }
eq() { if [ "$2" = "$3" ]; then ok "$1 [$2]"; else bad "$1: got [$2], expected [$3]"; fi; }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
fails() { local d=$1; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }
here() { if [ -e "$1" ]; then echo present; else echo absent; fi; }
sh /run/https-only-apt.sh >/dev/null
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
apt_get() { apt-get -q -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"; }
S=/etc/apt/sources.list
D=/etc/apt/sources.list.d/debian.sources
B=/var/backups/sparky-stereo-apt
P=/var/lib/sparky-stereo-problems
NEWDEB=$(printf '%s\n' /new/sparky-stereo-apt_*_all.deb | head -n1)
NEWV=$(dpkg-deb -f "$NEWDEB" Version)
HELPER=/usr/lib/sparky-stereo-apt/debian-source
BOOT='deb https://deb.debian.org/debian testing main contrib non-free non-free-firmware'
# the pack step's file of 2026-11-17 (ORDER 660), written here as pack.sh wrote it, not by the package under test
PACK=$'Types: deb\nURIs: https://deb.debian.org/debian\nSuites: testing\nComponents: main contrib non-free non-free-firmware\nSigned-By: /usr/share/keyrings/debian-archive-keyring.pgp'
md5() { if [ -e "$1" ]; then md5sum <"$1" | cut -c1-32; else echo absent; fi; }
# apt's notice is printed on a terminal and without -q only (measured with apt 3.3.7): apt-get update under a pseudo-terminal
notice() { script -qec 'apt-get update' /dev/null 2>&1 | tr -d '\r' >/tmp/notice.log; grep -c "Some sources can be modernized" /tmp/notice.log; }
# FAILPATH: a folder of failing tools put first in the PATH apt gives dpkg (apt sets it from DPkg::Path, not from its own PATH)
upgrade() { apt_get ${FAILPATH:+-o DPkg::Path=$FAILPATH:/usr/sbin:/usr/bin:/sbin:/bin} install -y --reinstall "$NEWDEB" >"$1" 2>&1; echo "apt-get exit $?" >>"$1"
	grep -E '^(sparky-stereo-apt|sparky-stereo-problems|apt-get exit)' "$1" | grep -v -F 'journal could not be reached' | sed 's/^/  said: /'; }
configured() { eq "$1: sparky-stereo-apt configured at the version under test" "$(dpkg-query -W -f='${db:Status-Status} ${Version}' sparky-stereo-apt)" "installed $NEWV"; }
backups() { find "$B" -path '*/etc/apt/sources.list' -type f 2>/dev/null | wc -l; }
readable() { check "$1: apt reads its sources (apt-get indextargets)" apt-get -q indextargets; }
lists() { ls /var/lib/apt/lists | grep -v -E '^(lock|partial|auxfiles)$' | sort; }
releases() { (cd /var/lib/apt/lists && sha256sum ./*InRelease | sort -k2); }
policy() { local p; for p in apt bash dpkg libc6 coreutils base-files sparky-apt ffmpeg vlc kwin-wayland; do printf '%s %s\n' "$p" "$(apt-cache policy "$p" | sed -n 's/^  Candidate: //p')"; done; }
said() { grep -c -F "$2" "$1"; }
echo "== $ROW: $(basename "$NEWDEB") over sparky-stereo-apt $(dpkg-query -W -f='${Version}' sparky-stereo-apt)"
case $ROW in
old-state)  # ROW the installed machine before the upgrade: the bootstrap's file, the notice, the parked deb-multimedia copy
	eq "old: /etc/apt/sources.list is the bootstrap's line" "$(cat "$S")" "$BOOT"
	eq "old: no debian.sources" "$(md5 "$D")" absent
	check "old: no package owns /etc/apt/sources.list" sh -c "! dpkg -S $S"
	eq "old: apt-get update on a terminal prints the notice" "$(notice)" 1
	check "old: sparky-stereo-deb-multimedia.sources.dpkg-dist is there (the image build's cause, reproduced)" test -f /etc/apt/sources.list.d/sparky-stereo-deb-multimedia.sources.dpkg-dist
	;;
upgrade)  # ROW the upgrade as a person meets it: the notice goes, the same indexes, the same candidates, one line said
	apt_get update >/tmp/u0.log 2>&1
	L0=$(lists); R0=$(releases); C0=$(policy); S0=$(md5 "$S")
	eq "before: the notice" "$(notice)" 1
	upgrade /tmp/up.log
	cat /tmp/up.log | grep -v -E '^(Get|Hit|Ign|Reading|Building|Selecting|Preparing|Unpacking|Setting up|Processing)' | tail -25
	configured upgrade
	eq "after: /etc/apt/sources.list is gone" "$(md5 "$S")" absent
	check "after: debian.sources is the file debian-source print gives" cmp -s "$D" <("$HELPER" print)
	eq "after: debian.sources is the pack step's file of new images, byte for byte" "$(cat "$D")" "$PACK"
	eq "after: debian.sources mode and owner" "$(stat -c '%a %U:%G' "$D")" "644 root:root"
	eq "after: one copy kept" "$(backups)" 1
	eq "after: the copy is the file as it was" "$(md5 "$(find "$B" -path '*/etc/apt/sources.list' | head -n1)")" "$S0"
	eq "after: the line said, once" "$(grep -c -F 'is now /etc/apt/sources.list.d/debian.sources, in the deb822 format' /tmp/up.log)" 1
	eq "after: the parked deb-multimedia copy removed, said" "$(grep -c -F 'sparky-stereo-deb-multimedia.sources.dpkg-dist was removed' /tmp/up.log)" 1
	eq "after: no .dpkg-dist left" "$(ls /etc/apt/sources.list.d | grep -c dpkg-dist)" 0
	eq "after: no notice kept" "$(ls "$P" 2>/dev/null | grep -c '^sparky-stereo-apt_sources-list')" 0
	eq "after: nothing apt would read was left in sources.list.d" "$(ls -A /etc/apt/sources.list.d | tr '\n' ' ')" "debian.sources sparky-stereo-deb-multimedia.sources sparky-stereo.sources sparky.sources "
	apt_get update >/tmp/u1.log 2>&1
	eq "after: apt-get update gives no error and no warning" "$(grep -c -E '^(E|W):' /tmp/u1.log)" 0
	eq "after: the same list files" "$(lists | md5sum | cut -c1-32)" "$(printf '%s\n' "$L0" | md5sum | cut -c1-32)"
	eq "after: the same InRelease files, byte for byte" "$(releases | md5sum | cut -c1-32)" "$(printf '%s\n' "$R0" | md5sum | cut -c1-32)"
	eq "after: the same candidates for ten packages" "$(policy | md5sum | cut -c1-32)" "$(printf '%s\n' "$C0" | md5sum | cut -c1-32)"
	policy
	eq "after: apt-get update on a terminal prints no notice" "$(notice)" 0
	;;
rerun)  # ROW the upgrade run again changes nothing
	upgrade /tmp/up1.log; D1=$(md5 "$D"); N1=$(backups)
	upgrade /tmp/up2.log
	configured rerun
	eq "rerun: debian.sources unchanged" "$(md5 "$D")" "$D1"
	eq "rerun: no new copy" "$(backups)" "$N1"
	eq "rerun: nothing said about sources" "$(grep -c -E 'debian.sources|sources.list' /tmp/up2.log)" 0
	;;
comments)  # ROW the bootstrap's line with comments and blank lines around it is the bootstrap's file: moved, the copy keeps them
	printf '# kept by the person\n\n%s   # same line\n\n' "$(echo "$BOOT" | sed 's/ /  /g')" >"$S"; S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured comments
	eq "comments: /etc/apt/sources.list is gone" "$(md5 "$S")" absent
	check "comments: debian.sources is the edition's" cmp -s "$D" <("$HELPER" print)
	eq "comments: the copy has the comments" "$(md5 "$(find "$B" -path '*/etc/apt/sources.list' | head -n1)")" "$S0"
	;;
http)  # ROW an image from before 2026-11-04 (http://): moved, written with https, the copy is the http file
	printf '%s\n' "${BOOT/https:/http:}" >"$S"; S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured http
	eq "http: /etc/apt/sources.list is gone" "$(md5 "$S")" absent
	check "http: debian.sources is the edition's (https)" cmp -s "$D" <("$HELPER" print)
	eq "http: one copy, the http file" "$(backups) $(md5 "$(find "$B" -path '*/etc/apt/sources.list' | head -n1)")" "1 $S0"
	eq "http: the http:// conversion found nothing more to change" "$(grep -c 'plain http:// sources changed to https://' /tmp/up.log)" 0
	;;
edited)  # ROW a file the person changed is left as it is and told once, with how to convert it
	printf '%s\ndeb-src https://deb.debian.org/debian testing main\n' "$BOOT" >"$S"; S0=$(md5 "$S")
	upgrade /tmp/up1.log
	configured edited
	eq "edited: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "edited: no debian.sources" "$(md5 "$D")" absent
	eq "edited: no copy" "$(backups)" 0
	check "edited: the notice is kept (sparky-stereo-problems)" test -f "$P/sparky-stereo-apt_sources-list-left.json"
	eq "edited: told in the upgrade's output, with the command" "$(grep -c -F 'run sudo apt modernize-sources and answer no' /tmp/up1.log)" 1
	K1=$(md5 "$P/sparky-stereo-apt_sources-list-left.json")
	upgrade /tmp/up2.log
	eq "edited: not told again at the next upgrade" "$(grep -c -F 'modernize-sources' /tmp/up2.log)" 0
	eq "edited: the kept notice is the same record" "$(md5 "$P/sparky-stereo-apt_sources-list-left.json")" "$K1"
	eq "edited: still unchanged" "$(md5 "$S")" "$S0"
	# the person converts it with apt's own tool: at the next upgrade the notice ends by itself
	apt -y modernize-sources >/tmp/mod.log 2>&1
	upgrade /tmp/up3.log
	eq "edited: converted by the person, the notice ends" "$(md5 "$P/sparky-stereo-apt_sources-list-left.json")" absent
	readable edited
	;;
new-image)  # ROW a new image (no sources.list, the pack step's debian.sources): nothing changes
	rm "$S"; printf '%s\n' "$PACK" >"$D"; D0=$(md5 "$D")
	upgrade /tmp/up.log
	configured new-image
	eq "new-image: debian.sources unchanged" "$(md5 "$D")" "$D0"
	eq "new-image: no sources.list" "$(md5 "$S")" absent
	eq "new-image: no copy" "$(backups)" 0
	eq "new-image: nothing said about sources" "$(grep -c -E 'debian.sources|sources.list ' /tmp/up.log)" 0
	eq "new-image: no notice" "$(notice)" 0
	;;
modernized)  # ROW a machine where the person ran apt modernize-sources (the iMac, 2026-11-18): nothing changes
	apt -y modernize-sources >/tmp/mod.log 2>&1
	check "modernized: apt wrote its debian.sources" grep -q '^# Modernized from /etc/apt/sources.list' "$D"
	D0=$(md5 "$D"); K0=$(md5 /etc/apt/sources.list.bak)
	upgrade /tmp/up.log
	configured modernized
	eq "modernized: apt's debian.sources unchanged" "$(md5 "$D")" "$D0"
	eq "modernized: sources.list.bak unchanged" "$(md5 /etc/apt/sources.list.bak)" "$K0"
	eq "modernized: no sources.list, no copy" "$(md5 "$S") $(backups)" "absent 0"
	eq "modernized: no notice kept" "$(ls "$P" 2>/dev/null | grep -c '^sparky-stereo-apt_sources-list')" 0
	;;
finish)  # ROW the bootstrap's file beside the edition's debian.sources (a run that stopped before the removal): the old file goes
	printf '%s\n' "$PACK" >"$D"; D0=$(md5 "$D"); S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured finish
	eq "finish: /etc/apt/sources.list is gone" "$(md5 "$S")" absent
	eq "finish: debian.sources unchanged" "$(md5 "$D")" "$D0"
	eq "finish: the copy is the file as it was" "$(md5 "$(find "$B" -path '*/etc/apt/sources.list' | head -n1)")" "$S0"
	eq "finish: no notice" "$(notice)" 0
	;;
both)  # ROW the bootstrap's file beside a debian.sources that is not the edition's: both left, told once, apt modernize-sources warned against
	printf '# Modernized from /etc/apt/sources.list\nTypes: deb\nURIs: https://deb.debian.org/debian/\nSuites: testing\nComponents: main contrib non-free non-free-firmware\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n' >"$D"
	D0=$(md5 "$D"); S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured both
	eq "both: both files unchanged" "$(md5 "$S") $(md5 "$D")" "$S0 $D0"
	check "both: the notice is kept" test -f "$P/sparky-stereo-apt_sources-list-left.json"
	eq "both: told not to run apt modernize-sources here" "$(grep -c -F 'Do not run apt modernize-sources here' /tmp/up.log)" 1
	;;
fail-copy)  # ROW the copy cannot be made: nothing changes, said and kept with a Repair; the Repair moves it once the cause is gone
	rm -rf "$B"; : >"$B"; S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured fail-copy
	eq "fail-copy: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "fail-copy: no debian.sources" "$(md5 "$D")" absent
	eq "fail-copy: nothing left in sources.list.d" "$(ls -A /etc/apt/sources.list.d | grep -c debian)" 0
	check "fail-copy: the failure is kept, with its Repair" grep -q 'debian-source' "$P/sparky-stereo-apt_sources-list-move.json"
	eq "fail-copy: said in the upgrade's output" "$(grep -c -F 'could not be moved to the deb822 format' /tmp/up.log)" 1
	readable fail-copy
	rm -f "$B"
	sparky-stereo-problems repair --machine sparky-stereo-apt sources-list-move >/tmp/repair.log 2>&1; cat /tmp/repair.log
	eq "fail-copy: after the Repair, moved" "$(md5 "$S") $(cmp -s "$D" <("$HELPER" print) && echo edition)" "absent edition"
	eq "fail-copy: after the Repair, the failure ends" "$(md5 "$P/sparky-stereo-apt_sources-list-move.json")" absent
	;;
fail-write)  # ROW the new file cannot be written: nothing changes, said and kept
	mkdir /etc/apt/sources.list.d/.debian.sources.sparky-stereo-apt~; S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured fail-write
	eq "fail-write: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "fail-write: no debian.sources, no copy" "$(md5 "$D") $(backups)" "absent 0"
	check "fail-write: the failure is kept" test -f "$P/sparky-stereo-apt_sources-list-move.json"
	readable fail-write
	;;
fail-rename)  # ROW the rename into place fails (mv answers an error, as on a read-only file system): nothing changes
	mkdir -p /tmp/fail && printf '#!/bin/sh\nfor a; do case $a in */debian.sources) echo "mv: cannot move to $a: Read-only file system" >&2; exit 1 ;; esac; done\nexec /usr/bin/mv "$@"\n' >/tmp/fail/mv && chmod 755 /tmp/fail/mv
	S0=$(md5 "$S")
	FAILPATH=/tmp/fail upgrade /tmp/up.log
	configured fail-rename
	eq "fail-rename: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "fail-rename: no debian.sources, no new file left, no copy" "$(md5 "$D") $(ls -A /etc/apt/sources.list.d | grep -c sparky-stereo-apt~) $(backups)" "absent 0 0"
	check "fail-rename: the failure is kept, naming the step" grep -q 'Read-only file system' "$P/sparky-stereo-apt_sources-list-move.json"
	readable fail-rename
	;;
fail-apt)  # ROW apt cannot read its sources with the new file (another file names Debian with another keyring): undone
	printf 'Types: deb\nURIs: https://deb.debian.org/debian\nSuites: testing\nComponents: contrib\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n' >/etc/apt/sources.list.d/extra.sources
	readable "fail-apt (before)"
	S0=$(md5 "$S")
	upgrade /tmp/up.log
	configured fail-apt
	eq "fail-apt: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "fail-apt: debian.sources taken away again, no copy" "$(md5 "$D") $(backups)" "absent 0"
	check "fail-apt: the failure is kept with apt's own words" grep -q 'Conflicting values set for option Signed-By' "$P/sparky-stereo-apt_sources-list-move.json"
	readable fail-apt
	;;
fail-remove)  # ROW the old file cannot be removed: the new file goes again, nothing changes
	mkdir -p /tmp/fail && printf '#!/bin/sh\nfor a; do [ "$a" = /etc/apt/sources.list ] && { echo "rm: cannot remove $a: Operation not permitted" >&2; exit 1; }; done\nexec /usr/bin/rm "$@"\n' >/tmp/fail/rm && chmod 755 /tmp/fail/rm
	S0=$(md5 "$S")
	FAILPATH=/tmp/fail upgrade /tmp/up.log
	configured fail-remove
	eq "fail-remove: /etc/apt/sources.list unchanged" "$(md5 "$S")" "$S0"
	eq "fail-remove: debian.sources taken away again, no copy" "$(md5 "$D") $(backups)" "absent 0"
	check "fail-remove: the failure is kept" grep -q 'Operation not permitted' "$P/sparky-stereo-apt_sources-list-move.json"
	readable fail-remove
	;;
purge)  # ROW removal and purge leave debian.sources (the machine's Debian source now) and the copies; what is remembered goes
	upgrade /tmp/up.log; D0=$(md5 "$D"); N0=$(backups)
	# a changed sources.list beside it afterwards: told once, so there is something remembered and kept
	printf '%s\ndeb-src https://deb.debian.org/debian testing main\n' "$BOOT" >"$S"; S0=$(md5 "$S")
	upgrade /tmp/up2.log
	eq "purge: before, the notice is kept and remembered" "$(here "$P/sparky-stereo-apt_sources-list-left.json") $(here /var/lib/sparky-stereo-apt/sources-list-told)" "present present"
	apt_get purge -y sparky-stereo-apt >/tmp/purge.log 2>&1; tail -3 /tmp/purge.log
	eq "purge: debian.sources stays" "$(md5 "$D")" "$D0"
	eq "purge: the person's sources.list stays" "$(md5 "$S")" "$S0"
	eq "purge: the copies stay" "$(backups)" "$N0"
	eq "purge: what debian-source remembered goes" "$(here /var/lib/sparky-stereo-apt)" absent
	eq "purge: the kept notice goes with the package" "$(here "$P/sparky-stereo-apt_sources-list-left.json")" absent
	# dpkg's purge removes the path-excluded edition source of this rig too: put back for the new install
	cp /root/edition.sources /etc/apt/sources.list.d/sparky-stereo.sources
	upgrade /tmp/up3.log
	configured purge
	eq "purge: after a new install, debian.sources and sources.list unchanged" "$(md5 "$D") $(md5 "$S")" "$D0 $S0"
	eq "purge: after a new install, told once again" "$(here "$P/sparky-stereo-apt_sources-list-left.json")" present
	;;
language)  # ROW the line is said in the person's language (pt_BR, de), with English after it
	for l in pt_BR de; do
		rm -f "$D"; printf '%s\n' "$BOOT" >"$S"
		want=$(sed -n 's/^LOCAL9="\(.*\)"$/\1/p' "/recipe/lang/$l" | cut -d'%' -f2 | cut -c3-40)
		(unset LC_ALL; export LANG=$l.UTF-8; upgrade "/tmp/up-$l.log")
		eq "language $l: the line in $l" "$(grep -c -F "$want" "/tmp/up-$l.log")" 1
		eq "language $l: and in English" "$(grep -c -F '(en) /etc/apt/sources.list held' "/tmp/up-$l.log")" 1
	done
	;;
image-build)  # ROW the image build: the package moves mmdebstrap's file when it is first installed on it; the pack step takes the package's file
	apt_get purge -y sparky-stereo-apt >/dev/null 2>&1
	cp /root/edition.sources /etc/apt/sources.list.d/sparky-stereo.sources
	eq "image-build: the bootstrap's file before the install" "$(cat "$S")" "$BOOT"
	apt_get install -y "$NEWDEB" >/tmp/up.log 2>&1
	configured image-build
	check "image-build: debian.sources is the package's" cmp -s "$D" <("$HELPER" print)
	eq "image-build: sources.list gone, one copy" "$(md5 "$S") $(backups)" "absent 1"
	# the pack step's block, from pack.sh as it is, run on this system as its tree (R empty, inr runs here)
	sed -n "/# Debian's source in the format apt asks for (ORDER 660)/,/-empty -delete/p" /pack.sh >/tmp/block.sh
	check "image-build: the block was found in pack.sh" grep -q 'debian-source print' /tmp/block.sh
	pack() { (R=; inr() { "$@"; }; set -e; . /tmp/block.sh) >>/tmp/pack.log 2>&1; }
	check "image-build: the pack step accepts the package's file" pack
	eq "image-build: the pack step drops the build's copy" "$(backups)" 0
	printf '%s\n' "$BOOT" >"$S"
	fails "image-build: the pack step stops when sources.list is still there" pack
	rm "$S"; echo "# changed" >>"$D"
	fails "image-build: the pack step stops when debian.sources is not the package's" pack
	grep '^!!' /tmp/pack.log
	;;
dmo-cause)  # ROW the cause of the parked copy: the build's own deb-multimedia file at the conffile path; the package's own bytes leave nothing
	OLDDEB=$(printf '%s\n' /repo/pool/main/s/sparky-stereo-apt/sparky-stereo-apt_*_all.deb | head -n1)
	for how in build package; do
		apt_get purge -y sparky-stereo-apt >/dev/null 2>&1
		cp /root/edition.sources /etc/apt/sources.list.d/sparky-stereo.sources
		rm -f /etc/apt/sources.list.d/sparky-stereo-deb-multimedia.sources*
		if [ $how = build ]; then
			printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /etc/apt/keyrings/deb-multimedia-keyring.pgp\n' \
				>/etc/apt/sources.list.d/sparky-stereo-deb-multimedia.sources
		else
			cp /edition-apt/sparky-stereo-deb-multimedia.sources /etc/apt/sources.list.d/
		fi
		apt_get install -y "$OLDDEB" >/tmp/dmo-$how.log 2>&1
		n=$(ls /etc/apt/sources.list.d | grep -c 'deb-multimedia.sources.dpkg-dist')
		[ $how = build ] && eq "dmo-cause: the build's own copy at the conffile path makes dpkg park the package's file" "$n" 1
		[ $how = package ] && eq "dmo-cause: the package's own bytes there (sparky-os/apt, as apt-setup.sh writes it now): nothing parked" "$n" 0
		[ $how = package ] && eq "dmo-cause: and dpkg sees the conffile unchanged" "$(dpkg --verify sparky-stereo-apt | grep -c deb-multimedia)" 0
	done
	;;
*) echo "no such row: $ROW" >&2; exit 2 ;;
esac
echo "== $ROW: $FAIL failing"
[ "$FAIL" = 0 ]
