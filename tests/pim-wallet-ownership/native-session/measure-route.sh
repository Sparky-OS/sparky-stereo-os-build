#!/bin/bash
# Runs as the disposable account, directly or through an actual SSH session.
set -u
test "$(cat /etc/hostname)" = pim66-guest || exit 2
export LC_ALL=C.UTF-8
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

case_name=$1
store_limit=${2:-19}
service=org.freedesktop.secrets
uid=$(id -u)
start_ms=$(date -u +%s%3N)
printf 'request_start_ms=%s\n' "$start_ms"
printf 'case=%s ssh=%s\n' "$case_name" "${SSH_CONNECTION:+yes}"
loginctl list-sessions --no-legend | awk -v uid="$uid" '$2 == uid {print $1}' |
    while IFS= read -r session; do
        loginctl show-session "$session" -p Type -p Service -p State
    done
systemctl --user list-dependencies --after dbus.socket --no-pager
systemctl --user show dbus.socket -p Before -p After -p Wants
systemctl --user show dbus.service -p ExecMainPID -p ActiveEnterTimestampMonotonic
systemctl --user show-environment | grep -E '^(XDG_DATA_DIRS|WAYLAND_DISPLAY|DISPLAY)=' || :
busctl --user status "$service" 2>/dev/null | grep -E '^(PID|Exe)=' || :

if test -n "${PIM66_PROFILE_REQUEST:-}"; then
    events=$(mktemp)
    dbus-monitor --session --profile \
        "type='method_call',interface='org.freedesktop.Secret.Service'" \
        "type='method_call',interface='org.freedesktop.Secret.Prompt'" \
        "type='signal',interface='org.freedesktop.Secret.Prompt'" >"$events" &
    profile=$!
    trap 'kill "$profile" 2>/dev/null || :; wait "$profile" 2>/dev/null || :; cat "$events"; rm -f "$events"' EXIT
    for tick in $(seq 20); do
        grep -q NameAcquired "$events" && break
        sleep .1
    done
fi
value=pim66-ephemeral-credential-$case_name
store_begin=$(date -u +%s%3N)
printf 'store_begin_ms=%s\n' "$store_begin"
result=0
printf '%s' "$value" | timeout "${store_limit}s" secret-tool store --label 'Private wallet fixture' sparky-test-suite wallet-login sparky-test-case "$case_name" || result=$?
store_end=$(date -u +%s%3N)
printf 'store_exit=%s store_ms=%s\n' "$result" "$((store_end - store_begin))"
saved=$(timeout 19s secret-tool lookup sparky-test-suite wallet-login sparky-test-case "$case_name")
lookup=$?
lookup_end=$(date -u +%s%3N)
matches=no
if test "$saved" = "$value"; then matches=yes; fi
printf 'lookup_exit=%s lookup_ms=%s match=%s\n' "$lookup" "$((lookup_end - store_end))" "$matches"
busctl --user status "$service" 2>/dev/null | grep -E '^(PID|Exe)=' || :
journalctl --user -b -n 35 --no-pager -u dbus.service -u sparky-wallet-activate.service
test "$result" -eq 0 && test "$lookup" -eq 0 && test "$matches" = yes
