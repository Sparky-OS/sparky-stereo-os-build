#!/bin/sh
# Comparison for a known fresh test account. Select its descriptor with one
# atomic symlink so an interrupted start can never split the provider selection.
set -efu
umask 077
test -r "${1:?}" && test -x "$1" || exit 0
runtime=${XDG_RUNTIME_DIR:?}
descriptor=${2:?}
uid=$(id -u)
for dir in "$runtime" "$runtime/dbus-1" "$runtime/dbus-1/services"; do
    test ! -L "$dir" || exit 0
    test -d "$dir" || mkdir -m 0700 -- "$dir"
    test "$(stat -c '%u:%a' -- "$dir")" = "$uid:700" || exit 0
done
ln -sT -- "$descriptor" "$runtime/dbus-1/services/org.freedesktop.secrets.service"
