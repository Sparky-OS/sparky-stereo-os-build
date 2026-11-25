#!/bin/bash
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
phase=$1
dpkg-divert --list | sort > "/run/pim66-diversions-$phase"
for pkg in gnome-keyring libpam-gnome-keyring kwallet6 libpam-kwallet5; do
    debsums -s "$pkg"
    printf '%s %s files=match\n' "$phase" "$pkg"
done
for file in /usr/share/pam-configs/gnome-keyring /usr/share/dbus-1/services/org.freedesktop.secrets.service; do
    sha256sum "$file"
    test -z "$(dpkg-divert --list "$file")"
done
if [ "$phase" != before ]; then
    cmp /run/pim66-diversions-before "/run/pim66-diversions-$phase"
    printf '%s diversion-list=unchanged\n' "$phase"
fi
