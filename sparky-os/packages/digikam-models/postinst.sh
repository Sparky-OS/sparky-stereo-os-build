#!/bin/sh
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
#
# Downloads this package's digiKam model files from KDE while the package is set up (queue row 748), through
# sparky-stereo-apt's model-profilectl: the size is checked before the transfer, each file against its SHA-256, and a
# file is put in place only whole. The problems engine keeps what did not happen, with a Repair that runs the same
# download (as root, through pkexec), and the package stays installed:
# - a metered connection (NetworkManager says so): nothing is downloaded, kept with the size (this row's decision by the
#   main session, not Daniel's words: it protects every install way, also the ones that show no announcement; the control
#   field Sparky-Install-Download-Metered: hold tells apt and Stereo APTus, which say it before the installation);
# - no network, a server error, a file that does not match: kept with model-profilectl's own output.
# Files already in place and whole are not downloaded again (an upgrade or a reinstall).
set -eu
[ "${1:-}" = configure ] || exit 0
PKG=${DPKG_MAINTSCRIPT_PACKAGE:?}
CTL=/usr/lib/sparky-stereo-apt/model-profilectl
REPAIR='["'"$CTL"'","install","'"$PKG"'"]'
# "yes" when files are missing and the connection is metered, with the profile's title and the size still missing
held=$(python3 -I - "$PKG" <<'PYEOF'
import json, os, sys
sys.path.insert(0, '/usr/lib/sparky-stereo-apt')
import sparky_install_downloads as notice
p = json.load(open('/usr/share/sparky-install-models/profiles/%s.json' % sys.argv[1]))
need = sum(f['bytes'] for f in p['files']
           if not os.path.isfile(os.path.join(p['root'], f['file'])) or os.path.islink(os.path.join(p['root'], f['file']))
           or os.path.getsize(os.path.join(p['root'], f['file'])) != f['bytes'])
if need and notice.metered()[0] == 'yes':
    print('yes\t%s\t%s' % (p['title'], notice.human(need)))
PYEOF
) || held=
if [ -n "$held" ]; then
	title=$(printf '%s' "$held" | cut -f2)
	size=$(printf '%s' "$held" | cut -f3)
	sparky-stereo-problems keep --repair "$REPAIR" "$PKG" download LOCAL3 "$title" "$size" || true
	exit 0
fi
sparky-stereo-problems run --repair "$REPAIR" "$PKG" download LOCAL2 -- "$CTL" install "$PKG" || true
exit 0
