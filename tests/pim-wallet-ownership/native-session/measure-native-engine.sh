#!/bin/bash
# Exercise KDE's own force_run and native socket handoff in the disposable guest.
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
case "$1" in
    setup)
        profile=$2
        case "$profile" in login|sshd) ;; *) exit 2;; esac
        original=/etc/pam.d/$profile
        cp "$original" "/run/pim66-$profile.pam"
        sed -i '/pam_kwallet5\.so/d' "$original"
        if ! grep -Eq '^[[:space:]]*auth[[:space:]].*pam_kwallet5[.]so' /etc/pam.d/common-auth; then
            sed -i '/^@include[[:space:]]\+common-auth[[:space:]]*$/a auth optional pam_kwallet5.so' "$original"
            grep -q '^auth optional pam_kwallet5.so$' "$original"
        fi
        option=force_run
        if test "${3:-}" = missing; then
            option+=' socketPath=/run/pim66-wallet-socket-missing'
        fi
        printf 'session optional pam_kwallet5.so %s\n' "$option" >> "$original"
        diff -u "/run/pim66-$profile.pam" "$original" || test "$?" -eq 1
        ;;
    handoff)
        login_id=${2:-}
        if [ -z "$login_id" ]; then
            login_id=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && /tty3/ {print $1; exit}')
        fi
        loginctl show-session "$login_id" -p Service -p Type -p TTY -p TimestampMonotonic
        deadline=$(( $(date -u +%s) + 20 ))
        while test "$(date -u +%s)" -lt "$deadline"; do
            test ! -S "$runtime/kwallet5.socket" || break
            sleep .2
        done
        journalctl -b --no-pager -o short-monotonic | grep -E 'pam_kwallet5\(|gkr-pam:' | tail -16 || :
        test -S "$runtime/kwallet5.socket" || { echo 'native_socket=missing'; exit 3; }
        echo 'native_socket=available'
        helper=$(dpkg-query -L libpam-kwallet-common | grep '/pam_kwallet_init$')
        test -x "$helper"
        printf 'native_handoff_helper=%s\n' "$helper"
        start=$(date -u +%s%3N)
        client env XDG_SESSION_ID="$login_id" PAM_KWALLET5_LOGIN="$runtime/kwallet5.socket" \
            QT_QPA_PLATFORM=offscreen QT_LOGGING_RULES='kf.wallet.ksecretd.debug=true' \
            timeout 4s "$helper" </dev/null
        for tick in $(seq 35); do
            if client busctl --user status "$compat" >/dev/null 2>&1; then break; fi
            sleep .2
        done
        printf 'native_handoff_ms=%s\n' "$(( $(date -u +%s%3N) - start ))"
        owner "$compat" /usr/bin/ksecretd
        locked "$compat" kdewallet false || :
        ;;
    *) exit 2;;
esac
