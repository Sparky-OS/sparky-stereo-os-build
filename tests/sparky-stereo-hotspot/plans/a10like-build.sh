#!/bin/bash
# Row 1016, continuation 5: a machine like the A10 as the review describes it: Debian testing before its ppp 2.5.5
# transition (snapshot.debian.org, testing of 2026-11-01: network-manager, ppp 2.5.2 and Steam's 32-bit set, so
# libnm0:i386), with network-manager-sstp built for ppp 2.5.2 from Debian 13 trixie (testing had dropped it; a machine
# keeps what it installed before); then today's testing with "apt-get upgrade" (no removal), as a machine kept up to date. Prints what it has; the plan runs on the committed image (a10like-plan.sh).
set -eu
sh /run/https-only-apt.sh >/dev/null
dpkg --add-architecture i386
mv /etc/apt/sources.list.d/debian.sources /root/debian.sources.today
printf 'Types: deb\nURIs: https://snapshot.debian.org/archive/debian/20261101T000000Z\nSuites: testing\nComponents: main contrib non-free non-free-firmware\nSigned-By: /usr/share/keyrings/debian-archive-keyring.pgp\n' >/etc/apt/sources.list.d/snapshot.sources
printf 'Types: deb\nURIs: https://deb.debian.org/debian\nSuites: trixie\nComponents: main\nSigned-By: /usr/share/keyrings/debian-archive-keyring.pgp\n' >/etc/apt/sources.list.d/trixie.sources
printf 'Package: *\nPin: release n=trixie\nPin-Priority: 100\n' >/etc/apt/preferences.d/trixie
APT="-o Acquire::Check-Valid-Until=false -o Acquire::Retries=5 -o Acquire::https::Timeout=120"
apt-get $APT -qq update >/tmp/update.log 2>&1 || { tail -20 /tmp/update.log; exit 1; }
# the whole system at that date first (the image is of 2026-11-23: its newer libraries would not pair with that date's
# i386 ones), the snapshot pinned above everything for this step only
printf 'Package: *\nPin: origin snapshot.debian.org\nPin-Priority: 1001\n' >/etc/apt/preferences.d/snapshot
DEBIAN_FRONTEND=noninteractive apt-get $APT -y -q --allow-downgrades dist-upgrade >/tmp/down.log 2>&1 || { tail -20 /tmp/down.log; exit 1; }
echo "steam steam/question select I AGREE" | debconf-set-selections
echo "== testing of 2026-11-01 offers"
apt-cache policy network-manager network-manager-sstp ppp libnm0:i386 | grep -E '^[a-z]|Candidate'
apt-cache show network-manager-sstp/trixie 2>/dev/null | grep -E '^(Version|Depends)' | head -2
DEBIAN_FRONTEND=noninteractive apt-get $APT -y -q install --no-install-recommends network-manager network-manager-sstp ppp steam-libs:i386 >/tmp/a.log 2>&1 || { tail -30 /tmp/a.log; exit 1; }
rm /etc/apt/sources.list.d/snapshot.sources /etc/apt/sources.list.d/trixie.sources /etc/apt/preferences.d/trixie /etc/apt/preferences.d/snapshot; mv /root/debian.sources.today /etc/apt/sources.list.d/debian.sources
sed -i 's/^Components: main$/Components: main contrib non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources
apt-get -qq update >/tmp/update2.log 2>&1 || { tail -20 /tmp/update2.log; exit 1; }
DEBIAN_FRONTEND=noninteractive apt-get -y -q upgrade >/tmp/up.log 2>&1 || { tail -30 /tmp/up.log; exit 1; }
sed -n '/kept back/,/^[0-9]/p' /tmp/up.log
apt-get clean
echo "== installed now"
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' network-manager network-manager-sstp ppp libnm0:amd64 libnm0:i386 steam-libs:i386 sstp-client
dpkg-query -W -f='network-manager-sstp Depends: ${Depends}\n' network-manager-sstp
