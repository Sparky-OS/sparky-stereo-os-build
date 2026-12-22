#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Reads the table of sentences. A fault is a translation that drops or adds a %N or translates "Throw" away; a sentence with no
translation yet is owed: counted and said, never a fault. The last line is for whoever holds or takes the package:
"LANGUAGES: complete" or "LANGUAGES: N sentences owed in M languages".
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

faults, sentences = 0, set()
owed = []
for ctx, msgid, tr in strings.DAEMON + strings.PAGE:
    if (ctx, msgid) in sentences:
        continue  # the first entry is the one make-po.py writes
    sentences.add((ctx, msgid))
    want = sorted(re.findall(r"%\d", msgid))
    missing = [lang for lang in strings.LANGS if not tr.get(lang)]
    if missing:
        owed.append({"context": ctx, "sentence": msgid, "languages": missing})
    for lang in strings.LANGS:
        text = tr.get(lang)
        if not text:
            continue
        found, problem = sorted(re.findall(r"%\d", text)), None
        if found != want:
            problem = f"placeholders {found} != {want}"
        elif "Throw" in msgid and "Throw" not in text:
            problem = "the name Throw is not kept"
        if problem:
            faults += 1
            print(f"FAIL {lang}: {problem}: {msgid[:60]}")
print(f"RESULT: {'PASS' if not faults else 'FAIL'} ({len(sentences)} sentences, {faults} faults)")
said = f"{len(owed)} sentences owed in {len({lang for e in owed for lang in e['languages']})} languages" if owed else "complete"
if o.owed:
    with open(o.owed, "w", encoding="utf-8") as f:
        json.dump({"languages": said, "sentences": len(sentences), "owed": owed}, f, ensure_ascii=False, indent=1)
        f.write("\n")
print("LANGUAGES: " + said)
sys.exit(min(faults, 100))
