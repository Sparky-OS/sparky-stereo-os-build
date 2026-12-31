#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: the dependencies Jmol's 3D area needs in Debian's packaging.
Each replaces one exact text; a packaging that no longer has it stops the recipe."""
from pathlib import Path
import sys

debian = Path(sys.argv[1]) / 'debian'


def replace(name, old, new):
    text = (debian / name).read_text()
    if text.count(old) != 1:
        sys.exit(f'debian/{name} has {text.count(old)} times, not once: {old!r}')
    (debian / name).write_text(text.replace(old, new))


# the jar loads both libraries through JNA when the display becomes a 3D area (Stereo3D.java); shlibs cannot see that
replace('control', 'Section: java\nDepends: ${java:Depends}\n',
        'Section: java\nDepends: ${java:Depends},\n         libstereo-declare1 (>= 1.7.0),\n         libx11-6\n')
# the Display menu's "3D display settings..." runs kcmshell6 (libkf6kcmutils-bin) with KScreen's page (kcm_kscreen, in
# kscreen); kde-cli-tools (kscreen depends on it too)
replace('control', 'Depends: default-jre,\n         libjmol-java (= ${binary:Version})\n',
        'Depends: default-jre,\n         kde-cli-tools,\n         kscreen,\n         libkf6kcmutils-bin,\n'
        '         libjmol-java (= ${binary:Version})\n')
