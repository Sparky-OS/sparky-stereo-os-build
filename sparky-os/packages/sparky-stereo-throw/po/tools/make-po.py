#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Writes po/sparky-stereo-throw.pot and po/LANG/sparky-stereo-throw.po from strings.py, and the translated keys of the three
files a desktop reads without the catalogue (strings.py, FILES): the notifications', the settings page's and the desktop entry.
Usage: make-po.py [--check | --journal DIR]
--check writes nothing and exits 1, naming each file that is not what the table gives, each key a person reads that the table
does not have or that says something else, each key given twice in one group, and each key that is in neither list below
(READ_KEYS, MACHINE_KEYS): a person may read it (the build runs it). The keys are read as the files' own readers read them: a line
ends at a line feed, so a carriage return inside one is a fault (what stands behind it is no line of its own), and so is a file that
begins with a byte-order mark or holds a byte that is not UTF-8.
--journal DIR writes the catalogues into DIR with the English sentence where a translation is owed: the journal's catalog maker
refuses a language that lacks one, and a person then reads the sentence in English there, as in the notification."""
import argparse
import collections
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import strings  # noqa: E402

RECIPE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOMAIN = "sparky-stereo-throw"
ONE_FORM = ("ja", "ko", "zh_CN", "zh_TW")
# the rule each language counts by, as KDE's own catalogue of the same language has it: Plural-Forms in kscreen's
# /usr/share/locale/LANG/LC_MESSAGES/kcm_kscreen.mo (kscreen 4:6.7.4, msgunfmt, read 2026-12-22), every one of the nine
FORMS = {**dict.fromkeys(ONE_FORM, "nplurals=1; plural=0;"), **dict.fromkeys(("de", "es"), "nplurals=2; plural=(n != 1);"),
         **dict.fromkeys(("fr", "pt_BR"), "nplurals=2; plural=(n > 1);"),  # nothing is counted as one thing: "0 seconde"
         "pl": "nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);"}
READ_KEYS = re.compile(r"(X-KDE-Keywords|Keywords|Name|GenericName|Comment|Description)(?:\[(\w+)\])?$")  # what a desktop shows of such a file

# what only a program reads of the three files; a new one is added here when it is known that no person reads what it says
MACHINE_KEYS = {"Action", "Exec", "FormFactors", "Icon", "IconName", "KPlugin", "NoDisplay", "Type", "Urgency", "X-KDE-DBUS-Restricted-Interfaces",
                "X-KDE-System-Settings-Parent-Category", "X-KDE-Wayland-Interfaces", "X-KDE-Weight"}


def quote(text):
    text = text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return '"' + text + '"'


def entries():
    for group in ("DAEMON", "PAGE"):
        yield from getattr(strings, group, [])


def write(path, lang, english=False):
    head = ['msgid ""', 'msgstr ""', '"Project-Id-Version: sparky-stereo-throw\\n"', '"MIME-Version: 1.0\\n"',
            '"Content-Type: text/plain; charset=UTF-8\\n"', '"Content-Transfer-Encoding: 8bit\\n"']
    if lang:
        head.append(f'"Language: {lang}\\n"')
        head.append('"Plural-Forms: %s\\n"' % FORMS[lang])
    out = ["\n".join(head), ""]
    seen = set()
    for ctx, msgid, tr in entries():
        if (ctx, msgid) in seen:
            continue
        seen.add((ctx, msgid))
        text = tr.get(lang) if lang else None
        if isinstance(msgid, tuple):  # a sentence with a number: (one, many), and a translation for each form of the language
            count = 1 if lang in ONE_FORM else 3 if lang == "pl" else 2
            text = text or ([msgid[0]] * (count > 1) + [msgid[1]] * (count - (count > 1)) if english else [""] * count)
            out.append(f"msgctxt {quote(ctx)}\nmsgid {quote(msgid[0])}\nmsgid_plural {quote(msgid[1])}\n"
                       + "".join(f"msgstr[{n}] {quote(form)}\n" for n, form in enumerate(text)))
            continue
        out.append(f"msgctxt {quote(ctx)}\nmsgid {quote(msgid)}\nmsgstr {quote(text or (msgid if english and lang else ''))}\n")
    save(path, "\n".join(out))


def named(path):
    return os.path.relpath(path, PO if path.startswith(PO + os.sep) else RECIPE)


def contents(path):
    """the file's text with a line feed at each line's end, or None where it cannot be read; what is wrong with it goes to the faults.
    Python's own reading of a text would make a line's end of a carriage return, which the files' readers do not"""
    raw = open(path, "rb").read()
    if raw.startswith(b"\xef\xbb\xbf"):
        unknown.append(f"{named(path)}: begins with a byte-order mark, which its reader takes for a part of the first line: save it without one")
        return None
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as e:
        unknown.append(f"{named(path)}:{raw.count(10, 0, e.start) + 1}: a byte that is not UTF-8 (0x{raw[e.start]:02x})")
        return None
    text = text.replace("\r\n", "\n")
    for n, line in enumerate(text.split("\n") if "\r" in text else (), 1):
        if "\r" in line:
            unknown.append(f"{named(path)}:{n}: a carriage return inside the line: its reader sees one line here, an editor may show two: {json.dumps(line, ensure_ascii=False)[:120]}")
    return text


