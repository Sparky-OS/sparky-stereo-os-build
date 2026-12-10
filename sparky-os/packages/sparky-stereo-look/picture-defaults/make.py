#!/usr/bin/env python3
# Sparky Stereo OS, queue row 642: the picture defaults of default/xdg/kde-mimeapps.list, made from the readers' own list.
# Still pictures open in the picture viewer, Gwenview, for every type its readers show, raw photos included; editors and
# other viewers stay in Open With (the main session's default, 2026-12-06, set by measurement: a person changes it in
# System Settings, File Associations, or with Open With). Gwenview shows what Qt's image readers read, so every type
# QImageReader takes on the image is a picture type here (readers.txt), except the film types (video/: the film defaults
# are Daniel's, 2026-10-24) and types the file already gives to a program by another recorded line (the stereo types and
# the drawings of the Stereo Model Viewer). Gwenview's own desktop file lists 29 types only, so each type is added to
# Gwenview ([Added Associations]) and made its default ([Default Applications]), as the File Associations page writes them.
# The file holds one made block of each kind (KINDS: these pictures, then sound-defaults/make.py's sounds, then
# internet-defaults/make.py's browser and torrent types) in each of the two groups, right after the group's header and in
# that order, so each script rewrites only its own blocks.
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
KINDS = ["picture", "sound", "internet"]
DEFAULTS = "[Default Applications]"
ADDED = "[Added Associations]"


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


def block_kind(line):
    """The kind of a made block a line begins ("# BEGIN sound defaults: ..." gives "sound"), or None."""
    parts = line.split()
    if line.startswith("# BEGIN ") and len(parts) > 3 and parts[3].rstrip(":") == "defaults" and parts[2] in KINDS:
        return parts[2]
    return None


def own_lines(text, begin=BEGIN, end=END):
    """The file without the made blocks between begin and end, and the types it gives to a program outside them."""
    kept, given, inside = [], {}, False
    for line in text.splitlines():
        if line == begin:
            inside = True
            continue
        if line == end:
            inside = False
            continue
        if inside:
            continue
        kept.append(line)
        if "=" in line and not line.startswith("#"):
            given[line.split("=", 1)[0].strip()] = line.split("=", 1)[1].strip()
    return kept, given


def place(kept, kind, begin, end, defaults, added):
    """kept (a file without this kind's blocks) with its block in each group: after the group's header and after the
    blocks of the kinds before it in KINDS. The [Added Associations] group is added at the end when the file has none."""
    out = list(kept)
    while out and out[-1] == "":
        out.pop()
    if ADDED not in out:
        out += ["", ADDED]
    for header, lines in ((DEFAULTS, defaults), (ADDED, added)):
        if header not in out:
            raise SystemExit(f"make.py: no {header} group in the file")
        i = out.index(header) + 1
        while i < len(out) and block_kind(out[i]) and KINDS.index(block_kind(out[i])) < KINDS.index(kind):
            i = out.index(f"# END {block_kind(out[i])} defaults", i) + 1
        out[i:i] = [begin] + lines + [end]
    return "\n".join(out) + "\n"


def picture_types(readers, given):
    return [t for t in readers if not t.startswith("video/") and t not in given]


def make(text, readers):
    kept, given = own_lines(text)
    types = picture_types(readers, given)
    added = ["# Gwenview is added to every picture type its readers show (its desktop file lists 29), so the defaults above",
             "# name a program that takes the type."] + [f"{t}={VIEWER};" for t in types]
    return place(kept, "picture", BEGIN, END, [f"{t}={VIEWER}" for t in types], added), types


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
