#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: two changes to Debian's packaging of Blender.

The Python modules Blender's own scripts import: Debian's two changes in packaging/ are applied. Each is looked for in Debian's control
first, and the build stops when Debian's package names those modules itself, because the change can then go from this recipe.

The companion of Blender's scripts: they moved from the package blender to blender-data in Debian's 5.2, so their authored texts are in
the companion blender-data-lc-hr and no longer in blender-lc-hr. The new companion breaks and replaces the earlier one (Debian Policy 7.6),
and an empty blender-lc-hr depends on it: apt installs a package under a new name at an upgrade only when something the machine has
depends on it."""
import json
from pathlib import Path
import re
import subprocess
import sys

CARRIED = (('python3-numpy.patch', ('python3-numpy',)),
           ('python3-cattr-requests.patch', ('python3-cattr', 'python3-requests')))

debian = Path(sys.argv[1]) / 'debian'
control = debian / 'control'


def depends():
    """The package names in the Depends field of the binary package blender."""
    stanza = re.search(r'^Package: blender\n(?:.+\n)*', control.read_text(), re.M)
    field = stanza and re.search(r'^Depends:((?:.*\n)(?:[ \t].*\n)*)', stanza.group(0), re.M)
    if not field:
        sys.exit('debian/control has no Depends of the package blender: read where Debian names its dependencies now')
    return {part.split()[0].split(':')[0] for part in re.split(r'[,|]', field.group(1)) if part.strip()}


text = control.read_text()
if re.search(r'^Package: .*-lc-hr$', text, re.M) or 'usr/share/blender' not in (debian / 'blender-data.install').read_text():
    sys.exit('debian/control or debian/blender-data.install is not as this change expects: read where the scripts are installed now')

named = depends()
for patch, names in CARRIED:
    there = [n for n in names if n in named]
    if len(there) == len(names):
        sys.exit(f"Debian's own blender depends on {' and '.join(names)} now: packaging/{patch} can go from this recipe.")
    if there:
        sys.exit(f"Debian's own blender depends on {' and '.join(there)} but not on all of {', '.join(names)}: read packaging/{patch} again.")
for patch, names in CARRIED:
    subprocess.run(['patch', '-p1', '--fuzz=0', '--no-backup-if-mismatch', '-d', sys.argv[1],
                    '-i', str(Path(__file__).resolve().parent / 'packaging' / patch)], check=True)
missing = {n for _, names in CARRIED for n in names} - depends()
if missing:
    sys.exit(f"the changes of packaging/ were applied and blender still does not depend on {', '.join(sorted(missing))}")

moved = 'blender-lc-hr (<< 5.2.3)'
(debian / 'sparky-lean-companion-relations.json').write_text(
    json.dumps({'blender-data': {'Breaks': moved, 'Replaces': moved}}, indent=1) + '\n')
control.write_text(control.read_text().rstrip('\n') + '''

Package: blender-lc-hr
Architecture: any
Multi-Arch: same
Section: oldlibs
Depends: blender-data-lc-hr (= ${source:Version}),
         ${misc:Depends}
Description: transitional package for blender-data-lc-hr
 The authored text of Blender's scripts is in blender-data-lc-hr, beside the
 scripts themselves. This package is empty and can be removed.
''')
