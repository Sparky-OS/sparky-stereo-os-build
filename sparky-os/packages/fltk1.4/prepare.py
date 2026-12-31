#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: Debian keeps all its FLTK changes in one generated patch (debian/patches/debian-changes, the option
single-debian-patch). Without that option it stays an ordinary patch of the series, and ours stands beside it with its own header."""
from pathlib import Path
import sys

options = Path(sys.argv[1]) / 'debian/source/options'
if options.read_text().split() != ['single-debian-patch']:
    sys.exit('debian/source/options changed')
options.unlink()
