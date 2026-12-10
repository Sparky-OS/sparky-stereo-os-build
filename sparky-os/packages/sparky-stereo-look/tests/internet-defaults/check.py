#!/usr/bin/env python3
# Sparky Stereo OS, queue rows 679 and 680: on an image with sparky-stereo-look installed, as the person, every type of
# internet-defaults/programs.txt opens in its program for each reader of the default: KDE (KService, as KIO's OpenUrlJob and
# Plasma's Default Applications page ask it), xdg-mime (GIO's reading of the same lists), xdg-settings (xdg-utils' "KDE's
# browser setting") and kdeglobals' BrowserApplication (read by both when no program handles http). Fails when another program wins, so a list another package installs that beats ours turns it red, and
# so does the published look, which sets none of these (firefox-esr, KGet and KTorrent win there).
# Usage: check.py DEFAULTS QUERIES MIMEAPPS
#   DEFAULTS  media-probe --defaults over the types of programs.txt (TYPE, desktop name or -, number of programs; skill
#             stereo-proof-rig, scripts/media-types; the scheme types are named, since the MIME database does not list them)
#   QUERIES   TAB-separated rows: "xdg-mime TYPE VALUE" (xdg-mime query default TYPE), "xdg-settings get VALUE"
#             (xdg-settings get default-web-browser), "xdg-settings check VALUE" (xdg-settings check default-web-browser
#             sparky-stereo-browser.desktop), "kdeglobals BrowserApplication VALUE" (kreadconfig6 --group General --key
#             BrowserApplication, in the session's XDG_CONFIG_DIRS: Debian's desktop-base names firefox-esr.desktop there)
#   MIMEAPPS  the image's /etc/xdg/kde-mimeapps.list (the one installed, not the recipe's)
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("internet_make", os.path.join(HERE, "..", "..", "internet-defaults", "make.py"))
make = importlib.util.module_from_spec(spec)
spec.loader.exec_module(make)
BROWSER = "sparky-stereo-browser.desktop"


def main(argv):
    if len(argv) < 3:
        print("Usage: check.py DEFAULTS QUERIES MIMEAPPS", file=sys.stderr)
        return 2
    rows = make.programs()
    defaults, queries = {}, {}
    with open(argv[0], encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                defaults[parts[0]] = parts[1]
    with open(argv[1], encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) == 3:
                queries[(parts[0], parts[1])] = parts[2]
    with open(argv[2], encoding="utf-8") as f:
        installed = f.read()
    failed = 0

    def judge(what, got, want):
        nonlocal failed
        if got is None:
            print(f"FAIL {what}: not asked")
            failed += 1
        elif got != want:
            print(f"FAIL {what}: {got or 'nothing'}, not {want}")
            failed += 1
        else:
            print(f"PASS {what}: {want}")

    if make.BEGIN not in installed:
        print("FAIL the installed kde-mimeapps.list has no internet defaults block")
        failed += 1
    for t, program in rows:
        judge(f"KDE {t}", defaults.get(t), program[: -len(".desktop")])
        judge(f"xdg-mime {t}", queries.get(("xdg-mime", t)), program)
    if any(p == BROWSER for _, p in rows):
        judge("xdg-settings get default-web-browser", queries.get(("xdg-settings", "get")), BROWSER)
        judge(f"xdg-settings check default-web-browser {BROWSER}", queries.get(("xdg-settings", "check")), "yes")
        judge("kdeglobals General BrowserApplication", queries.get(("kdeglobals", "BrowserApplication")), BROWSER)
    print(f"{'FAILED' if failed else 'ALL PASS'}: {failed} failed of {len(rows)} types")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
