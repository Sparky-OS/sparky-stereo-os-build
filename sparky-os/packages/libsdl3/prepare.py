#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: the Breaks of libsdl3-0. A stereo Wayland window keeps SDL's own viewport, so the surface's size is one eye;
the KWin and the Mesa named here still mapped the two views with a viewport of their own, and a stereo window under them is wrong."""
from pathlib import Path
import sys

path = Path(sys.argv[1]) / 'debian/control'
text = path.read_text()
old = 'Package: libsdl3-0\nArchitecture: any\nMulti-Arch: same\n'
if text.count(old) != 1:
    sys.exit(f'debian/control has {text.count(old)} times, not once: {old!r}')
path.write_text(text.replace(old, old + 'Breaks:\n kwin-wayland (<< 4:6.7.4-2+stereo3d23~),\n libegl-mesa0 (<< 26.1.6-1+stereo3d13~),\n'))
