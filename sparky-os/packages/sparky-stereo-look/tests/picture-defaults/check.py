#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: on an image with sparky-stereo-look installed, every picture type Qt's image readers
# take opens in Gwenview. Fails when such a type has another default or none, and when the image's readers take a type
# picture-defaults/readers.txt lacks (a new reader arrived: run picture-defaults/make.py with the new list).
# Fails too when a type that is not a picture (a sound or a film) opens in Gwenview.
# Usage: check.py READERS DEFAULTS ALIASES TYPES SUBCLASSES MIMEAPPS [SHIPPED_READERS]
#   READERS   media-probe --readers on the image (skill stereo-proof-rig, scripts/media-types)
#   ALIASES, TYPES, SUBCLASSES  the image's /usr/share/mime/aliases, types and subclasses
#   DEFAULTS  media-probe --defaults application/x-krita application/x-iff application/x-navi-animation on the image, as
#             the person (TYPE, the default program's desktop name or -, the number of programs)
#   MIMEAPPS  the image's /etc/xdg/kde-mimeapps.list (the one installed, not the recipe's)
#   SHIPPED_READERS  default: picture-defaults/readers.txt of this recipe
# Created by Daniel Ramos (Capitain Jack) 2026/12/06
# Copyright 2026 under the GNU GPL3 License
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("make", os.path.join(HERE, "..", "..", "picture-defaults", "make.py"))
make = importlib.util.module_from_spec(spec)
spec.loader.exec_module(make)


def main(argv):
    if len(argv) < 6:
        print("Usage: check.py READERS DEFAULTS ALIASES TYPES SUBCLASSES MIMEAPPS [SHIPPED_READERS]", file=sys.stderr)
        return 2
    readers, left = make.canonical(make.read_readers(argv[0]), argv[2], argv[3], argv[4])
    for n in left:
        print(f"INFO {n}: the readers take it; unknown to the MIME database or a container with non-picture sub-classes")
    shipped = make.read_readers(argv[6] if len(argv) > 6 else os.path.join(HERE, "..", "..", "picture-defaults", "readers.txt"))
    with open(argv[5], encoding="utf-8") as f:
        installed = f.read()
    _, given = make.own_lines(installed)
    made = set()
    inside = False
    for line in installed.splitlines():
        inside = (inside or line == make.BEGIN) and line != make.END
        if inside and "=" in line and not line.startswith("#"):
            made.add(line.split("=", 1)[0])
    defaults = {}
    with open(argv[1], encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                defaults[parts[0]] = parts[1]
    failed = 0
    for t in make.picture_types(readers, given):
        got = defaults.get(t)
        if got is None:
            print(f"FAIL {t}: not asked (add it to the --defaults line)")
            failed += 1
        elif got != make.VIEWER[: -len(".desktop")]:
            print(f"FAIL {t}: opens in {got}, not Gwenview")
            failed += 1
        else:
            print(f"PASS {t}")
    # a sound or film type must not reach Gwenview through a parent this file names outside image/ (as AIFC did
    # through application/x-iff); one that inherits an image/ type KDE already gave Gwenview is only reported
    parents = {}
    with open(argv[4], encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                parents.setdefault(parts[0], set()).add(parts[1])
    def ancestors(t, seen=None):
        seen = set() if seen is None else seen
        for p in parents.get(t, ()):
            if p not in seen:
                seen.add(p)
                ancestors(p, seen)
        return seen
    named = {t for t in made if not t.startswith("image/")}
    for t, got in sorted(defaults.items()):
        if got != make.VIEWER[: -len(".desktop")] or t.startswith("image/") or t in named:
            continue
        via = sorted(ancestors(t) & named)
        if via:
            print(f"FAIL {t}: not a picture and opens in Gwenview through {', '.join(via)}")
            failed += 1
        else:
            print(f"INFO {t}: not a picture and opens in Gwenview through KDE's own order (not this file)")
    for t in sorted(set(make.picture_types(readers, given)) - set(shipped)):
        print(f"FAIL {t}: the image's readers take it and readers.txt lacks it")
        failed += 1
    print(f"{'FAILED' if failed else 'ALL PASS'}: {failed} of {len(make.picture_types(readers, given))} picture types")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
