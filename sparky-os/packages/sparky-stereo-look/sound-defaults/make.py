#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: the sound defaults of default/xdg/kde-mimeapps.list, made from measured lists.
# A sound file opens in a program with a window that plays it (the main session's default, 2026-12-06, set by measurement:
# a person changes it in System Settings, File Associations, or with Open With): Elisa for the types it plays
# (elisa.txt, each measured in the rig: opened in Elisa on a fresh image and its tone recorded), the program others.txt
# names for a type neither Elisa nor VLC Stereo plays and another program with a window on the image does, and VLC Stereo
# for every other sound type of the MIME database (types.txt), where VLC itself says what it cannot play. A type the file
# already gives to a program by another line keeps that line. Each program is also added to the type
# ([Added Associations]), as the File Associations page writes it, since the desktop files list fewer types.
# Usage: make.py [--check] [MIMEAPPS]   --check: exit 1 when MIMEAPPS is not what the lists give (nothing written)
#        make.py --types TYPES [XML...]   print the sound types of the image's MIME database (/usr/share/mime/types):
#            every audio/ type, the CUE sheet (application/x-cue), and the types of the edition's MIME files XML
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
import importlib.util
import os
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("picture_make", os.path.join(HERE, "..", "picture-defaults", "make.py"))
pm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pm)

PLAYER = "org.kde.elisa.desktop"
REST = "vlc-stereo.desktop"
BEGIN = "# BEGIN sound defaults: made by sound-defaults/make.py from sound-defaults/types.txt, elisa.txt and others.txt; do not edit by hand"
END = "# END sound defaults"
SOUND_OUTSIDE_AUDIO = ("application/x-cue",)
EDITION_XML = [os.path.join(HERE, "sparky-stereo-sound.xml")]


def read_list(path):
    """The first field of each line, without comments: a type, or a type and a desktop file name."""
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                rows.append(line.split())
    return rows


def sound_types(types_path, xml_paths):
    with open(types_path, encoding="utf-8") as f:
        names = {t.strip() for t in f if t.strip().startswith("audio/") or t.strip() in SOUND_OUTSIDE_AUDIO}
    ns = "{http://www.freedesktop.org/standards/shared-mime-info}"
    for p in xml_paths:
        names |= {m.get("type") for m in ET.parse(p).getroot().iter(ns + "mime-type")}
    return sorted(names)


def choices(types, elisa, others, given):
    """Each sound type the file does not give elsewhere, with its program."""
    other = {row[0]: row[1] for row in others}
    out = []
    for t in types:
        if t in given:
            continue
        out.append((t, PLAYER if t in elisa else other.get(t, REST)))
    return out


def also():
    """also.txt: TYPE PROGRAM... that stay in Open With for a type whose default is another program, because their own
    desktop files do not list it (a default moved away from them must not take them out of Open With). They follow the
    default on its [Default Applications] line, which KService reads; [Added Associations] of kde-mimeapps.list it does not."""
    rows = read_list(os.path.join(HERE, "also.txt"))
    return {r[0]: r[1:] for r in rows}


def make(text, types, elisa, others):
    kept, given = pm.own_lines(text, BEGIN, END)
    made = choices(types, elisa, others, given)
    extra = also()
    for t in extra:
        if t not in types:
            raise SystemExit(f"make.py: also.txt names {t}, which is not in types.txt")

    def line(t, p):
        return f"{t}=" + "".join(f"{q};" for q in [p] + [x for x in extra.get(t, []) if x != p])

    added = ["# Elisa, VLC Stereo and the programs of others.txt are added to the types they open here, so the defaults above",
             "# name a program that takes the type; also.txt keeps programs a default moved away from in Open With."] + \
            [line(t, p) for t, p in made]
    # KService reads only [Default Applications] from a $desktop-mimeapps.list such as kde-mimeapps.list
    # (KMimeAssociations::parseMimeAppsList), and offers every program of a default line in Open With in its order:
    # so also.txt's programs follow the default on that line
    defaults = [line(t, p) if extra.get(t) else f"{t}={p}" for t, p in made]
    return pm.place(kept, "sound", BEGIN, END, defaults, added), made


def lists():
    types = [r[0] for r in read_list(os.path.join(HERE, "types.txt"))]
    elisa = {r[0] for r in read_list(os.path.join(HERE, "elisa.txt"))}
    others = read_list(os.path.join(HERE, "others.txt"))
    for t in sorted(elisa | {r[0] for r in others}):
        if t not in types:
            raise SystemExit(f"make.py: {t} is not in types.txt")
    return types, elisa, others


def main(argv):
    if argv[:1] == ["--types"]:
        print("\n".join(sound_types(argv[1], argv[2:] or EDITION_XML)))
        return 0
    check = "--check" in argv
    args = [a for a in argv if a != "--check"]
    mimeapps = args[0] if args else os.path.join(HERE, "..", "default", "xdg", "kde-mimeapps.list")
    with open(mimeapps, encoding="utf-8") as f:
        text = f.read()
    new, made = make(text, *lists())
    counts = {p: sum(1 for _, q in made if q == p) for p in sorted({p for _, p in made})}
    said = ", ".join(f"{n} in {p[:-len('.desktop')]}" for p, n in counts.items())
    if check:
        if new != text:
            print(f"{mimeapps}: not what the sound lists give; run sound-defaults/make.py", file=sys.stderr)
            return 1
        print(f"{mimeapps}: {len(made)} sound types open as the sound lists give ({said})")
        return 0
    with open(mimeapps, "w", encoding="utf-8") as f:
        f.write(new)
    print(f"{mimeapps}: {len(made)} sound types ({said})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
