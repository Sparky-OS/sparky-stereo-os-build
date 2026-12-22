#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Writes po/sparky-stereo-throw.pot and po/LANG/sparky-stereo-throw.po from strings.py.
Usage: make-po.py [--check | --journal DIR]
--check writes nothing and exits 1, naming each file that is not what the table gives (the build runs it).
--journal DIR writes the catalogues into DIR with the English sentence where a translation is owed: the journal's catalog maker
refuses a language that lacks one, and a person then reads the sentence in English there, as in the notification."""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import strings  # noqa: E402

PO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOMAIN = "sparky-stereo-throw"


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
        head.append('"Plural-Forms: nplurals=1; plural=0;\\n"' if lang in ("ja", "ko", "zh_CN", "zh_TW")
                    else '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"')
    out = ["\n".join(head), ""]
    seen = set()
    for ctx, msgid, tr in entries():
        if (ctx, msgid) in seen:
            continue
        seen.add((ctx, msgid))
        out.append(f"msgctxt {quote(ctx)}\nmsgid {quote(msgid)}\nmsgstr {quote((tr.get(lang) or (msgid if english else '')) if lang else '')}\n")
    text = "\n".join(out)
    if args.check:
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != text:
            behind.append(os.path.relpath(path, PO))
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


p = argparse.ArgumentParser()
p.add_argument("--check", action="store_true")
p.add_argument("--journal")
args = p.parse_args()
behind = []
# one domain: the daemon, the command and the page (its QML names the domain with i18ndc)
write(os.path.join(args.journal or PO, DOMAIN + ".pot"), None)
for lang in strings.LANGS:
    write(os.path.join(args.journal or PO, lang, DOMAIN + ".po"), lang, bool(args.journal))
for name in behind:
    print(f"FAIL {name}: not what strings.py gives; run po/tools/make-po.py")
if args.check:
    print(f"RESULT: {'FAIL' if behind else 'PASS'} ({len(strings.LANGS)} catalogues and the template against the table)")
    sys.exit(1 if behind else 0)
print("wrote", len(strings.LANGS), "catalogues and the template")