def save(path, text):
    if args.check:
        if not os.path.exists(path) or contents(path) != text:
            behind.append(named(path))
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def every_key(name, text):
    """[(group, key, value)] of the file as its reader has it, wherever a key stands in it, and what of it cannot be read so. The .json
    is read by a JSON parser; the other two by the Desktop Entry rules: a line is KEY=VALUE, and the spaces around "=" are part of
    neither, a group in brackets, a comment or empty"""
    got, wrong = [], []
    if name.endswith(".json"):
        class Object(list):
            pass

        def walk(value, group):
            for key, inside in value if isinstance(value, Object) else ():
                got.append((group, key, inside))
                walk(inside, f"{group}|{key}" if group else key)
            for inside in value if isinstance(value, list) and not isinstance(value, Object) else ():
                walk(inside, group)
        try:
            walk(json.loads(text, object_pairs_hook=Object), "")
        except ValueError as e:
            wrong.append(f"{name}: this is no JSON: {e}")
    else:
        group = ""
        for n, line in enumerate(text.split("\n"), 1):
            line = line.strip()
            if line.startswith("[") and line.endswith("]"):
                group = line[1:-1]
            elif line and not line.startswith("#"):
                key, sign, value = line.partition("=")
                if sign and not line.startswith("["):
                    got.append((group, key.rstrip(), value.lstrip()))
                else:
                    wrong.append(f"{name}:{n}: neither a key, a group nor a comment: {line}")
    twice = [place for place, times in collections.Counter((group, key) for group, key, _ in got).items() if times > 1]
    wrong += [f"{name}: [{group}] {key} is given twice: which of the two a person reads is the reader's choice" for group, key in twice]
    return got, wrong


def read_by_a_person(name, table, text):
    """holds what a reader of the file gets to the table and to the lists of keys"""
    got, wrong = every_key(name, text)
    unknown.extend(wrong)
    for group, key, value in got:
        read = READ_KEYS.match(key)
        if not read:
            if key not in MACHINE_KEYS:
                unknown.append(f"{name}: {key} is a key this tool does not know: if a person reads it, it belongs in the table (FILES) and in READ_KEYS, else in MACHINE_KEYS")
        elif (group, read.group(1)) not in table:
            unknown.append(f"{name}: [{group}] {read.group(1)} is read by a person and is not in the table (FILES)")
        else:
            english, translations = table[(group, read.group(1))]
            if value != (translations.get(read.group(2)) if read.group(2) else english):
                unknown.append(f"{name}: [{group}] {key} says {json.dumps(value, ensure_ascii=False)}, which is not what the table gives")


def keys(name, table):
    """the file's text with KEY and KEY[LANGUAGE] of every key a person reads as the table gives them; table: {(group, key): (text, translations)}"""
    path, parts = os.path.join(RECIPE, name), name.endswith(".json")
    line_of = re.compile(r'(\s*)"([^"]+)": (".*")(,?)$' if parts else r"()([\w-]+(?:\[\w+\])?)=(.*)()$")
    out, group, depth, left = [], "", [], dict(table)
    there = contents(path)
    if there is None:
        return
    lines = there.split("\n")
    i = 0
    while i < len(lines):
        line = lines[i]
        if parts:
            opened = re.match(r'\s*(?:"([^"]+)": )?\{$', line)
            if opened:
                depth.append(opened.group(1) or "")
            elif re.match(r"\s*\},?$", line):
                del depth[-1:]
            group = "|".join(depth[1:])
        elif re.match(r"\[.*\]$", line):
            group = line[1:-1]
        m = line_of.match(line)
        key = m and READ_KEYS.match(m.group(2))
        if not key:
            out.append(line)
            i += 1
            continue
        block = []
        while i < len(lines):  # KEY and its KEY[LANGUAGE] stand together; the languages keep the order they have there
            m = line_of.match(lines[i])
            k = m and READ_KEYS.match(m.group(2))
            if not k or k.group(1) != key.group(1):
                break
            block.append((k.group(2), m))
            i += 1
        entry = left.pop((group, key.group(1)), None)
        if entry is None:  # read_by_a_person() names it
            out += [m.group(0) for _, m in block]
            continue
        text, translations = entry
        order = [lang for lang, _ in block if lang]
        order += [lang for lang in strings.LANGS if lang not in order]
        values = [(key.group(1), text)] + [(f"{key.group(1)}[{lang}]", translations[lang]) for lang in order
                                           if translations.get(lang) and translations[lang] != text]
        for n, (k, value) in enumerate(values):
            comma = "," if n + 1 < len(values) else block[-1][1].group(4)
            out.append(f'{block[0][1].group(1)}"{k}": {json.dumps(value, ensure_ascii=False)}{comma}' if parts else f"{k}={value}")
    unknown.extend(f"{name}: [{group}] {key} is in the table (FILES) and not in the file" for group, key in left)
    read_by_a_person(name, table, there if args.check else "\n".join(out))
    save(path, "\n".join(out))


p = argparse.ArgumentParser()
p.add_argument("--check", action="store_true")
p.add_argument("--journal")
args = p.parse_args()
behind, unknown = [], []
# one domain: the daemon, the command and the page (its QML names the domain with i18ndc)
write(os.path.join(args.journal or PO, DOMAIN + ".pot"), None)
for lang in strings.LANGS:
    write(os.path.join(args.journal or PO, lang, DOMAIN + ".po"), lang, bool(args.journal))
files = {}
for place, _, text, translations in ([] if args.journal else strings.FILES):
    name, group, key = place.split("|")[0], "|".join(place.split("|")[1:-1]), place.split("|")[-1]
    files.setdefault(name, {})[(group, key)] = (text, translations)
for name, table in files.items():
    keys(name, table)
for what in dict.fromkeys(unknown):
    print(f"FAIL {what}")
for name in behind:
    print(f"FAIL {name}: not what strings.py gives; run po/tools/make-po.py")
if args.check:
    print(f"RESULT: {'FAIL' if behind or unknown else 'PASS'} ({len(strings.LANGS)} catalogues, the template and {len(files)} files against the table)")
else:
    print("wrote", len(strings.LANGS), "catalogues, the template and", len(files), "files")
sys.exit(1 if behind or unknown else 0)
