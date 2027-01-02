#!/bin/bash
# A package records in its lc1 manifest the stereo imports it stopped calling on purpose, each named as the linker
# writes it. Mesa's packages name theirs bound to the private libgallium, whose version is the package's file name
# (driSwapBuffersWithDamage@libgallium-26.1.6-1+stereo3d29+lc1.so). dpkg-stereo 0.1.48 read such a name with a rule
# that knew no '+' and no '-': --verify printed "LCMARKER PACKAGE (retired stereo imports: ... is not the name of a
# stereo symbol)", counted one problem and checked none of that package's files. This test, in a throwaway Debian
# container (root), installs a package with such a record beside one with none, reads --verify, then changes an
# installed file of the first and reads --verify again: the file must be named.
# Usage: retired-imports-test.sh PROGRAM LIB LANG TOOLKIT WORKDIR
#   (PROGRAM is an unpacked usr/sbin/dpkg-stereo, LIB its usr/lib/dpkg-stereo, LANG its usr/share/sparky/dpkg-stereo;
#   TOOLKIT is the usr/lib/dpkg-stereo whose lean package builds the two archives, the newer build's; with PROGRAM,
#   LIB and LANG of 0.1.48 the checks named "green:" fail, which is the red run, and the controls still pass)
set -u
PROGRAM=$1 LIB=$2 LANGDIR=$3 TOOLKIT=$4 W=$5
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
unset DPKG_STEREO_DISABLE DPKG_STEREO_NO_PROJECT
fail=0 passed=0 failed=0
ok() { echo "PASS $*"; passed=$((passed + 1)); }
bad() { echo "FAIL $*"; fail=1; failed=$((failed + 1)); }
check() { local name=$1; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }
catalogs() { echo "$(cd "$(dirname "$1")/../lib/systemd/catalog" 2>/dev/null && pwd):/usr/lib/systemd/catalog"; }
run() { DPKG_STEREO_LIB=$LIB DPKG_STEREO_LANG_DIR=$LANGDIR SPARKY_STEREO_PROBLEMS_CATALOG=$(catalogs "$PROGRAM") python3 "$PROGRAM" "$@"; }
NAME='dri_old@libgal-1.0-1+stereo3d1+lc1.so'
REASON='the library folded dri_old into dri_kept, which takes its arguments now'
mkdir -p "$W"

mk() {   # mk PACKAGE [RETIRED-NAME]: a script full of commentary, built as an lc1 archive with its HR companion
	local d=$W/$1 retired=${2:-}
	mkdir -p "$d/DEBIAN" "$d/usr/share/$1"
	cat > "$d/usr/share/$1/run.sh" <<'EOF'
#!/bin/sh
# run.sh: a script whose commentary the shell skips at every start, four lines of it.
# The installed program does not need any of these lines; they explain it to a person reading the file.
# A third line of commentary, long enough that the projection is worth its pointer line.
# A fourth line of commentary, long enough that the projection is worth its pointer line.
echo seven
EOF
	chmod 755 "$d/usr/share/$1/run.sh"
	printf 'Package: %s\nVersion: 1.0\nArchitecture: all\nMaintainer: t <t@example.org>\nDescription: d\n' "$1" > "$d/DEBIAN/control"
	PYTHONPATH=$TOOLKIT python3 - "$d" "$W/$1-hr" "$retired" "$REASON" <<'EOF' || return 1
import sys
from lean import package
root, hr, retired, reason = sys.argv[1:5]
package.prepare(root, hr, retired={retired: reason} if retired else None)
EOF
	dpkg-deb --root-owner-group -b "$d" "$W/$1.deb" >/dev/null && dpkg-deb --root-owner-group -b "$W/$1-hr" "$W/$1-lc-hr.deb" >/dev/null
}

echo "== the two archives"
check "an archive whose record names a versioned import is built" mk retired-demo "$NAME"
check "an archive with no such record is built" mk plain-demo
check "the record is in the archive's manifest" sh -c "dpkg-deb --fsys-tarfile '$W/retired-demo.deb' | tar -xO ./usr/share/dpkg-stereo/lc/retired-demo/all.json | grep -qF '$NAME'"
check "both install" dpkg -i "$W/retired-demo.deb" "$W/retired-demo-lc-hr.deb" "$W/plain-demo.deb" "$W/plain-demo-lc-hr.deb"

echo "== --verify on the system as installed"
run --verify retired-demo plain-demo > "$W/verify-1.log" 2>&1
rc=$?
sed 's/^/    /' "$W/verify-1.log"
check "control: the package with no record has no LCMARKER row" sh -c "! grep -q '^LCMARKER  plain-demo' '$W/verify-1.log'"
check "green: the package with the record has no LCMARKER row" sh -c "! grep -q '^LCMARKER' '$W/verify-1.log'"
check "green: both manifests are checked" grep -q ', 2 lc1 package manifests checked' "$W/verify-1.log"
check "green: no problem is counted and the exit status is 0 (it was $rc)" sh -c "[ $rc = 0 ] && grep -q ' 0 problems' '$W/verify-1.log'"

echo "== --verify after an installed file of each package was changed"
for p in retired-demo plain-demo; do echo 'echo eight' >> "/usr/share/$p/run.sh"; done
run --verify retired-demo plain-demo > "$W/verify-2.log" 2>&1
rc=$?
sed 's/^/    /' "$W/verify-2.log"
check "control: the changed file of the package with no record is named" grep -q '^LCCHANGED /usr/share/plain-demo/run.sh' "$W/verify-2.log"
check "green: the changed file of the package with the record is named" grep -q '^LCCHANGED /usr/share/retired-demo/run.sh' "$W/verify-2.log"
check "control: the exit status says there are problems (it was $rc)" [ "$rc" = 1 ]

echo "== the rule itself, as this program's toolkit holds it"
rule() { PYTHONPATH=$LIB python3 -c 'import sys; from lean import package; package.retired_imports({sys.argv[1]: sys.argv[2]})' "$1" "$REASON" 2>"$W/rule.err"; }
refused() { ! rule "$1" && grep -q 'is not the name of a stereo symbol' "$W/rule.err"; }
check "green: a symbol bound to a version that mentions stereo is a stereo symbol" rule "$NAME"
check "control: a plain stereo symbol is one" rule stereo_declare_x11
check "control: a version that mentions stereo nowhere is refused" refused 'dri_old@libgal-1.0-1.so'
check "control: a bare name that mentions stereo nowhere is refused" refused dri_old
check "control: a name no linker writes is refused" refused "dri+old@libgal-1.0-1+stereo3d1+lc1.so"

dpkg --purge retired-demo retired-demo-lc-hr plain-demo plain-demo-lc-hr >/dev/null 2>&1
echo "$passed passed, $failed failed"
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
