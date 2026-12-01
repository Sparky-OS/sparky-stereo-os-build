#!/bin/bash
# Row 1016, continuation 7: the four sources of the successor (sparky-stereo-hotspot 0.1.6, plasma-nm +stereo3d5, the
# edition's network-manager, kdeconnect +stereo3d5) on a machine like the A10 with the round's set: apt's plans, then
# the real install of the four together, every Inst and Remv line read, dpkg's audit, the versions and the new files.
set -u
bash /kit/a10like-plan.sh
echo "== the real install of the four"
DEBIAN_FRONTEND=noninteractive apt-get -y install sparky-stereo-hotspot plasma-nm network-manager kdeconnect >/tmp/install.txt 2>&1; echo "exit $?"
grep -E '^(Inst|Remv|Removing|The following packages will be REMOVED)' /tmp/install.txt | head -20 || true
grep -E '^[0-9]+ upgraded' /tmp/install.txt
echo "Remv lines: $(grep -c -E '^(Remv|Removing) ' /tmp/install.txt)"
echo "dpkg --audit: $(dpkg --audit | wc -l) lines"
dpkg-query -W -f='${Package}:${Architecture} ${Version}\n' sparky-stereo-hotspot plasma-nm network-manager libnm0:amd64 libnm0:i386 kdeconnect kdeconnect-libs
ls -l /usr/lib/systemd/system/NetworkManager.service.d/sparky-stereo-hotspot.conf /usr/lib/systemd/system-sleep/sparky-stereo-hotspot | cut -c1-140
