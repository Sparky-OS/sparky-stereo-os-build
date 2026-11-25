#!/bin/bash
# Run as the synthetic user with its actual Plasma session bus in the environment.
set -euo pipefail
test "$(hostname)" = pim66-guest
base=$(mktemp -d "${XDG_RUNTIME_DIR:?}/pim66-private.XXXXXX")
trap 'rm -r -- "$base"' EXIT
old=$HOME/.local/share/keyrings
snapshot() {
    ( cd "$old"; find . -type f -printf '%p %m %U %G %s %T@\n' | sort; find . -type f -print0 | sort -z | xargs -0 -r sha256sum; )
}
snapshot > "$base/before"
cat > "$base/probe.sh" <<'PRIVATE'
set -euo pipefail
main=$1
base=$2
mode=$3
mkdir "$base/$mode"
set -- --foreground --components=secrets --control-directory="$base/$mode"
case "$mode" in
    locked) gnome-keyring-daemon "$@" > "$base/$mode/daemon.log" 2>&1 & ;;
    unlocked) gnome-keyring-daemon "$@" --unlock < <(tr -d '\n' < /run/pim66-pam-fixture) > "$base/$mode/daemon.log" 2>&1 & ;;
    *) exit 2 ;;
esac
pid=$!
trap 'kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :' EXIT
for n in {1..100}; do
    if busctl --user --no-pager status org.freedesktop.secrets > /dev/null 2>&1; then break; fi
    kill -0 "$pid"
    sleep .1
done
printf '%s original owner\n' "$mode"
busctl --user --no-pager status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
private=$DBUS_SESSION_BUS_ADDRESS
if [ "$mode" = locked ]; then
    /usr/bin/python3 /run/pim66-original.py --expect-locked
    set +e
    out=$(DBUS_SESSION_BUS_ADDRESS="$main" /usr/bin/python3 /run/pim66-carry.py --source-bus "$private" 2>&1)
    status=$?
    set -e
    printf '%s\n' "$out"
    test "$status" = 1 && test "$out" = 'carry-result=failed reason=collection-locked'
else
    /usr/bin/python3 /run/pim66-original.py
    DBUS_SESSION_BUS_ADDRESS="$main" /usr/bin/python3 /run/pim66-carry.py --source-bus "$private" --repair-gnome-mime
    DBUS_SESSION_BUS_ADDRESS="$main" /usr/bin/python3 /run/pim66-carry.py --source-bus "$private" --repair-gnome-mime
fi
PRIVATE
date -u
busctl --user --no-pager status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
dbus-run-session -- bash "$base/probe.sh" "$DBUS_SESSION_BUS_ADDRESS" "$base" locked
snapshot > "$base/post-locked"
diff -u "$base/before" "$base/post-locked"
dbus-run-session -- bash "$base/probe.sh" "$DBUS_SESSION_BUS_ADDRESS" "$base" unlocked
snapshot > "$base/post-unlocked"
diff -u "$base/before" "$base/post-unlocked"
cat "$base/before"
busctl --user --no-pager status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
