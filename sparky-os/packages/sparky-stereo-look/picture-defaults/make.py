#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: the picture defaults of default/xdg/kde-mimeapps.list, made from the readers' own list.
# Still pictures open in the picture viewer, Gwenview, for every type its readers show, raw photos included; editors and
# other viewers stay in Open With (the main session's default, 2026-12-06, set by measurement: a person changes it in
# System Settings, File Associations, or with Open With). Gwenview shows what Qt's image readers read, so every type
# QImageReader takes on the image is a picture type here (readers.txt), except the film types (video/: the film defaults
# are Daniel's, 2026-10-24) and types the file already gives to a program by another recorded line (the stereo types and
# the drawings of the Stereo Model Viewer). Gwenview's own desktop file lists 29 types only, so each type is added to
# Gwenview ([Added Associations]) and made its default ([Default Applications]), as the File Associations page writes them.
# Usage: make.py [--check] [MIMEAPPS] [READERS]   --check: exit 1 when MIMEAPPS is not what READERS gives (nothing written)
#        make.py --canonical READERS ALIASES TYPES SUBCLASSES   print READERS (media-probe --readers) by the MIME
#            database's own names, from the image's /usr/share/mime/aliases, types and subclasses
# Created by Daniel Ramos (Capitain Jack) 2026/12/06
# Copyright 2026 under the GNU GPL3 License
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
VIEWER = "org.kde.gwenview.desktop"
BEGIN = "# BEGIN picture defaults: made by picture-defaults/make.py from picture-defaults/readers.txt; do not edit by hand"
END = "# END picture defaults"


def read_readers(path):
    with open(path, encoding="utf-8") as f:
        return sorted({line.strip() for line in f if line.strip() and not line.startswith("#")})


def canonical(readers, aliases_path, types_path, subclasses_path=None):
    """The reader types by the MIME database's own names (QImageReader also lists aliases such as image/vnd.ms-dds for
    image/x-dds); a type the database does not know is left out, since no file is given that type, and so is a container
    type with sub-classes outside image/ (application/x-iff is the parent of AIFF and AIFC sound as well as of ILBM
    pictures: its picture child is in the list by its own name)."""
    aliases = {}
    with open(aliases_path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                aliases[parts[0]] = parts[1]
    with open(types_path, encoding="utf-8") as f:
        known = {line.strip() for line in f if line.strip()}
    names = {aliases.get(t, t) for t in readers}
    containers = set()
    if subclasses_path:
        with open(subclasses_path, encoding="utf-8") as f:
            for line in f:
                parts = line.split()
                if len(parts) == 2 and not parts[0].startswith("image/") and not parts[1].startswith("image/"):
                    containers.add(parts[1])
    return (sorted(n for n in names if n in known and n not in containers),
            sorted(n for n in names if n not in known) + sorted(n for n in names if n in containers))


def own_lines(text):
    """The file without the made blocks, and the types it gives to a program outside them."""
    kept, given, inside = [], {}, False
    for line in text.splitlines():
        if line == BEGIN:
            inside = True
            continue
        if line == END:
            inside = False
            continue
        if inside:
            continue
        kept.append(line)
        if "=" in line and not line.startswith("#"):
            given[line.split("=", 1)[0].strip()] = line.split("=", 1)[1].strip()
    return kept, given


def picture_types(readers, given):
    return [t for t in readers if not t.startswith("video/") and t not in given]


def make(text, readers):
    kept, given = own_lines(text)
    types = picture_types(readers, given)
    while kept and kept[-1] == "":
        kept.pop()
    out, done = [], False
    for line in kept:
        out.append(line)
        if line == "[Default Applications]" and not done:
            out.append(BEGIN)
            out += [f"{t}={VIEWER}" for t in types]
            out.append(END)
            done = True
    if not done:
        raise SystemExit("make.py: no [Default Applications] group in the file")
    out += ["", BEGIN, "# Gwenview is added to every picture type its readers show (its desktop file lists 29), so the defaults above",
            "# name a program that takes the type.", "[Added Associations]"]
    out += [f"{t}={VIEWER};" for t in types]
    out.append(END)
    return "\n".join(out) + "\n", types


def main(argv):
    if argv[:1] == ["--canonical"]:
        names, left = canonical(read_readers(argv[1]), argv[2], argv[3], argv[4])
        print("\n".join(names))
        for n in left:
            print(f"make.py: {n} is not in the MIME database or has sub-classes outside image/; left out", file=sys.stderr)
        return 0
    check = "--check" in argv
    args = [a for a in argv if a != "--check"]
    mimeapps = args[0] if args else os.path.join(HERE, "..", "default", "xdg", "kde-mimeapps.list")
    readers = args[1] if len(args) > 1 else os.path.join(HERE, "readers.txt")
    with open(mimeapps, encoding="utf-8") as f:
        text = f.read()
    if "[Added Associations]" in own_lines(text)[0]:
        raise SystemExit("make.py: the file has an [Added Associations] group of its own; merge it by hand first")
    new, types = make(text, read_readers(readers))
    if check:
        if new != text:
            print(f"{mimeapps}: not what {readers} gives; run make.py", file=sys.stderr)
            return 1
        print(f"{mimeapps}: {len(types)} picture types open in Gwenview, as {readers} gives")
        return 0
    with open(mimeapps, "w", encoding="utf-8") as f:
        f.write(new)
    print(f"{mimeapps}: {len(types)} picture types open in Gwenview")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
