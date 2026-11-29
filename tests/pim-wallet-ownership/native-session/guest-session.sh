#!/bin/bash
# Common probes inside the disposable guest.
set -euo pipefail
test "$(cat /etc/hostname)" = pim66-guest
test -z "$(ip -4 route show default)" && test -z "$(ip -6 route show default)"
uid=$(id -u pimrig)
runtime="/run/user/$uid"
source_dir=/home/pimrig/.local/share/keyrings
source_url=http://pim66-fixture.test:2525
package=sparky-stereo-wallet-session
public=org.freedesktop.secrets
compat=org.kde.secretservicecompat
root=/org/freedesktop/secrets
client() {
    setpriv --reset-env --reuid "$uid" --regid "$uid" --init-groups \
        env LC_ALL=C.UTF-8 XDG_RUNTIME_DIR="$runtime" DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" \
        XDG_CURRENT_DESKTOP=KDE "$@"
}
dbus_call() {
    client gdbus call --session --timeout 12 --dest "$@"
}
plasma_desktop_ready() {
    test -S "$runtime/bus" &&
        client timeout 3s busctl --user status org.kde.plasmashell >/dev/null 2>&1 &&
        client timeout 3s systemctl --user is-active --quiet plasma-plasmashell.service &&
        client timeout 3s busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus NameHasOwner s org.kde.KSplash | grep -Fxq 'b false'
}
owner() {
    client busctl --user status "$1" | grep -Fx "Exe=$2"
}
locked() {
    dbus_call "$1" --object-path "$root/collection/$2" \
        --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked |
        grep -Fx "(<$3>,)"
}
signon_extension() {
    dpkg-query -L signon-kwallet-extension | grep '/libkeyring-kwallet.so$'
}
fetch() {
    curl --noproxy '*' -fsS --max-time 12 "$source_url/$1" -o "$2"
}
original_digests() {
    (cd "$source_dir" && find . -maxdepth 1 -type f -print0 | sort -z | xargs -0 -r sha256sum)
}
preference() {
    client kwriteconfig6 --file kwalletrc --group org.freedesktop.secrets --key apiEnabled "$1"
    client kreadconfig6 --file kwalletrc --group org.freedesktop.secrets --key apiEnabled
}
wallet_apps() {
    sh /run/pim66-gvfs.sh reuse
    client /usr/bin/python3 /run/pim66-vlc.py
    client /usr/bin/python3 /run/pim66-pinentry.py reuse /run/pim66-fixture-auth
}
problem() {
    client /usr/bin/python3 - "$1" <<'PY'
import sys
import sparky_stereo_problems as problems
result = problems.list('sparky-stereo-wallet-session')
if sys.argv[1] == 'none':
    assert not result, 'expected no current problem'
    print('problems=0')
else:
    row, = result
    assert row['message'] == sys.argv[1], row['message']
    assert [action['id'] for action in row['actions']] == ['retry']
    print('problem=' + row['message'] + ' retry=available')
PY
}
retry() {
    client /usr/bin/python3 - <<'PY'
import subprocess
import sparky_stereo_problems as problems
row, = problems.list('sparky-stereo-wallet-session')
action, = row['actions']
assert action['id'] == 'retry'
subprocess.run(action['command'], check=True)
PY
}
