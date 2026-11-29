#!/bin/bash
set -euo pipefail
sh /run/https-only-apt.sh
export DEBIAN_FRONTEND=noninteractive
apt-get -o APT::Update::Error-Mode=any update
apt-get -yq --no-install-recommends install python3 openssl iproute2 python3-pil tesseract-ocr tesseract-ocr-eng
umask 077
openssl rand -hex 12 > /bench/fixture-auth
openssl req -quiet -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=pim66-fixture.test \
    -addext subjectAltName=DNS:pim66-fixture.test -keyout /bench/fixture-key.pem -out /bench/fixture-cert.pem
chmod 644 /bench/fixture-cert.pem
chown "${PIM66_UID:?}:${PIM66_GID:?}" /bench/fixture-auth /bench/fixture-cert.pem
mkdir -m 0755 /run/pim66-public
