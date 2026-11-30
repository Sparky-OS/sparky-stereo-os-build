#!/bin/bash
# lib.sh's nm_settle, nm_wait_back and lock_holder (row 1019, continuation 7), against a stand-in nmcli on PATH whose
# device state follows a script (one state per call, the last one repeated) and a real flock on a scratch file.
set -u
here=$(cd "$(dirname "$0")" && pwd)
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
d=$(mktemp -d)
trap 'rm -rf -- "$d"' EXIT
mkdir "$d/bin"
cat >"$d/bin/nmcli" <<'EOF'
#!/bin/bash
# stand-in: GENERAL.STATE answers the next line of $NM_STATES (the last one repeats); CON-UUID answers $NM_UUID when
# the state is 100; "connection up" does nothing
case "$*" in
*GENERAL.STATE*)
	n=$(cat "$NM_DIR/n" 2>/dev/null || echo 0)
	s=$(sed -n "$((n + 1))p" "$NM_STATES"); [ -n "$s" ] || s=$(tail -n1 "$NM_STATES")
	echo $((n + 1)) >"$NM_DIR/n"
	echo "$s (state)"
	;;
*GENERAL.CON-UUID*)
	n=$(cat "$NM_DIR/n" 2>/dev/null || echo 0)
	s=$(sed -n "${n}p" "$NM_STATES"); [ -n "$s" ] || s=$(tail -n1 "$NM_STATES")
	[ "$s" = 100 ] && echo "${NM_UUID:-}"
	;;
*) : ;;
esac
EOF
chmod +x "$d/bin/nmcli"
run() { # STATES... -- COMMAND: run a lib.sh function with the stand-in
	local states=() ; while [ "$1" != -- ]; do states+=("$1"); shift; done; shift
	printf '%s\n' "${states[@]}" >"$d/states"; rm -f "$d/n"
	PATH="$d/bin:$PATH" NM_STATES="$d/states" NM_DIR="$d" NM_UUID=u-1 MT1019_TEST_SKIP_CONUUID=0 \
		bash -c "source '$here/../lib.sh'; set +e; $*; echo \"rc=\$?\""
}
out=$(run 50 50 100 -- nm_settle wlan0 10)
check "nm_settle: waits through 50 and returns the settled 100" '[ "$out" = "$(printf "100\nrc=0")" ]'
out=$(run 30 -- nm_settle wlan0 10)
check "nm_settle: a settled 30 is returned at once" '[ "$out" = "$(printf "30\nrc=0")" ]'
out=$(run 50 -- nm_settle wlan0 2)
check "nm_settle: still 50 after 2 s returns 1 with the state" '[ "$out" = "$(printf "50\nrc=1")" ]'
out=$(run 30 70 100 -- nm_wait_back wlan0 u-1 10)
check "nm_wait_back: the connection back says so" 'grep -q "^the connection active before the run is up again" <<<"$out" && grep -q "rc=0" <<<"$out"'
out=$(run 30 -- nm_wait_back wlan0 u-1 2)
check "nm_wait_back: not back says the state, exit 1" 'grep -q "^connection not back (state 30) after 2 s" <<<"$out" && grep -q "rc=1" <<<"$out"'
out=$(run 100 -- nm_wait_back wlan0 u-other 2)
check "nm_wait_back: connected with another connection is not back" 'grep -q "^connection not back (state 100)" <<<"$out"'
out=$(run 50 50 50 30 -- 'nm_baseline_read wlan0; echo "state=$BL_STATE settle=[$BL_SETTLE]"')
check "nm_baseline_read: waits until settled, then reads 30" 'grep -q "^state=30 settle=\[\]" <<<"$out"'
out=$(bash -c "source '$here/../lib.sh'; nm_baseline_text enabled 100 yes 0badc0de-0000-4000-8000-000000000001; echo; nm_baseline_text enabled 30 yes ''; echo; nm_baseline_text enabled 100 yes 'another connection up'")
check "nm_baseline_text: a connection is said, its UUID never printed" '! grep -q 0badc0de <<<"$out" && grep -q "state 100, autoconnect yes, its connection up$" <<<"$out" && grep -q "no connection$" <<<"$out" && grep -q "another connection up$" <<<"$out"'
touch "$d/lock"
(flock 9; sleep 4) 9<"$d/lock" &
sleep 1
out=$(bash -c "source '$here/../lib.sh'; lock_holder '$d/lock'")
check "lock_holder: a held lock names its job and how long it runs" 'grep -E -q "^held by (a job of )?process [0-9]+ \(.*\), running for [0-9]+ s$" <<<"$out"'
wait
out=$(bash -c "source '$here/../lib.sh'; lock_holder '$d/lock'")
check "lock_holder: a free lock names no holder" 'grep -q "^holder unknown (no other process has the lock file open)" <<<"$out"'
out=$(bash -c "source '$here/../lib.sh'; lock_holder '$d/none'")
check "lock_holder: no lock file" 'grep -q "^holder unknown (no lock file)" <<<"$out"'
echo "$fails failed"
exit $((fails > 0))
