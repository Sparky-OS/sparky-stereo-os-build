#!/bin/sh
set -eu
scratch=$(mktemp -d /run/pim66-qt.XXXXXX)
trap 'rmdir "$scratch"' EXIT
env -u DISPLAY -u WAYLAND_DISPLAY -u QT_QPA_PLATFORM -u DBUS_SESSION_BUS_ADDRESS \
    XDG_RUNTIME_DIR="$scratch" LC_ALL=C.UTF-8 \
    dbus-run-session -- gdb -nx --batch -ex 'set debuginfod enabled off' -ex 'run' -ex 'bt 20' \
        --args /usr/bin/ksecretd
