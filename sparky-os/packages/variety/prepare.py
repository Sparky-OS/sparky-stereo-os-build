#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: the autostart entry of a new account in Debian's packaging of Variety.
Each replaces one exact text; a packaging that no longer has it stops the recipe."""
from pathlib import Path
import sys

debian = Path(sys.argv[1]) / 'debian'


def replace(name, old, new):
    text = (debian / name).read_text()
    if text.count(old) != 1:
        sys.exit(f'debian/{name} has {text.count(old)} times, not once: {old!r}')
    (debian / name).write_text(text.replace(old, new))


# a new account starts Variety at its first login; an account that exists keeps what it has
with (debian / 'variety.install').open('a') as stream:
    stream.write('skel/autostart/variety.desktop etc/skel/.config/autostart\n')
