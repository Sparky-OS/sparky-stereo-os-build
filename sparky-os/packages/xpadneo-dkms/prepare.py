#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: Debian's preinst takes the earlier driver out of DKMS before its source leaves the disk, but it reads the version from the second
comma field of `dkms status`. DKMS 3 prints "hid-xpadneo/0.10.0+git3879ba0, 7.3.7-stereo3d19, x86_64: installed": that field is the kernel, so the
record stayed, and the new package's configure step then ended with "Could not locate dkms.conf file". The version stands between the slash and the
first comma or colon."""
from pathlib import Path
import sys

preinst = Path(sys.argv[1]) / 'debian/xpadneo-dkms.preinst.in'
old = "dkms status -m ${PACKAGE_NAME} 2>/dev/null | cut -d',' -f2 | cut -d':' -f1 | tr -d ' ' | sort -u"
new = "dkms status -m ${PACKAGE_NAME} 2>/dev/null | sed -n \"s|^${PACKAGE_NAME}/\\([^,:]*\\)[,:].*|\\1|p\" | sort -u"
text = preinst.read_text()
if text.count(old) != 1:
    sys.exit("debian/xpadneo-dkms.preinst.in no longer reads dkms status as it did: check whether Debian has the correction")
preinst.write_text(text.replace(old, new))
