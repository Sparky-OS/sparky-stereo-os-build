#!/bin/bash
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
expected=$1
for tick in $(seq 60); do
    if client busctl --user status org.kde.plasmashell >/dev/null 2>&1; then break; fi
    sleep 1
done
owner org.kde.plasmashell /usr/bin/plasmashell
owner "$public" "$expected"
printf 'Active seat and boot routes\n'
loginctl list-sessions --no-legend
ip -4 route show
client systemctl --user show -p Id -p Result -p ActiveState -p ConditionResult \
    sparky-wallet-provider.service gnome-keyring-daemon.socket gnome-keyring-daemon.service plasma-kwallet-pam.service
if [ "$expected" = /usr/bin/ksecretd ]; then
    locked "$public" kdewallet false
else
    locked "$public" login false
    owner "$compat" /usr/bin/ksecretd
    locked "$compat" kdewallet false
fi
