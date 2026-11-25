set -eu
test "$(cat /etc/hostname)" = pim66-guest
id=$(loginctl list-sessions --no-legend | awk '$3=="sddm" && $4=="seat0" {print $1; exit}')
test -n "$id"
loginctl activate "$id"
uid=$(id -u sddm)
greeter=$(pgrep -u "$uid" -f '^/usr/bin/sddm-greeter' | head -1)
test -n "$greeter"
export DISPLAY=$(tr '\0' '\n' < "/proc/$greeter/environ" | sed -n 's/^DISPLAY=//p')
export XAUTHORITY=$(tr '\0' '\n' < "/proc/$greeter/environ" | sed -n 's/^XAUTHORITY=//p')
test -n "$DISPLAY" && test -r "$XAUTHORITY"
xdotool key --clearmodifiers Shift_L
sleep 1
xdotool mousemove 655 472 click 1
sleep .7
xdotool key --clearmodifiers ctrl+a
sleep .7
tr -d '\n' < /run/pim66-guest-login | xdotool type --clearmodifiers --delay 180 --file -
sleep .7
date -u +login_submit_ms=%s%3N
xdotool key --clearmodifiers Return
