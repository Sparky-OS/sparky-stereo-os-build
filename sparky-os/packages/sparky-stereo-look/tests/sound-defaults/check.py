#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: on an image with sparky-stereo-look installed, every sound type opens in the program
# sound-defaults/ gives it: Elisa for the types it plays (elisa.txt), the program of others.txt, VLC Stereo for the rest.
# Fails when such a type has another default or none, when the image's MIME database has a sound type types.txt lacks (a
# new type arrived: run sound-defaults/make.py --types and the rows of skill kde-desktop-defaults, media-file-types.md),
# when the edition's own sound types (sparky-stereo-sound.xml) are not in the image's database, and when a type that is
# not a sound reaches one of these programs through a parent the sound block names.
# Usage: check.py TYPES SUBCLASSES DEFAULTS MIMEAPPS
#   TYPES, SUBCLASSES  the image's /usr/share/mime/types and subclasses
#   DEFAULTS  media-probe --defaults over every type of sound-defaults/types.txt on the image, as the person (TYPE, the
#             default program's desktop name or -, the number of programs; skill stereo-proof-rig, scripts/media-types)
#   MIMEAPPS  the image's /etc/xdg/kde-mimeapps.list (the one installed, not the recipe's)
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("sound_make", os.path.join(HERE, "..", "..", "sound-defaults", "make.py"))
make = importlib.util.module_from_spec(spec)
spec.loader.exec_module(make)


def main(argv):
    if len(argv) < 4:
        print("Usage: check.py TYPES SUBCLASSES DEFAULTS MIMEAPPS", file=sys.stderr)
        return 2
    types, elisa, others = make.lists()
    image = make.sound_types(argv[0], [])
    with open(argv[0], encoding="utf-8") as f:
        known = {t.strip() for t in f if t.strip()}
    with open(argv[3], encoding="utf-8") as f:
        installed = f.read()
    _, given = make.pm.own_lines(installed, make.BEGIN, make.END)
    defaults = {}
    with open(argv[2], encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                defaults[parts[0]] = parts[1]
    failed = 0
    for t in sorted(set(image) - set(types)):
        print(f"FAIL {t}: a sound type of the image's MIME database that types.txt lacks")
        failed += 1
    for t in make.sound_types(os.devnull, make.EDITION_XML):
        if t not in known:
            print(f"FAIL {t}: the edition's sound type is not in the image's MIME database (sparky-stereo-sound.xml not installed)")
            failed += 1
    made = make.choices(types, elisa, others, given)
    for t, program in made:
        want = program[: -len(".desktop")]
        got = defaults.get(t)
        if got is None:
            print(f"FAIL {t}: not asked (give media-probe --defaults every type of types.txt)")
            failed += 1
        elif got != want:
            print(f"FAIL {t}: opens in {got if got != '-' else 'nothing'}, not {want}")
            failed += 1
        else:
            print(f"PASS {t}: {want}")
    for t in sorted(set(types) & set(given)):
        print(f"INFO {t}: given by another line of the file ({given[t]})")
    # a type that is not a sound must not reach these programs through a parent the sound block names (as AIFC reached
    # Gwenview through application/x-iff before the picture defaults left that container out)
    parents = {}
    with open(argv[1], encoding="utf-8") as f:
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
    named = {t for t, _ in made}
    programs = {p[: -len(".desktop")] for _, p in made}
    for t, got in sorted(defaults.items()):
        if t in named or got not in programs or t.startswith("audio/"):
            continue
        via = sorted(ancestors(t) & named)
        if via:
            print(f"FAIL {t}: not a sound and opens in {got} through {', '.join(via)}")
            failed += 1
    print(f"{'FAILED' if failed else 'ALL PASS'}: {failed} of {len(made)} sound types")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
