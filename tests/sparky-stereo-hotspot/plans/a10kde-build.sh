#!/bin/bash
# Row 1016, continuation 5: the A10-like machine with the edition's KDE Connect and network applet as the round's set has
# them (the published tree and the round's pool at the edition's pin, deb-multimedia beside Debian as on the image), so the plan of the four staged sources reads as
# it would on the A10 and the station. The stage's own repository is not a source here.
set -eu
sh /run/https-only-apt.sh >/dev/null
printf 'Package: *\nPin: release o=Sparky Stereo OS\nPin-Priority: 1001\n' >/etc/apt/preferences.d/edition
printf 'Types: deb\nURIs: file:/pub\nSuites: mashtabba\nComponents: main\nSigned-By: /run/edition.gpg\n' >/etc/apt/sources.list.d/edition.sources
printf 'Types: deb\nURIs: file:/round\nSuites: ./\nTrusted: yes\n' >/etc/apt/sources.list.d/round.sources
printf 'Types: deb\nURIs: https://www.deb-multimedia.org\nSuites: forky\nComponents: main non-free\nSigned-By: /run/dmo.gpg\n' >/etc/apt/sources.list.d/dmo.sources
apt-get -qq update >/tmp/update.log 2>&1 || { cat /tmp/update.log; exit 1; }
DEBIAN_FRONTEND=noninteractive apt-get -y -q install --no-install-recommends kdeconnect plasma-nm >/tmp/kde.log 2>&1 || { tail -40 /tmp/kde.log; exit 1; }
grep -E '^(Remv|Removing)' /tmp/kde.log || echo "nothing removed"
apt-get clean
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' kdeconnect plasma-nm network-manager libnm0:amd64 libnm0:i386 network-manager-sstp ppp steam-libs:i386
rm /etc/apt/sources.list.d/edition.sources /etc/apt/sources.list.d/round.sources /etc/apt/preferences.d/edition
