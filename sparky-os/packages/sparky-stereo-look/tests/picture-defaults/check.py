#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: on an image with sparky-stereo-look installed, every picture type Qt's image readers
# take opens in Gwenview. Fails when such a type has another default or none, and when the image's readers take a type
# picture-defaults/readers.txt lacks (a new reader arrived: run picture-defaults/make.py with the new list).
# Usage: check.py READERS DEFAULTS ALIASES TYPES [SHIPPED_READERS]
#   READERS   media-probe --readers on the image (skill stereo-proof-rig, scripts/media-types)
#   ALIASES, TYPES  the image's /usr/share/mime/aliases and /usr/share/mime/types
#   DEFAULTS  media-probe --defaults application/x-krita application/x-iff application/x-navi-animation on the image, as
#             the person (TYPE, the default program's desktop name or -, the number of programs)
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
    if len(argv) < 4:
        print("Usage: check.py READERS DEFAULTS ALIASES TYPES [SHIPPED_READERS]", file=sys.stderr)
        return 2
    readers, unknown = make.canonical(make.read_readers(argv[0]), argv[2], argv[3])
    for n in unknown:
        print(f"INFO {n}: the readers take it and the MIME database does not know it (no file has this type)")
    shipped = make.read_readers(argv[4] if len(argv) > 4 else os.path.join(HERE, "..", "..", "picture-defaults", "readers.txt"))
    with open(os.path.join(HERE, "..", "..", "default", "xdg", "kde-mimeapps.list"), encoding="utf-8") as f:
        _, given = make.own_lines(f.read())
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
    for t in sorted(set(make.picture_types(readers, given)) - set(shipped)):
        print(f"FAIL {t}: the image's readers take it and readers.txt lacks it")
        failed += 1
    print(f"{'FAILED' if failed else 'ALL PASS'}: {failed} of {len(make.picture_types(readers, given))} picture types")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
