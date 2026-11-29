#!/bin/bash
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
case "$1" in
    install)
        bash /run/pim66-native-tests/measure-lifecycle.sh before
        fetch wallet-session.deb /run/wallet-session.deb
        printf '%s  %s\n' "$2" /run/wallet-session.deb | sha256sum --check
        dpkg -i /run/wallet-session.deb
        dpkg-query -W sparky-stereo-wallet-session
        bash /run/pim66-native-tests/measure-lifecycle.sh installed
        ;;
    remove)
        dpkg --purge sparky-stereo-wallet-session
        bash /run/pim66-native-tests/measure-lifecycle.sh removed
        ;;
    relogin)
        loginctl terminate-user "$uid"
        systemctl --no-block stop "user@$uid.service"
        for tick in $(seq 90); do
            if ! test -S "$runtime/bus" && ! systemctl is-active --quiet "user@$uid.service"; then
                break
            fi
            sleep 1
        done
        test ! -S "$runtime/bus"
        ! systemctl is-active --quiet "user@$uid.service"
        echo 'Previous user bus stopped.'
        systemctl --no-block restart sddm.service
        ;;
    seed)
        if ! command -v update-ca-certificates >/dev/null; then
            fetch ca-certificates.deb /run/ca-certificates.deb
            dpkg -i /run/ca-certificates.deb
        fi
        fetch fixture-cert.pem /usr/local/share/ca-certificates/pim66.crt
        update-ca-certificates
        fetch gvfs-mount.py /run/pim66-gvfs.py
        fetch measure-gvfs.sh /run/pim66-gvfs.sh
        fetch vlc-keystore.py /run/pim66-vlc.py
        fetch pinentry-cache.py /run/pim66-pinentry.py
        sh /run/pim66-gvfs.sh seed
        client /usr/bin/python3 /run/pim66-vlc.py --save-test-password /run/pim66-fixture-auth
        ;;
    pinentry)
        plasma=$(pgrep -u "$uid" -x plasmashell | head -1)
        display=$(tr '\0' '\n' < "/proc/$plasma/environ" | sed -n 's/^DISPLAY=//p')
        wayland=$(tr '\0' '\n' < "/proc/$plasma/environ" | sed -n 's/^WAYLAND_DISPLAY=//p')
        client env DISPLAY="$display" WAYLAND_DISPLAY="$wayland" \
            /usr/bin/python3 /run/pim66-pinentry.py seed /run/pim66-fixture-auth \
            </dev/null >/run/pim66-pinentry.out 2>&1 &
        for tick in $(seq 28); do
            if client busctl --user status org.gnome.keyring.SystemPrompter >/dev/null 2>&1; then sleep 4; exit; fi
            sleep 1
        done
        exit 1
        ;;
    credential-reuse)
        wallet_apps
        ;;
    select)
        preference "$2" | grep -Fx "$2"
        ;;
    fault)
        fault=$2
        client /usr/bin/python3 /run/pim66-native-tests/fault.py "$fault"
        original_digests > /run/pim66-fault-before
        wallet_items() {
            dbus_call "$compat" --object-path "$root/collection/kdewallet" \
                --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Items
        }
        initial_items=$(wallet_items)
        system_status=0
        client systemctl --user start sparky-wallet-carry.service || system_status=$?
        test "$system_status" -ne 0
        problem "$3"
        owner "$public" /usr/bin/gnome-keyring-daemon
        original_digests > /run/pim66-fault-after
        cmp /run/pim66-fault-before /run/pim66-fault-after
        cat /run/pim66-fault-after
        echo 'original digests unchanged'
        test "$(wallet_items)" = "$initial_items"
        echo 'wallet item list unchanged'
        ;;
    clear-fault)
        client /usr/bin/python3 /run/pim66-native-tests/fault.py delete
        ;;
    recover)
        session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" { print $1; exit }')
        test -n "$session"
        original_digests > /run/pim66-carry-before
        retry
        loginctl show-session "$session" -p Service -p Class -p State
        owner "$public" /usr/bin/gnome-keyring-daemon
        problem none
        original_digests > /run/pim66-carry-after
        cmp /run/pim66-carry-before /run/pim66-carry-after
        test -s /home/pimrig/.local/state/sparky-stereo-wallet-session/carried
        printf 'Original store verified within the same login.\n'
        journalctl -b -o cat --no-pager | grep -F 'Sparky Wallet carry verified 3 new items.'
        ;;
    already-carried)
        original_digests > /run/pim66-after-relogin
        cmp /run/pim66-carry-before /run/pim66-after-relogin
        test "$(journalctl -b -o cat --no-pager | grep -c '^Sparky Wallet carry verified')" -eq 1
        problem none
        wallet_apps
        ;;
    *) exit 2 ;;
esac
