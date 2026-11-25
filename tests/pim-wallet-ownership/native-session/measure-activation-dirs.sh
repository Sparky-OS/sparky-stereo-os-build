#!/bin/sh
# Run in a disposable guest or container as root. Use a new private bus per row.
set -eu
test "$#" -eq 1
scratch=$1
mkdir -p "$scratch"
chmod 700 "$scratch"
export XDG_RUNTIME_DIR="$scratch/runtime" XDG_DATA_HOME="$scratch/home"
export XDG_DATA_DIRS="$scratch/site:$scratch/vendor"
name=org.example.Pim66DirectoryProbe
exe="$scratch/write-source"
result="$scratch/activated-from"
trap 'rm -f "/usr/share/dbus-1/services/$name.service"' EXIT
cat > "$exe" <<'HELPER'
#!/bin/sh
printf '%s\n' "$1" > "$2"
exit 9
HELPER
chmod 755 "$exe"
descriptor() {
    mkdir -p "$2"
    cat > "$2/$name.service" <<EOF
[D-BUS Service]
Name=$name
Exec=$exe $1 $result
EOF
}
winner() {
    rm -f "$result"
    dbus-run-session -- gdbus call --session --timeout 4 --dest org.freedesktop.DBus \
        --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.StartServiceByName "$name" 0 \
        >/dev/null 2>&1 || :
    actual=$(cat "$result")
    printf '%s\t%s\n' "$1" "$actual"
    test "$actual" = "$1"
}
runtime="$XDG_RUNTIME_DIR/dbus-1/services"
home="$XDG_DATA_HOME/dbus-1/services"
site="$scratch/site/dbus-1/services"
vendor="$scratch/vendor/dbus-1/services"
compiled=/usr/share/dbus-1/services
descriptor runtime "$runtime"
descriptor data-home "$home"
descriptor first-data-dir "$site"
descriptor next-data-dir "$vendor"
descriptor compiled "$compiled"
printf 'expected\tactual\n'
winner runtime
rm "$runtime/$name.service"
winner data-home
rm "$home/$name.service"
winner first-data-dir
rm "$site/$name.service"
winner next-data-dir
rm "$vendor/$name.service"
winner compiled
descriptor updated-environment "$scratch/updated/dbus-1/services"
rm -f "$result"
dbus-run-session -- sh -eu -c '
    XDG_DATA_HOME=$1 dbus-update-activation-environment XDG_DATA_HOME
    gdbus call --session --timeout 4 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.ReloadConfig >/dev/null
    gdbus call --session --timeout 4 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.StartServiceByName "$2" 0 >/dev/null 2>&1 || :
' sh "$scratch/updated" "$name"
actual=$(cat "$result")
printf 'UpdateActivationEnvironment/XDG_DATA_HOME: expected compiled\t%s\n' "$actual"
test "$actual" = compiled
