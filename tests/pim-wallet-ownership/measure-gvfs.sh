#!/bin/sh
# Run inside the guest over its control console.
set -eu
mode=${1:?seed, reuse or missing}
user=pimrig
uid=$(id -u "$user")
gid=$(id -g "$user")
as_session() {
    setpriv --reset-env --reuid "$uid" --regid "$gid" --init-groups \
        env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        XDG_CURRENT_DESKTOP=KDE LC_ALL=C.UTF-8 "$@"
}
uri=davs://pimlab@pim66-fixture.test/remote.php/dav/files/pimlab/
date -u
as_session busctl --no-pager --user status org.freedesktop.secrets | grep -E '^(PID|Exe|UniqueName)='
case "$mode" in
    seed)
        status=0
        out=$(as_session timeout 20s /usr/bin/python3 /run/pim66-gvfs.py --give-secret /run/pim66-fixture-auth) || status=$?
        printf '%s\n' "$out"
        test "$status" -eq 0
        printf '%s\n' "$out" | grep -qx 'GVfs mount result=0 credential_prompts=1'
        ;;
    reuse)
        status=0
        out=$(as_session timeout 20s /usr/bin/python3 /run/pim66-gvfs.py) || status=$?
        printf '%s\n' "$out"
        test "$status" -eq 0
        printf '%s\n' "$out" | grep -qx 'GVfs mount result=0 credential_prompts=0'
        ;;
    missing)
        set +e
        out=$(as_session timeout 20s /usr/bin/python3 /run/pim66-gvfs.py)
        result=$?
        set -e
        printf '%s\n' "$out"
        test "$result" = 1
        printf '%s\n' "$out" | grep -qx 'GVfs mount result=1 credential_prompts=1'
        exit
        ;;
    *) exit 2 ;;
esac
as_session gio list "$uri" | grep -qx hello.txt
as_session gio cat "${uri}hello.txt" | grep -qx 'Independent DAV receipt'
echo 'DAV fixture content read'
if match=$(as_session secret-tool lookup server pim66-fixture.test user pimlab) &&
    test "$match" = "$(cat /run/pim66-fixture-auth)"; then
    echo 'Saved credential matched the synthetic fixture'
else
    echo 'Saved credential missing or did not match' >&2
    exit 1
fi
unset match
items=$(as_session gdbus call --session --dest org.freedesktop.secrets \
    --object-path /org/freedesktop/secrets \
    --method org.freedesktop.Secret.Service.SearchItems "{'server': 'pim66-fixture.test', 'user': 'pimlab'}")
printf '%s\n' "$items"
expected="(<'pimlab@pim66-fixture.test:443/PIM66 Local DAV'>,)"
match=0
for item in $(printf '%s\n' "$items" | grep -oE '/org/freedesktop/secrets/collection/[a-zA-Z0-9_/]+'); do
    label=$(as_session gdbus call --session --dest org.freedesktop.secrets --object-path "$item" \
        --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Item Label)
    if [ "$label" = "$expected" ]; then
        printf '%s\n' "$label"
        match=$((match+1))
    fi
done
test "$match" -eq 1
as_session gio mount -u "$uri"
