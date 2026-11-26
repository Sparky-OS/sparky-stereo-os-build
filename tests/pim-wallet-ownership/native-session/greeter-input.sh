set -eu
test "$(cat /etc/hostname)" = pim66-guest
id=$(loginctl list-sessions --no-legend | awk '$3=="sddm" && $4=="seat0" {print $1; exit}')
test -n "$id"
loginctl activate "$id"
uid=$(id -u sddm)
ready=no
for tick in $(seq 80); do
    greeter=$(pgrep -u "$uid" -f '^/usr/bin/sddm-greeter' | head -1)
    if test -n "$greeter" && test -r "/proc/$greeter/environ"; then
        DISPLAY=$(tr '\0' '\n' < "/proc/$greeter/environ" | sed -n 's/^DISPLAY=//p')
        XAUTHORITY=$(tr '\0' '\n' < "/proc/$greeter/environ" | sed -n 's/^XAUTHORITY=//p')
        export DISPLAY XAUTHORITY
        if test -n "$DISPLAY" && test -r "$XAUTHORITY" &&
           xdotool search --onlyvisible --pid "$greeter" >/dev/null 2>&1; then
            ready=yes
            break
        fi
    fi
    sleep .5
done
if test "$ready" != yes; then
    echo 'The SDDM X11 greeter did not map its visible window.' >&2
    exit 1
fi
xdotool key --clearmodifiers Shift_L
sleep 1
xdotool mousemove 655 472 click 1
sleep .7
xdotool key --clearmodifiers ctrl+a
sleep .7
tr -d '\n' < /run/pim66-guest-login | xdotool type --clearmodifiers --delay 180 --file -
sleep .7
if [ "${PIM66_MEASURE_LOGIN_CLOCK:-0}" = 1 ]; then
    rm -f /run/pim66-login-clock
    bash /run/pim66-native-tests/measure-login-clock.sh >/run/pim66-login-clock 2>&1 &
fi
date -u +login_submit_ms=%s%3N
xdotool key --clearmodifiers Return
