#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/11/28
# Copyright 2026 under the GNU GPL3 License
# prepare.py TREE: Debian's bluez 5.88-1 debian/rules has "override_dh_builddeb: dh_builddeb ${skip_packages}", and
# skip_packages is set only on Ubuntu for i386 (-Nbluez-cups); everywhere else the override runs plain dh_builddeb.
# lean.debian_prepare refuses a rules file that overrides dh_builddeb (it adds its own, which builds through
# lean.debhelper), so the override goes, after checking that skip_packages is that Ubuntu i386 case and nothing else.
import re
import sys
from pathlib import Path

rules = Path(sys.argv[1]) / "debian/rules"
text = rules.read_text()
assert re.search(r"^ifeq \(\$\(shell dpkg-vendor --is Ubuntu && echo yes\) \$\(DEB_HOST_ARCH\), yes i386\)\n"
                 r"   skip_packages = -Nbluez-cups\nendif\n", text, re.M), "skip_packages is no longer only Ubuntu's i386 case"
assert text.count("skip_packages") == 3, "skip_packages is used elsewhere"
old = "override_dh_builddeb:\n\tdh_builddeb ${skip_packages}\n\n"
assert text.count(old) == 1, "the override changed"
rules.write_text(text.replace(old, ""))
print("debian/rules: override_dh_builddeb removed (it ran plain dh_builddeb outside Ubuntu i386)")
