#!/bin/bash
set -euo pipefail
sh /run/https-only-apt.sh
export DEBIAN_FRONTEND=noninteractive
apt-get -o APT::Update::Error-Mode=any update
apt-get -yq --no-install-recommends install build-essential qt6-base-dev qtkeychain-qt6-dev libsignon-qt6-dev signond-dev
cd /bench
apt-get download ca-certificates
qt=/usr/include/x86_64-linux-gnu/qt6
g++ -std=c++17 -fPIC -I"$qt" -I"$qt/QtCore" -I/usr/include/signon-qt6 \
    /rig/measure-wallet-apis.cpp -o measure-wallet-apis -lQt6Core -lsignon-qt6 -lqt6keychain
g++ -std=c++17 -fPIC -I"$qt" -I"$qt/QtCore" -I/usr/include/signon-extension \
    /rig/measure-signon-token.cpp -o measure-signon-token -lQt6Core -lsignon-extension
chown "${PIM66_UID:?}:${PIM66_GID:?}" measure-wallet-apis measure-signon-token ./*.deb
