#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: Blender's scripts moved from the package blender to blender-data in Debian's 5.2, so their authored texts are in the companion
blender-data-lc-hr and no longer in blender-lc-hr. The new companion breaks and replaces the earlier one (Debian Policy 7.6), and an empty blender-lc-hr
depends on it: apt installs a package under a new name at an upgrade only when something the machine has depends on it."""
import json
from pathlib import Path
import re
import sys

debian = Path(sys.argv[1]) / 'debian'
control = debian / 'control'
text = control.read_text()
if re.search(r'^Package: .*-lc-hr$', text, re.M) or 'usr/share/blender' not in (debian / 'blender-data.install').read_text():
    sys.exit('debian/control or debian/blender-data.install is not as this change expects: read where the scripts are installed now')
moved = 'blender-lc-hr (<< 5.2.3)'
(debian / 'sparky-lean-companion-relations.json').write_text(
    json.dumps({'blender-data': {'Breaks': moved, 'Replaces': moved}}, indent=1) + '\n')
control.write_text(text.rstrip('\n') + '''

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
