#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Reads the table of sentences and of the files' keys. A fault is a translation that drops, adds or changes a %N (%10 is not
%1), translates "Throw" away or lacks a plural form of its language; an entry of SAME that names nothing is one too. %1 and %2
in another order are none: a language may need it. A sentence with no translation yet, or one that is its English and is not
named in SAME, is owed: counted and said, never a fault. The last line is for whoever holds or takes the package:
"LANGUAGES: complete" or "LANGUAGES: N sentences owed in M languages".
"complete" says nothing about what the table does not hold: the list in the header of check-sources.py (the words of
devices.json, other libraries' and the television's own texts, codes, the unit's and the package's descriptions, the manual).
Usage: check-po.py [--owed FILE] [STRINGS_FILE]
--owed FILE writes the owed sentences as JSON, each with its languages. Exit status: the number of faults (at most 100)."""
import argparse
import importlib.util
import json
import os
import re
import sys

p = argparse.ArgumentParser()
p.add_argument("--owed")
p.add_argument("table", nargs="?", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "strings.py"))
o = p.parse_args()
spec = importlib.util.spec_from_file_location("strings", o.table)
strings = importlib.util.module_from_spec(spec)
spec.loader.exec_module(strings)

ONE_FORM = ("ja", "ko", "zh_CN", "zh_TW")
faults, sentences, same = 0, set(), set()
owed = []
for ctx, msgid, tr in strings.DAEMON + strings.PAGE + [(f"{c} ({place})", text, tr) for place, c, text, tr in strings.FILES]:
    if (ctx, msgid) in sentences:
        continue  # the first entry is the one make-po.py writes
    sentences.add((ctx, msgid))
    english = msgid if isinstance(msgid, tuple) else (msgid,)
    want = sorted(re.findall(r"%\d+", english[-1]))
    missing = []
    for lang in strings.LANGS:
        if not tr.get(lang):
            missing.append(lang)
        elif all(form in english for form in ([tr[lang]] if isinstance(tr[lang], str) else tr[lang])):  # of a number, every form
            if lang in strings.SAME.get(msgid, ((), ""))[0]:
                same.add((msgid, lang))
            else:
                missing.append(lang)
    if missing:
        owed.append({"context": ctx, "sentence": msgid, "languages": missing})
    for lang in strings.LANGS:
        text = tr.get(lang)
        if not text:
            continue
        forms, problem = text if isinstance(msgid, tuple) else [text], None
        if isinstance(msgid, tuple) and (isinstance(text, str) or len(text) != (1 if lang in ONE_FORM else 3 if lang == "pl" else 2)):
            problem = "not the number of plural forms this language has"
        for form in [] if problem else forms:
            found = sorted(re.findall(r"%\d+", form))
            # the form for one thing may leave its number out ("one second")
            if found != want and not (len(forms) > 1 and form is forms[0] and found == sorted(re.findall(r"%\d+", english[0]))):
                problem = f"placeholders {found} != {want}"
            # the name is the word alone: "Throws the desktop" is the verb, which a language says with its own
            elif re.search(r"\bThrow\b", english[0]) and "Throw" not in form:
                problem = "the name Throw is not kept"
        if problem:
            faults += 1
            print(f"FAIL {lang}: {problem}: {english[0][:60]}")
for text, (langs, reason) in strings.SAME.items():
    for lang in langs:
        if (text, lang) not in same or not reason:
            faults += 1
            print(f"FAIL {lang}: SAME names what no translation is, or gives no reason: {text}")
print(f"RESULT: {'PASS' if not faults else 'FAIL'} ({len(sentences)} sentences, {faults} faults)")
said = f"{len(owed)} sentences owed in {len({lang for e in owed for lang in e['languages']})} languages" if owed else "complete"
if o.owed:
    with open(o.owed, "w", encoding="utf-8") as f:
        json.dump({"languages": said, "sentences": len(sentences), "owed": owed}, f, ensure_ascii=False, indent=1)
        f.write("\n")
print("LANGUAGES: " + said)
sys.exit(min(faults, 100))
