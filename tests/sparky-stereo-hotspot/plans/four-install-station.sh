#!/bin/bash
# Row 1016, continuation 7: the same as four-install.sh on a machine like the station: Steam's 32-bit set (so
# libnm0:i386) and no plug-in built for the old ppp (network-manager-sstp purged first, as the station has none)
set -u
sh /run/https-only-apt.sh >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get -y -q purge network-manager-sstp sstp-client >/tmp/purge.txt 2>&1; echo "purge exit $?"
bash /kit/four-install.sh
