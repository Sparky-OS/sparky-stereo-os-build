#!/usr/bin/env python3
# Sparky Stereo OS, queue rows 679 and 680: the browser and torrent defaults of default/xdg/kde-mimeapps.list, from
# internet-defaults/programs.txt. /etc/xdg/kde-mimeapps.list comes before every list a program's package installs in
# /usr/share/applications (plasma-desktop's kde-mimeapps.list names Falkon for http and https), before any desktop file's
# InitialPreference (activity-aware-firefox gives itself text/html at 10), and after the person's own ~/.config lists, so
# another browser or torrent program installed later is offered in Open With and never becomes the default by itself, and a
# person's choice in System Settings stays theirs. Each program is also added to its types ([Added Associations]), as the
# File Associations page writes it; KService reads only [Default Applications] from this file, GIO and xdg-mime read both.
# Usage: make.py [--check] [MIMEAPPS]   --check: exit 1 when MIMEAPPS is not what programs.txt gives (nothing written)
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("picture_make", os.path.join(HERE, "..", "picture-defaults", "make.py"))
pm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pm)

BEGIN = "# BEGIN internet defaults: made by internet-defaults/make.py from internet-defaults/programs.txt; do not edit by hand"
END = "# END internet defaults"


def programs():
    """programs.txt as (type, program) pairs, in its order."""
    rows = []
    with open(os.path.join(HERE, "programs.txt"), encoding="utf-8") as f:
        for line in f:
            parts = line.split("#", 1)[0].split()
            if not parts:
                continue
            if len(parts) != 2 or not parts[1].endswith(".desktop"):
                raise SystemExit(f"make.py: programs.txt: '{line.strip()}' is not TYPE PROGRAM.desktop")
            rows.append((parts[0], parts[1]))
    seen = [t for t, _ in rows]
    for t in seen:
        if seen.count(t) > 1:
            raise SystemExit(f"make.py: programs.txt names {t} twice")
    return rows


def browser_key(kdeglobals):
    """[General] BrowserApplication of a kdeglobals file, or ''."""
    group, value = "", ""
    with open(kdeglobals, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line.startswith("[") and line.endswith("]"):
                group = line[1:-1]
            elif group == "General" and line.startswith("BrowserApplication="):
                value = line.split("=", 1)[1].strip()
    return value


def make(text, rows):
    kept, given = pm.own_lines(text, BEGIN, END)
    for t, _ in rows:
        if t in given:
            raise SystemExit(f"make.py: {t} is given by another line of the file ({given[t]}); programs.txt decides it")
    added = ["# The Stereo Browser and qBittorrent are added to the types they open here, as the File Associations page writes them."] + \
            [f"{t}={p};" for t, p in rows]
    return pm.place(kept, "internet", BEGIN, END, [f"{t}={p}" for t, p in rows], added)


def main(argv):
    check = "--check" in argv
    args = [a for a in argv if a != "--check"]
    mimeapps = args[0] if args else os.path.join(HERE, "..", "default", "xdg", "kde-mimeapps.list")
    with open(mimeapps, encoding="utf-8") as f:
        text = f.read()
    rows = programs()
    new = make(text, rows)
    said = ", ".join(f"{t} in {p[:-len('.desktop')]}" for t, p in rows)
    if check:
        if new != text:
            print(f"{mimeapps}: not what internet-defaults/programs.txt gives; run internet-defaults/make.py", file=sys.stderr)
            return 1
        # KDE's browser key in default/xdg/kdeglobals names the program of x-scheme-handler/http (written by hand there)
        http = dict(rows).get("x-scheme-handler/http")
        key = browser_key(os.path.join(HERE, "..", "default", "xdg", "kdeglobals"))
        if http and key != http:
            print(f"default/xdg/kdeglobals: [General] BrowserApplication is {key or 'not set'}, not {http} as programs.txt gives",
                  file=sys.stderr)
            return 1
        print(f"{mimeapps}: {len(rows)} web and torrent types open as programs.txt gives ({said})")
        return 0
    with open(mimeapps, "w", encoding="utf-8") as f:
        f.write(new)
    print(f"{mimeapps}: {len(rows)} web and torrent types ({said})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
