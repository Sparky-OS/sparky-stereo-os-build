#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write po/LANG/kcm_sparkystereo_cooling.po for the ten languages, and the template, from translations.py; with --check, write
nothing and fail when a string the sources ask for (i18n and i18nc in src/*.cpp and src/ui/*.qml) is not in the table, when the table
holds one the sources no longer ask for, or when a translation's placeholders differ from the English.
Usage: make-po.py PO_DIR [--check]"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from translations import LANGS, T  # noqa: E402

DOMAIN = "kcm_sparkystereo_cooling"
po_dir = Path(sys.argv[1])
src = po_dir.parent / "src"
STRING = r'"((?:[^"\\]|\\.)*)"'
CALL = re.compile(r'\bi18n\(\s*' + STRING + r'|\bi18nc\(\s*' + STRING + r'\s*,\s*' + STRING)


def wanted():
    found = set()
    for path in sorted(src.glob("*.cpp")) + sorted(src.glob("ui/*.qml")):
        for m in CALL.finditer(path.read_text(encoding="utf-8")):
            found.add((None, m.group(1)) if m.group(1) is not None else (m.group(2), m.group(3)))
    return found


def check():
    table = {(e[0], e[1]) for e in T}
    problems = [f"not translated: {k}" for k in sorted(wanted() - table, key=str)]
    problems += [f"no longer used: {k}" for k in sorted(table - wanted(), key=str)]
    for e in T:
        marks = sorted(re.findall(r"%\d", e[1]))
        for lang, text in zip(LANGS, e[2:]):
            if sorted(re.findall(r"%\d", text)) != marks:
                problems.append(f"{lang}: placeholders differ in {e[1]!r}")
    if len(e) != 2 + len(LANGS) or len(T) != len({(x[0], x[1]) for x in T}):
        problems.append("the table's shape is wrong")
    for p in problems:
        print(p)
    print(f"{len(T)} sentences checked, {len(problems)} problems")
    return 1 if problems else 0


def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def head(lang):
    cjk = lang in ("ja", "ko", "zh_CN", "zh_TW")
    return (f"# The Cooling page of Sparky Stereo OS{', ' + lang if lang else ''}.\n# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)\n"
            f'# SPDX-License-Identifier: GPL-3.0-or-later\nmsgid ""\nmsgstr ""\n"Project-Id-Version: sparky-stereo-cooling 0.1.0\\n"\n'
            + (f'"Language: {lang}\\n"\n' if lang else "")
            + '"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Content-Transfer-Encoding: 8bit\\n"\n'
            f'"Plural-Forms: nplurals={1 if cjk else 2}; plural={"0" if cjk else "(n != 1)"};\\n"\n\n')


def entry(context, msgid, msgstr):
    return (f"msgctxt {quote(context)}\n" if context else "") + f"msgid {quote(msgid)}\nmsgstr {quote(msgstr)}\n\n"


if "--check" in sys.argv:
    sys.exit(check())
(po_dir / f"{DOMAIN}.pot").write_text(head("") + "".join(entry(e[0], e[1], "") for e in T), encoding="utf-8")
for lang in ["en"] + LANGS:
    d = po_dir / lang
    d.mkdir(exist_ok=True)
    (d / f"{DOMAIN}.po").write_text(head(lang) + "".join(entry(e[0], e[1], e[1] if lang == "en" else e[2 + LANGS.index(lang)]) for e in T), encoding="utf-8")
print(len(T), "sentences,", len(LANGS) + 1, "languages")
