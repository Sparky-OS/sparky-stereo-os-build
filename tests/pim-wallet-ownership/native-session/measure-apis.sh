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
tools=/usr/local/libexec/pim66-bench
install -d -m 0755 "$tools"
for name in measure-wallet-apis measure-signon-token verify-signon-password.py; do
    fetch "$name" "$tools/$name"
    chmod 0755 "$tools/$name"
done
receipt=$(client "$tools/measure-wallet-apis")
printf '%s\n' "$receipt" | grep -v 'test value digest='
id=$(printf '%s\n' "$receipt" | sed -n 's/^SignOn stored identity=//p')
digest=$(printf '%s\n' "$receipt" | sed -n 's/^Synthetic Secret Service test value digest=//p')
test -n "$id" && test -n "$digest"
client "$tools/measure-signon-token" "$(signon_extension)" "$id"
client "$tools/verify-signon-password.py" "$id" "$digest"
