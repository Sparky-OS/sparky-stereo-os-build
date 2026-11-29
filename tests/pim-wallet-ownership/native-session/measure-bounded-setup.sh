#!/bin/bash
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
control=/run/pim66-native-tests/prepare-bounded.sh
policy=/etc/systemd/user
install -d "$policy/dbus.socket.d" "$policy/gnome-keyring-daemon.socket.d"
exec_file=/usr/local/libexec/pim66-prepare-bounded
install -m 0755 "$control" "$exec_file"
# Keep the installed descriptor and activator under test. Only the route to
# the descriptor changes. The link itself is the condition for this proof.
rm /usr/lib/environment.d/30-sparky-wallet-session.conf
for service in gnome-keyring-daemon.socket gnome-keyring-daemon.service; do
    install -d "$policy/$service.d"
    cat > "$policy/$service.d/95-pim66-bounded.conf" <<'UNIT'
[Unit]
ConditionPathExists=
ConditionDirectoryNotEmpty=
ConditionPathExists=!%t/dbus-1/services/org.freedesktop.secrets.service
UNIT
    # The vendor control socket remains untouched.
done
test_home=%h
fixture_environment=
case "$1" in
    present) ;;
    missing) rm -- "$exec_file";;
    not-executable) chmod 0644 "$exec_file";;
    unreadable)
        mkdir -m 000 /run/pim66-blocked-home
        test_home=/run/pim66-blocked-home;;
    unsafe)
        install -d -o "$uid" -g "$uid" -m 0770 /run/pim66-unsafe-runtime
        fixture_environment=Environment=XDG_RUNTIME_DIR=/run/pim66-unsafe-runtime;;
    timeout)
        printf '#!/bin/sh\nexec sleep 5\n' > "$exec_file";;
    *) exit 2;;
esac
cat > "$policy/pim66-bounded.service" <<UNIT
[Unit]
Description=Disposable two-second provider comparison
DefaultDependencies=no
Before=dbus.socket dbus.service gnome-keyring-daemon.socket

[Service]
Type=oneshot
TimeoutStartSec=2s
$fixture_environment
ExecStart=$exec_file $test_home /usr/share/sparky-stereo-wallet-session/dbus-1/services/org.freedesktop.secrets.service
UNIT
cat > "$policy/dbus.socket.d/95-pim66-bounded.conf" <<'UNIT'
[Unit]
Wants=pim66-bounded.service
After=pim66-bounded.service
UNIT
