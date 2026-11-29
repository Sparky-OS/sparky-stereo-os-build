#!/bin/bash
# Time the real protected-wallet dialog without QEMU instruction translation.
set -euo pipefail
test -f /.dockerenv && test "$(id -un)" = pimrig
test -z "$(ip -4 route show default)" && test -z "$(ip -6 route show default)"
template=$1
proof=$2
tests=$(dirname "$0")
run=$(mktemp -d)
children=()
cleanup() {
    for pid in "${children[@]}"; do kill "$pid" 2>/dev/null || :; done
    for pid in "${children[@]}"; do wait "$pid" 2>/dev/null || :; done
    find "$run" -xdev -depth -delete
}
trap cleanup EXIT

export LC_ALL=C.UTF-8
export XDG_RUNTIME_DIR="$run/runtime" XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config"
export XDG_CURRENT_DESKTOP=KDE QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software KWIN_COMPOSE=Q
export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
install -d -m 0700 "$XDG_RUNTIME_DIR" "$XDG_DATA_HOME/kwalletd" "$XDG_CONFIG_HOME"
install -m 0600 "$template/kdewallet.kwl" "$template/kdewallet.salt" "$XDG_DATA_HOME/kwalletd/"
# The virtual output can use an unprivileged byte-for-byte copy of the DRM launcher.
install -m 0755 /usr/bin/kwin_wayland "$run/kwin_wayland"
cmp /usr/bin/kwin_wayland "$run/kwin_wayland"
"$run/kwin_wayland" --virtual --output-count=1 --width=1280 --height=800 --socket=pim66-native \
    --no-global-shortcuts >"$proof/kwin.log" 2>&1 &
children+=("$!")
for tick in $(seq 100); do
    test ! -S "$XDG_RUNTIME_DIR/pim66-native" || break
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/pim66-native"
export WAYLAND_DISPLAY=pim66-native

# Use KDE's own change-password dialog to protect the empty fixture.
display=:91
auth="$run/xauth"
touch "$auth"
xauth -f "$auth" add "$display" . "$(mcookie)"
Xwayland "$display" -geometry 1280x800 -auth "$auth" -nolisten tcp >"$proof/xwayland.log" 2>&1 &
xwayland=$!
children+=("$xwayland")
for tick in $(seq 50); do
    DISPLAY="$display" XAUTHORITY="$auth" xdotool getdisplaygeometry >/dev/null 2>&1 && break
    sleep .1
done
DISPLAY="$display" XAUTHORITY="$auth" QT_QPA_PLATFORM=xcb ksecretd >"$proof/create.log" 2>&1 &
generator=$!
children+=("$generator")
for tick in $(seq 60); do
    busctl --user status org.freedesktop.secrets >/dev/null 2>&1 && break
    sleep .1
done
printf temporary | timeout 8s secret-tool store --label 'Disposable protected control' pim66-case protected-control
sleep 6
wallet="$XDG_DATA_HOME/kwalletd/kdewallet.kwl"
previous=$(sha256sum "$wallet")
busctl --user --timeout=25s call org.kde.ksecretd /ksecretd org.kde.kwalletcompat \
    changePassword sxs kdewallet 0 pim66-direct-proof >"$proof/change.log" 2>&1 &
change=$!
children+=("$change")
export DISPLAY="$display" XAUTHORITY="$auth"
window=
for tick in $(seq 60); do
    window=$(xdotool search --onlyvisible --class ksecretd | head -1) || :
    if [ -n "$window" ]; then break; fi
    sleep .1
done
test -n "$window"
xdotool windowfocus "$window"
password=$(openssl rand -hex 12)
xdotool type "$password"
xdotool key Tab
xdotool type "$password"
xdotool key Return
unset DISPLAY XAUTHORITY password
wait "$change"
for tick in $(seq 45); do
    if [ "$(sha256sum "$wallet")" != "$previous" ]; then break; fi
    sleep .2
done
test "$(sha256sum "$wallet")" != "$previous"
kill "$generator" "$xwayland"
wait "$generator" || :
wait "$xwayland" || :
printf '%s\n' 'KDE saved the native fixture wallet after the password change.' > "$proof/seed.txt"

python3 -IB "$tests/wallet-prompt-watch.py" native >"$proof/window.log" 2>&1 &
children+=("$!")
for tick in $(seq 40); do
    busctl --user status org.sparkyos.Pim66Prompt >/dev/null 2>&1 && break
    sleep .1
done
id=$(busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss "$tests/wallet-window.js" pim-wallet-observer | awk '{ print $2 }')
busctl --user call org.kde.KWin "/Scripting/Script$id" org.kde.kwin.Script run ||
    busctl --user call org.kde.KWin "/$id" org.kde.kwin.Script run
WAYLAND_DEBUG=client ksecretd >"$proof/wallet.log" 2>&1 &
children+=("$!")
for tick in $(seq 60); do
    busctl --user status org.freedesktop.secrets >/dev/null 2>&1 && break
    sleep .1
done
busctl --user status org.freedesktop.secrets | grep -Fx Exe=/usr/bin/ksecretd >"$proof/owner.txt"
dbus-monitor --session --profile \
    "type='method_call',interface='org.freedesktop.Secret.Service'" \
    "type='method_call',interface='org.freedesktop.Secret.Prompt'" >"$proof/requests.tsv" &
children+=("$!")
for tick in $(seq 30); do
    grep -q NameAcquired "$proof/requests.tsv" && break
    sleep .1
done
begin=$(date -u +%s%3N)
printf 'store_begin_ms=%s\n' "$begin" > "$proof/request-start.txt"
status=0
printf 'temporary' | timeout 6s secret-tool store --label 'Disposable GUI control' pim66-case native-gui || status=$?
mapped=$(sed -n 's/^native_prompt_mapped_ms=//p' "$proof/window.log")
test "$status" -eq 124
grep -Eq '[[:space:]]Unlock$' "$proof/requests.tsv"
grep -Eq '[[:space:]]Prompt$' "$proof/requests.tsv"
test -n "$mapped"
grep -E 'wl_surface[^[:space:]]*\.(attach|commit|damage_buffer)\(' "$proof/wallet.log" > "$proof/window-protocol.txt"
grep -Eq 'attach\(wl_buffer' "$proof/window-protocol.txt"
grep -Eq '\.commit\(' "$proof/window-protocol.txt"
printf 'native KDE dialog mapped in %s ms after a protected-wallet request\n' "$((mapped - begin))" > "$proof/result.tsv"
test "$begin" -le "$mapped" && test "$((mapped - begin))" -lt 2000
