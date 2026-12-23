#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# For make-input.py: what the translators' page says of the desktop's own words, held to
# its names section. Every name of the section is there in all nine languages, whatever needs it. An entry or a technical word that
# sends the translator to the names sends to one that is there; words that stand only at the end of a name are sent to by that whole
# name; the pointer goes the way the section stands, and a name there is the name alone. make-input.py writes none of its three
# files when there is a fault.
import re
SENDS = re.compile(r"the desktop's own words|the words the desktop|the names (?:above|below)|\"The platform's own names\"")
def names(md, langs):
    """{name: the languages it is missing in} of the section"""
    section = md.split("## The platform's own names", 1)[1].split("\n## ", 1)[0]
    return {p.split("**")[0].split(" (the")[0].lower(): [l for l in langs if not re.search(rf"^  - {l}: (?!\*\*owed)\S", p, re.M)]
            for p in re.split(r"^- \*\*", section, flags=re.M)[1:]}, section
def clauses(text):
    """the clauses of a text, cut at "." and ";" outside quotation marks"""
    return ["".join(p) for p in re.findall(r"((?:\"[^\"]*\"|[^\".;])+)([.;]|$)", text)]
def faults(md, langs):
    missing, section = names(md, langs)
    given = [k for k, m in missing.items() if not m]
    out = []
    before, after = md.split("## The platform's own names", 1)[0], md.split("## The sentences", 1)[1].split("## The texts of the three files", 1)[0]
    entries = [(*b.split("\n", 1)[0].split(". ", 1), b) for b in re.split(r"^### (?=\d+\. )", after, flags=re.M)[1:]]
    for name, m in missing.items():
        if m: out.append(f"\"{name}\" has no word in {', '.join(m)}; needed by {', '.join(f'entry {n}' for n, title, _ in entries if name in title.lower()) or 'no entry'}")
    if re.search(r"the names above", before): out.append("the technical words point up to the names, which stand below them")
    for term, says in re.findall(r"^- \*\*([^*]+)\*\*: (.*)$", before.split("## Technical words", 1)[1].split("\n## ", 1)[0], re.M):
        if SENDS.search(says) and term.lower() not in given: out.append(f"the technical word \"{term}\": sends the translator to the names, which do not give it")
    for n, title, b in entries:
        if re.search(r"the names below|\"The platform's own names\" below", b): out.append(f"entry {n}: points down to the names, which stand above it")
        words = next(x for x in b.splitlines() if x.startswith("- **In other words:**"))
        if re.search(r"\b(sign|log) in\b", title, re.I) and not re.search(r"\blog in\b", words, re.I): out.append(f"entry {n}: signs or logs in, and does not name \"Log In\"")
        for c in clauses(words):
            if not SENDS.search(c): continue
            things = [x.strip("… ") for x in re.findall(r'"([^"]+)"', c) if x != "The platform's own names"] or [title.strip("… ")]
            for t in things:
                low = t.lower()
                whole = any(re.sub(re.escape(k), "", low).find("eye first") < 0 for k in given if k in low)
                at_the_end = any(k.endswith(", " + low) and f'"{k}"' in c.lower() for k in given)
                if not whole and not at_the_end: out.append(f"entry {n}: sends the translator to the desktop's own words for \"{t}\", which the names section does not give")
    for line in section.splitlines():
        if line.startswith("- **") and re.search(r'or "Add ', line): out.append(f"the names section gives a menu entry for a name: {line[4:].split('**')[0]}")
    return list(dict.fromkeys(out))
