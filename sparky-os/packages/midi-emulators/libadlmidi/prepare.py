#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: Debian's libadlmidi with the four emulation cores of restore-emulator-cores.patch and the high-quality
resampler (zita-resampler) switched on, and the cores' terms in debian/copyright."""
from pathlib import Path
import sys

debian = Path(sys.argv[1]) / 'debian'


def change(name, old, new):
    path = debian / name
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit(f'debian/{name} changed: {old!r}')
    path.write_text(text.replace(old, new))


change('rules', '''\t\t-DUSE_ESFMU_EMULATOR=OFF \\
\t\t-DUSE_JAVA_EMULATOR=OFF \\
\t\t-DUSE_MAME_EMULATOR=OFF \\
\t\t-DUSE_OPAL_EMULATOR=OFF
''', '''\t\t-DUSE_ESFMU_EMULATOR=ON \\
\t\t-DUSE_JAVA_EMULATOR=ON \\
\t\t-DUSE_MAME_EMULATOR=ON \\
\t\t-DUSE_OPAL_EMULATOR=ON \\
\t\t-DWITH_HQ_RESAMPLER=ON
''')
change('control', ' cmake,\n', ' cmake,\n libzita-resampler-dev,\n')
with (debian / 'copyright').open('a') as stream:
    stream.write('''
Files:
 src/chips/esfmu/*
Copyright:
 2023, Kagamiin~
 2013-2023, Nuke.YKT
License: LGPL-2.1+

Files:
 src/chips/java/*
Copyright:
 2008, Robson Cozendey <robson@cozendey.com>
License: LGPL-2.1+

Files:
 src/chips/mame/*
Copyright:
 Jarek Burczynski
 Tatsuyuki Satoh
License: GPL-2+

Files:
 src/chips/opal/*
Copyright:
 Shayde of Reality
License: public-domain
 "All source code supplied with RAD is in the public domain."
 (Reality's letter to Vitaly Novichkov, in src/chips/opal/LICENSE.txt; the
 emulator is part of Reality Adlib Tracker.)
''')
