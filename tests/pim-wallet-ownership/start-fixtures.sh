#!/bin/sh
set -eu
date -u
# The dedicated server container must have only its own connected network.
if awk 'NR > 1 && $2 == "00000000" { found=1 } END { exit !found }' /proc/net/route; then
    echo 'Unexpected default route in the fixture container' >&2
    exit 1
fi
install -d -m 0700 /run/pim66 /run/pim66/radicale \
    /run/pim66/smtp/cur /run/pim66/smtp/new /run/pim66/smtp/tmp
auth=$(cat /bench/fixture-auth)
printf 'pimlab:%s\n' "$auth" > /run/pim66/radicale-users
useradd -m -s /usr/sbin/nologin pimlab
printf 'pimlab:%s\n' "$auth" | chpasswd
unset auth
install -d -o pimlab -g pimlab /home/pimlab/Maildir /home/pimlab/Maildir/cur /home/pimlab/Maildir/new /home/pimlab/Maildir/tmp
cat > /home/pimlab/Maildir/new/pim66-control <<'MAIL'
From: source@pim66-fixture.test
To: pimlab@pim66-fixture.test
Subject: PIM66 local message
Date: Wed, 25 Nov 2026 00:00:00 +0000
Message-ID: <pim66-imap@pim66-fixture.test>

PIM66 inbox receipt.
MAIL
chown pimlab:pimlab /home/pimlab/Maildir/new/pim66-control
cat > /run/pim66/dovecot.conf <<'CONF'
dovecot_config_version = 2.4.0
dovecot_storage_version = 2.4.0
protocols = imap
listen = *
ssl = no
auth_allow_cleartext = yes
mail_driver = maildir
mail_path = ~/Maildir
userdb passwd {
}
passdb pam {
}
CONF
cat > /run/pim66/radicale.conf <<'CONF'
[server]
hosts = 0.0.0.0:5232
[auth]
type = htpasswd
htpasswd_filename = /run/pim66/radicale-users
htpasswd_encryption = plain
[storage]
filesystem_folder = /run/pim66/radicale
CONF
dovecot -F -c /run/pim66/dovecot.conf > /bench/dovecot.log 2>&1 &
imap=$!
radicale --config /run/pim66/radicale.conf > /bench/radicale.log 2>&1 &
dav=$!
python3 -m aiosmtpd -n -l 0.0.0.0:2525 -c aiosmtpd.handlers.Mailbox /run/pim66/smtp > /bench/smtp.log 2>&1 &
smtp=$!
python3 /rig/webdav-fixture.py > /bench/webdav.log 2>&1 &
files=$!
trap 'kill "$imap" "$dav" "$smtp" "$files" 2>/dev/null || :' EXIT INT TERM
sleep 2
for pid in "$imap" "$dav" "$smtp" "$files"; do kill -0 "$pid"; done
printf 'All four fixture daemons started\n'
# Stay attached so Docker propagates termination.
wait "$files"
