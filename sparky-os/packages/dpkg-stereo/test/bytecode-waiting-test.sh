#!/bin/bash
# Row 1024: a byte-compiled file of an interpreter that is not installed is not a failed refresh. dpkg-stereo 0.1.47
# kept it as the 'bytecode' problem with "Repair: dpkg-stereo --repair", and that repair exited 1 for ever (the station
# kept cudatext's four cpython-310 files since 2026-11-24). This test, in a throwaway Debian container (root), runs the
# older program to keep such a problem, then the newer one's post-invoke hook in a real dpkg run: the problem whose
# only reasons are missing interpreters is cleared, the files wait in /var/lib/dpkg-stereo/bytecode-waiting.tsv, and a
# real failure kept beside them (an interpreter that is installed and fails) stays kept.
# Usage: bytecode-waiting-test.sh OLD-PROGRAM OLD-LIB OLD-LANG NEW-PROGRAM NEW-LIB NEW-LANG WORKDIR
#   (each PROGRAM is an unpacked usr/sbin/dpkg-stereo, LIB its usr/lib/dpkg-stereo, LANG its usr/share/sparky/dpkg-stereo;
#   with OLD = NEW = 0.1.47 the green checks fail, which is the red run)
set -u
OLD=$1 OLD_LIB=$2 OLD_LANG=$3 NEW=$4 NEW_LIB=$5 NEW_LANG=$6 W=$7
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
unset DPKG_STEREO_DISABLE DPKG_STEREO_NO_PROJECT
fail=0 passed=0 failed=0
ok() { echo "PASS $*"; passed=$((passed + 1)); }
bad() { echo "FAIL $*"; fail=1; failed=$((failed + 1)); }
check() { local name=$1; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }
catalogs() { echo "$(cd "$(dirname "$1")/../lib/systemd/catalog" 2>/dev/null && pwd):/usr/lib/systemd/catalog"; }
old() { DPKG_STEREO_LIB=$OLD_LIB DPKG_STEREO_LANG_DIR=$OLD_LANG SPARKY_STEREO_PROBLEMS_CATALOG=$(catalogs "$OLD") python3 "$OLD" "$@"; }
new() { DPKG_STEREO_LIB=$NEW_LIB DPKG_STEREO_LANG_DIR=$NEW_LANG SPARKY_STEREO_PROBLEMS_CATALOG=$(catalogs "$NEW") python3 "$NEW" "$@"; }
S=/var/lib/dpkg-stereo
PS=/var/lib/sparky-stereo-problems
PY=/usr/lib/python3/dist-packages/waitdemo.py
CACHE=$(dirname $PY)/__pycache__
OWN=$(python3 -c 'import sys; print("cpython-%d%d" % sys.version_info[:2])')
mkdir -p "$W"
d=$W/wait-demo
mkdir -p "$d/DEBIAN" "$(dirname "$d$PY")"
cat > "$d$PY" <<'EOF'
# waitdemo: a module whose commentary the interpreter skips at every import, four lines of it.
# The installed program does not need any of these lines; they explain it to a person reading the file.
# A third line of commentary, long enough that the projection is worth its pointer line.
# A fourth line of commentary, long enough that the projection is worth its pointer line.
VALUE = 7
EOF
printf 'Package: wait-demo\nVersion: 1.0\nArchitecture: all\nMaintainer: t <t@example.org>\nDescription: d\n' > "$d/DEBIAN/control"
dpkg-deb --root-owner-group -b "$d" "$W/wait-demo.deb" >/dev/null
x=$W/stand-in
mkdir -p "$x/DEBIAN"
printf 'Package: dpkg-run-stand-in\nVersion: 1\nArchitecture: all\nMaintainer: t <t@example.org>\nDescription: d\n' > "$x/DEBIAN/control"
dpkg-deb --root-owner-group -b "$x" "$W/stand-in.deb" >/dev/null
rm -f /etc/apt/sources.list /etc/apt/sources.list.d/*

fresh() {      # the demo installed anew with caches of the own interpreter and of python3.99, no dpkg-stereo state
	dpkg --purge wait-demo dpkg-run-stand-in >/dev/null 2>&1
	rm -rf "$S" $PS/dpkg-stereo_* /usr/local/bin/python3.98 "$CACHE"
	dpkg -i "$W/wait-demo.deb" >/dev/null 2>&1 || bad "demo install"
	mkdir -p "$CACHE"
	python3 -c "import py_compile; py_compile.compile('$PY', cfile='$CACHE/waitdemo.$OWN.pyc')"
	echo stale > "$CACHE/waitdemo.cpython-399.pyc"
}
items() { python3 -c "
import json, sys
r = json.load(open('$PS/dpkg-stereo_bytecode.json'))
print(' '.join(sorted(i['interpreter'] for i in r['data']['items'])))"; }

echo "== the older program keeps a cache of python3.99 as a failed refresh, and its repair never ends it"
fresh
old --project wait-demo > "$W/out" 2> "$W/err"; rc=$?
check "old-project-exit-1" [ $rc = 1 ]
check "old-kept" [ -f "$PS/dpkg-stereo_bytecode.json" ]
check "old-kept-only-python3.99" [ "$(items)" = cpython-399 ]
old --repair > "$W/out" 2> "$W/err"; rc=$?
check "old-repair-exit-1" [ $rc = 1 ]
check "old-repair-kept-again" [ -f "$PS/dpkg-stereo_bytecode.json" ]

echo "== the newer program's post-invoke, in the dpkg run that follows, clears it and keeps the file waiting"
dpkg --post-invoke="$(printf '%q ' env DPKG_STEREO_LIB="$NEW_LIB" DPKG_STEREO_LANG_DIR="$NEW_LANG" SPARKY_STEREO_PROBLEMS_CATALOG="$(catalogs "$NEW")" python3 "$NEW" --post-invoke)" \
	-i "$W/stand-in.deb" > "$W/out" 2> "$W/err"; rc=$?
check "new-dpkg-run-exit-0" [ $rc = 0 ]
check "new-cleared" [ ! -e "$PS/dpkg-stereo_bytecode.json" ]
check "new-waits" grep -q "^$CACHE/waitdemo.cpython-399.pyc	$PY	cpython-399	python3.99	0$" "$S/bytecode-waiting.tsv"
check "new-marker" [ -f "$S/bytecode-waiting-v1" ]
new --repair > "$W/out" 2> "$W/err"; rc=$?
check "new-repair-exit-0" [ $rc = 0 ]
check "new-repair-says-it" grep -q "^WAITING   cpython-399: 1 Python bytecode files are for python3.99, which is not installed" "$W/out"
new --verify wait-demo > "$W/out" 2>&1; rc=$?
check "new-verify-exit-0" [ $rc = 0 ]
check "new-verify-says-it" grep -q "^WAITING   cpython-399: " "$W/out"

echo "== a real failure kept beside it stays kept (python3.98 is installed and fails)"
fresh
echo stale > "$CACHE/waitdemo.cpython-398.pyc"
printf '#!/bin/sh\necho "python3.98: cannot start" >&2\nexit 3\n' > /usr/local/bin/python3.98; chmod 755 /usr/local/bin/python3.98
old --project wait-demo > "$W/out" 2> "$W/err"
check "mixed-old-kept-both" [ "$(items)" = "cpython-398 cpython-399" ]
dpkg --post-invoke="$(printf '%q ' env DPKG_STEREO_LIB="$NEW_LIB" DPKG_STEREO_LANG_DIR="$NEW_LANG" SPARKY_STEREO_PROBLEMS_CATALOG="$(catalogs "$NEW")" python3 "$NEW" --post-invoke)" \
	-i "$W/stand-in.deb" > "$W/out" 2> "$W/err"
check "mixed-new-keeps-the-failure" [ "$(items)" = cpython-398 ]
check "mixed-new-waits" grep -q "cpython-399	python3.99" "$S/bytecode-waiting.tsv"
new --repair > "$W/out" 2> "$W/err"; rc=$?
check "mixed-new-repair-still-fails" [ $rc = 1 ]
rm -f /usr/local/bin/python3.98 "$CACHE/waitdemo.cpython-398.pyc"
new --repair > "$W/out" 2> "$W/err"; rc=$?
check "mixed-new-repair-clears-once-fixed" sh -c "[ $rc = 0 ] && [ ! -e '$PS/dpkg-stereo_bytecode.json' ]"

echo "== a newer program installed first never keeps it"
fresh
new --project wait-demo > "$W/out" 2> "$W/err"; rc=$?
check "fresh-new-exit-0" [ $rc = 0 ]
check "fresh-new-not-kept" [ ! -e "$PS/dpkg-stereo_bytecode.json" ]
check "fresh-new-waits" grep -q "cpython-399	python3.99" "$S/bytecode-waiting.tsv"

echo "$passed passed, $failed failed"
[ $fail = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $fail
