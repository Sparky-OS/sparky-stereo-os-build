#!/bin/bash
set -euo pipefail
source /run/pim66-native-tests/guest-session.sh
owner org.kde.plasmashell /usr/bin/plasmashell
owner "$public" /usr/bin/ksecretd
locked "$public" kdewallet false
value=$(openssl rand -hex 12)
printf '%s' "$value" | client timeout 8 secret-tool store --label='PIM66 first login control' pim66-case first-login
test "$(client timeout 8 secret-tool lookup pim66-case first-login)" = "$value"
unset value
echo 'Secret Service read-back matches without a second prompt'
for name in measure-wallet-apis measure-signon-token verify-signon-password.py; do
    fetch "$name" "/run/$name"
    chmod 0755 "/run/$name"
done
receipt=$(client /run/measure-wallet-apis)
printf '%s\n' "$receipt" | grep -v 'test value digest='
id=$(printf '%s\n' "$receipt" | sed -n 's/^SignOn stored identity=//p')
digest=$(printf '%s\n' "$receipt" | sed -n 's/^Synthetic Secret Service test value digest=//p')
test -n "$id" && test -n "$digest"
client /run/measure-signon-token "$(signon_extension)" "$id"
client /run/verify-signon-password.py "$id" "$digest"
