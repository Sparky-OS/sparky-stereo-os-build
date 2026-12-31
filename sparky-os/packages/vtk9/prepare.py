#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: VTK's debug information compressed in the objects and the linked files (Debian's own amd64 build needed
32.5 GB, most of it debug information); dh_strip moves it into the -dbgsym packages as before, and the installed files are the
same files. The flags come after debian/rules' own additions, which other architectures have."""
from pathlib import Path
import sys

path = Path(sys.argv[1]) / 'debian/rules'
text = path.read_text()
old = 'nojava_archs=hppa\n'
if text.count(old) != 1:
    sys.exit(f'debian/rules has {text.count(old)} times, not once: {old!r}')
path.write_text(text.replace(old, 'export DEB_CFLAGS_MAINT_APPEND = -gz=zstd\nexport DEB_CXXFLAGS_MAINT_APPEND = -gz=zstd\n'
                             'export DEB_LDFLAGS_MAINT_APPEND = -Wl,--compress-debug-sections=zstd\n\n' + old))
