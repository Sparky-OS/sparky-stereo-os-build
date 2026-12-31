#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: the changes the 3D viewer's stereo pair and the Lean Code gate need in Debian's packaging of KiCad.
Each replaces one exact text; a packaging that no longer has it stops the recipe."""
from pathlib import Path
import sys

debian = Path(sys.argv[1]) / 'debian'


def replace(name, old, new):
    text = (debian / name).read_text()
    if text.count(old) != 1:
        sys.exit(f'debian/{name} has {text.count(old)} times, not once: {old!r}')
    (debian / name).write_text(text.replace(old, new))


# the depth limits come from the desktop through this library
replace('control', ' libssl-dev,\n', ' libssl-dev,\n libstereo-declare-dev (>= 1.11.0),\n')
# The binary targets run without fakeroot: the Lean Code gate starts the package's programs under bubblewrap, which
# cannot map its user under fakeroot's LD_PRELOAD ("bwrap: setting up uid map: Operation not permitted"). Debian's rules
# change no owner (only modes, in dh_fixperms), and dpkg-deb gives every file root:root as before.
replace('control', 'Rules-Requires-Root: binary-targets\n', 'Rules-Requires-Root: no\n')
# KiCad's QA test programs (qa/, KICAD_BUILD_QA_TESTS, default ON) are built by Debian's rules even under nocheck, are never
# run here and install nothing (qa/ has no install() rule); without them the build tree is far smaller.
replace('rules', '\t-DKICAD_BUILD_I18N=ON \\\n', '\t-DKICAD_BUILD_I18N=ON \\\n\t-DKICAD_BUILD_QA_TESTS=OFF \\\n')
# The debug information is kept, compressed in the objects and the linked files (most of the build tree is debug
# information); dh_strip moves it into kicad-dbgsym compressed as before, and the installed files are the same files.
hardening = 'export DEB_BUILD_MAINT_OPTIONS = hardening=+all\n'
replace('rules', hardening, hardening + 'export DEB_CFLAGS_MAINT_APPEND = -gz=zstd\nexport DEB_CXXFLAGS_MAINT_APPEND = -gz=zstd\n'
        'export DEB_LDFLAGS_MAINT_APPEND = -Wl,--compress-debug-sections=zstd\n')
