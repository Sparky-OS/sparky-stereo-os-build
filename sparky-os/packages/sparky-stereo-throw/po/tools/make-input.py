#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# The translators' three files (throw-sentences-owed.json, translators-context-throw.md, throw-other-texts.json), from the table, the code, the
# translated entries, the platform's own catalogues (Display Settings, Plasma's session, Kdenlive), 0.4.8's catalogues for the
# sentences that left the table since, and sentences.py beside this script. It replaces all three or none (together.py). It needs those
# catalogues in /usr/share/locale and the repository's history; a name found in no catalogue is a fault, and nothing is written.
# Before anything else it names each folder .together-... that an earlier run left beside the files (NOTE), and goes on.
# Usage: make-input.py RECIPE_DIR OUT_DIR BUILD_COMMIT
import gettext, importlib.util, json, os, re, subprocess, sys
if len(sys.argv) != 4: sys.exit("usage: make-input.py RECIPE_DIR OUT_DIR BUILD_COMMIT")
R, OUT, COMMIT = sys.argv[1:4]
HERE = os.path.dirname(os.path.abspath(__file__))
def load(n, p):
    s = importlib.util.spec_from_file_location(n, p); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
sys.dont_write_bytecode = True
strings, cs = load("strings", R + "/po/tools/strings.py"), load("cs", R + "/po/tools/check-sources.py")
guide = load("guide", HERE + "/sentences.py")
G = guide.S
pointers = load("pointers", HERE + "/pointers.py")
codes = load("codes", HERE + "/codes.py")
together = load("together", HERE + "/together.py")
for said in together.left_over(OUT): print("NOTE", said, flush=True)
CODE = codes.Codes(R)
OLDER = {l: codes.before(R, l) for l in strings.LANGS}
FROM = f"the Throw's catalogues of {codes.OLD_VERSION}"
def value(v):
    """a value of the guide as the program shows it, and whether it is an identifier: a table's entry is read from the code"""
    if not isinstance(v, guide.FromCode): return v, False
    table, i, typed = v
    known = getattr(CODE, table); assert i in known, (table, i)
    return (i if typed or not isinstance(known, dict) else known[i]), typed
VERSION = re.search(r"^VERSION=(\S+)", open(R + "/build.sh").read(), re.M)[1]
allowed, bad = cs.not_sentences(R + "/po/tools/not-sentences.txt")
found, unread = cs.read(R, allowed); assert not unread and not bad, unread
lines = {}
for where, c, m, _ in found: lines.setdefault((c, m), []).append(where)
table = strings.DAEMON + strings.PAGE
def is_owed(m, t): return any(not t.get(l) or (t[l] == m and l not in strings.SAME.get(m, ((), ""))[0]) for l in strings.LANGS)
owed = [(c, m) for c, m, t in table if is_owed(m, t)]
files_owed = [k for k, c, m, t in strings.FILES if is_owed(m, t)]
assert set(files_owed) == set(guide.FILES), set(files_owed) ^ set(guide.FILES)
assert len(owed) == len(set(owed)) and {m for _, m in owed} == set(G)
out = []
for n, (c, m) in enumerate(owed, 1):
    where, ex, nouns, para = G[m]
    marks = sorted({int(x) for x in re.findall(r"%(\d)", m)})
    assert marks == sorted(ex), m
    full = m
    typed = {f"%{k}" for k in marks if value(ex[k])[1]}
    ex = {k: value(ex[k])[0] for k in marks}
    full = re.sub(r"%(\d)", lambda x: ex[int(x[1])], m)
    out.append({"number": n, "context": c, "sentence": m, "source": lines[c, m], "placeholders": {f"%{k}": ex[k] for k in marks},
                "with_example_values": full, "where_it_shows": where, "nouns": nouns, "in_other_words": para})
    if typed: out[-1]["identifiers_not_words"] = sorted(typed)
    if m in guide.EARLIER:
        key = guide.EARLIER[m]
        assert key not in {(a, b) for a, b, _ in table}, key
        out[-1]["the_sentence_before_this_one"] = {"note": "the sentence before this one, for its words", "from": FROM, "context": key[0], "sentence": key[1],
                                                   "translations": {l: OLDER[l][key] for l in strings.LANGS}}
sentences_text = json.dumps({"package": f"sparky-stereo-throw {VERSION}", "build_commit": COMMIT, "languages": strings.LANGS, "owed": len(out), "owed_in_the_three_files": len(files_owed),
           "note": "A translation keeps every %N and the name Throw. The texts of the three files are in throw-other-texts.json.",
           "sentences": out}, ensure_ascii=False, indent=1)

# the glossary, out of the translated entries alone: for each word the shortest entries that hold it, in every language
tr = [(c, m, t) for c, m, t in table if all(t.get(l) for l in strings.LANGS)]

# the platform's own names, each from the catalogue that shows it; a name found in none is said to be owed
def package(path): return " ".join(subprocess.run(["dpkg-query", "-W", subprocess.run(["dpkg-query", "-S", path], capture_output=True, text=True, check=True).stdout.split(":")[0]], capture_output=True, text=True, check=True).stdout.split())
def catalogue(domain, key, l):
    try: return gettext.GNUTranslations(open(f"/usr/share/locale/{l}/LC_MESSAGES/{domain}.mo", "rb"))._catalog.get(key)
    except OSError: return None
def desktop(path, l): return dict(x.split("=", 1) for x in open(path, encoding="utf-8").read().splitlines() if "=" in x and x.startswith("Name")).get(f"Name[{l}]")
HDMI = "@item:inlistbox refresh rate of an HDMI 3D mode; %1 is the rate\x04"
KS, SESSION, PAGE = "kcm_kscreen", "/usr/share/wayland-sessions/plasma.desktop", "/usr/share/applications/kcm_kscreen.desktop"
MO, LOCK, LOGIN, NET = "/usr/share/locale/LANGUAGE/LC_MESSAGES/{}.mo", "plasma_applet_org.kde.plasma.lock_logout", "plasma-desktop-sddm-theme", "plasma_applet_org.kde.plasma.networkmanagement"
NAMES = [  # (the name, where it is used, its source, how it is read)
    ("Display Settings (the page's title)", "\"Display Settings…\" and \"… Open Display Settings now …\"", f"{PAGE}, Name[LANGUAGE]; its English is \"Display Configuration\"", lambda l: desktop(PAGE, l)),
    ("side by side", "\"side by side, left eye first\"", f"{KS}, \"%1 (3D side by side)\"", lambda l: catalogue(KS, HDMI + "%1 (3D side by side)", l)),
    ("top and bottom", "\"top and bottom, left eye first\"", f"{KS}, \"%1 (3D top and bottom)\"", lambda l: catalogue(KS, HDMI + "%1 (3D top and bottom)", l)),
] + [(f"{w}, {e} eye first", f"\"{w}, {e} eye first\"", f"{KS}, \"%1 (3D {w}, {e} eye first)\"", lambda l, w=w, e=e: catalogue(KS, f"%1 (3D {w}, {e} eye first)", l))
     for e in ("left", "right") for w in ("rows", "columns", "checkerboard")] + [
    ("Plasma (Wayland)", "\"… Sign in to Plasma (Wayland) and try again.\"", f"{SESSION}, Name[LANGUAGE]", lambda l: desktop(SESSION, l)),
    ("Log Out", "\"… log out …\"", f"{MO.format('libkicker')}, msgid \"Log Out\": the start menu's entry. It is a label: French has the noun there, and the verb, \"{catalogue(LOCK, 'Log out', 'fr')}\", on the button of the panel's lock and log out widget ({LOCK}, \"Log out\")", lambda l: catalogue("libkicker", "Log Out", l)),
    ("Log In", "\"… log in again …\"", f"{MO.format(LOGIN)}, msgid \"Log In\" (context \"@action:button\"): the button of the login screen. French has the noun here too; its verb is \"{catalogue(NET, '@action:button' + chr(4) + 'Log in', 'fr')}\" ({NET}, \"Log in\")", lambda l: catalogue(LOGIN, "@action:button\x04Log In", l)),
    ("keyframe", "\"the encoder's keyframe carries no parameter sets\"", "kdenlive, \"Keyframes\" (the plural); for ja and ko, which Kdenlive has not translated, from krita, \"Keyframes\"", lambda l: catalogue("kdenlive", "Keyframes", l) or catalogue("krita", "@item:inmenu\x04Keyframes", l)),
]
sources = [package(p) for p in (f"/usr/share/locale/de/LC_MESSAGES/{KS}.mo", SESSION, "/usr/share/locale/de/LC_MESSAGES/libkicker.mo", "/usr/share/locale/de/LC_MESSAGES/plasma-desktop-sddm-theme.mo", "/usr/share/locale/de/LC_MESSAGES/kdenlive.mo", "/usr/share/locale/ja/LC_MESSAGES/krita.mo")]
names = []
for name, used, source, read in NAMES:
    got = {l: read(l) for l in strings.LANGS}
    names.append(f"- **{name}**, for {used}. Read from {source}.")
    names += [f"  - {l}: {v if v else '**owed**: not in that file'}" for l, v in got.items()]

# how a language addresses the person, and how a clause after a colon ends: read from the translated sentences
address = []
for l in strings.LANGS:
    how, mark, other = guide.ADDRESS[l]
    whole = [(m, t[l]) for c, m, t in tr if re.search(mark, t[l])]
    against = [t[l] for c, m, t in tr if re.search(other, t[l])]
    assert len(whole) >= 2 and not against, (l, len(whole), against)
    two = sorted((x for x in whole if len(x[0]) > 25), key=lambda x: len(x[0]))[:2]
    address.append(f"- **{l}**: {how}. {len(whole)} of the {len(tr)} translated sentences have it, none has the other way.")
    address += [f"  - {t}" for _, t in two]
FRAME = "The Throw to %1 cannot start as chosen: %2. Choose another codec or mode on its page."
frame = next(t for c, m, t in tr if m == FRAME)
clauses = [(m, t) for c, m, t in tr if re.match(r"(this computer has no|no H\.264 encoder)", m)]
assert len(clauses) >= 2
colon = []
for l in strings.LANGS:
    ends = [t[l] for _, t in clauses]
    assert not any(e[-1] in ".。．" for e in ends), (l, ends)
    before, sign, after = re.search(r"(\s?)([:：])(\s?)%2", frame[l]).groups()
    colon.append(f"- **{l}**: no full stop at the end of any of the {len(ends)} clauses; the colon before them is \"{sign}\", {'with' if before else 'no'} space before it and {'one' if after else 'none'} after. {'The clause is a whole polite statement.' if l in ('ja', 'ko') else 'It begins with a small letter unless the word has a capital of its own.' if l not in ('zh_CN', 'zh_TW') else 'The clause is a whole statement.'}")
    colon += [f"  - {frame[l].split('%2')[0]}{e}" for e in ends[:2]]
terms = [f"- **{w}**: {what}. {why}" for w, (what, why) in guide.TERMS.items()]
TERMS = ["Throw", "television", "Cast device", "device", "codec", "picture", "sound", "encoder", "stream", "screen", "network", "network screen",
         "Display Settings", "pause", "stop", "mode", "format", "speakers", "formats", "this computer"]
raw = json.load(open(R + "/kcm/kcm_sparkystereo_throw.json", encoding="utf-8"))
keywords = {"en": raw["X-KDE-Keywords"], **{l: raw[f"X-KDE-Keywords[{l}]"] for l in strings.LANGS}}
def cell(x): return x.replace("|", "\\|").replace("\n", " ")
g = []
for term in TERMS:
    one = {e[1]: e for e in tr if re.search(rf"\b{term}(s|ped|d)?\b", e[1], re.I)}
    hits = sorted(one.values(), key=lambda e: len(e[1]))[:3]
    g.append(f"### {term}\n")
    if term in guide.EARLIER_WORDS:
        key, words = guide.EARLIER_WORDS[term]
        assert not hits, (term, hits)
        g.append(f"No entry of today's table holds it with its translations. An entry that left the table had it: \"{key[1]}\" ({FROM}). Use the word of that sentence; it stands here as the sentence has it, in the case that sentence needs.\n")
        for l in strings.LANGS:
            assert words[l] in OLDER[l][key], (term, l, OLDER[l][key])
            g.append(f"  - {l}: **{words[l]}**, in \"{OLDER[l][key]}\"")
        if any(term in k.split(",") for k in keywords.values()):
            at = keywords["en"].split(",").index(term)
            differ = []
            g.append(f"\nThe settings page's keywords (`kcm/kcm_sparkystereo_throw.json`, X-KDE-Keywords), which the search in the system's settings reads, have it too:\n")
            for l in strings.LANGS:
                word = next((w for w in keywords[l].split(",") if w in words[l] or words[l] in w), None) or keywords[l].split(",")[at + (len(keywords[l].split(",")) - len(keywords["en"].split(",")))]
                if word != words[l]: differ.append(l)
                g.append(f"  - {l}: {word}")
            g.append(f"\nThey differ from the sentence in {', '.join(differ)}: use the sentence's word there, in the case your sentence needs." if differ else "\nThey are the sentence's words in every language.")
        else: g.append("\nThe settings page's keywords have only \"Cast\", a name.")
        g.append(""); continue
    if not hits:
        g.append("Its name in each language is under \"The platform's own names\" above; no translated entry of the Throw holds it.\n" if term == "Display Settings"
                 else "No translated entry holds this word: its rendering is owed.\n"); continue
    for c, m, t in hits:
        g.append(f"- **{cell(m)}**")
        g += [f"  - {l}: {cell(t[l])}" for l in strings.LANGS]
    g.append("")
heads = [(c, m, t) for c, m, t in tr if c.startswith(("@title", "@label", "@action", "@item"))]
h = []
for c, m, t in heads:
    h.append(f"- **{cell(m)}** ({c})")
    h += [f"  - {l}: {cell(t[l])}" for l in strings.LANGS]
b = []
for e in out:
    b.append(f"### {e['number']}. {e['sentence']}\n")
    b.append(f"- **Context:** {e['context']}")
    b.append(f"- **Where a person meets it:** {e['where_it_shows']}.")
    if e["placeholders"]: b.append("- **Values:** " + "; ".join(f"{k} is \"{v}\"" + (", an identifier as the program writes it, not a word" if k in e.get("identifiers_not_words", ()) else "") for k, v in e["placeholders"].items()) + ". Whole: " + e["with_example_values"])
    if e["nouns"]: b.append(f"- **What the small words stand for:** {e['nouns']}.")
    b.append(f"- **In other words:** {e['in_other_words']}")
    if "the_sentence_before_this_one" in e:
        o = e["the_sentence_before_this_one"]
        b.append(f"- **The sentence before this one, for its words** ({o['from']}): \"{o['sentence']}\"")
        b += [f"  - {l}: {t}" for l, t in o["translations"].items()]
    b.append(f"- **In the code:** {', '.join(e['source'])}\n")
md = f"""# Throw: the page for the translators

**For** the translators of `sparky-stereo-throw` {VERSION} into pt_BR, es, fr, de, pl, ja, ko, zh_CN and zh_TW: {len(out)} sentences that are still in English and {len(files_owed)} short texts of three files, each with the place where a person meets it, what its small words stand for and its meaning in other words.
The sentences as data are in `throw-sentences-owed.json`; the texts outside the catalogue are in `throw-other-texts.json`.

## What the program does

A **Throw** sends this computer's desktop to a television or a Google Cast device over the home network.
The device becomes one more screen of the desktop, and it plays that screen's picture as a live video.
A person starts and stops it on the **Throw page** of the system's settings, or with the command `sparky-stereo-throw`.

## Rules

- **"Throw" stays "Throw"** in every language, as a noun and on the button. The build refuses a translation without it.
- **Every %N of the English is in the translation**, once for each time it is in the English; the order may change. The build refuses a lost one.
- **A sentence that begins with a small letter and has no full stop is a part**: it stands after a colon in another sentence. Keep it so: small letter where your language has one, no full stop.
- **%1 is most often a name a person gave to a device** ("Living room TV"). Its gender is unknown, so build the sentence without agreeing with it. "To it" and "it" mean the device; where a pronoun would need a gender, write the noun (the television, the device).
- **A number of seconds is always the one given as its value**, so the form your language needs for that number is right.
- **Names stay:** Throw, PipeWire, Wayland, Plasma, H.264, AV1, VP9, AAC, Dolby Digital, MPEG-TS, HTTP, DLNA, DTCP, Google Cast, Chromecast, Google TV, Sparky Stereo OS.
- **Use the words the translated entries use:** the glossary below is taken from them by a script. Where a sentence is nearly one that is translated, its entry says so; where it takes the place of an older sentence, the older one stands under it in your language.
- **The values are the program's own:** a sound's, a codec's or a device kind's name is given exactly as the program puts it there, with its brackets and commas. A value called an identifier is a short name as a person types it in the command; it stays as it comes.

## Technical words

{chr(10).join(terms)}

## How each language speaks to the person

Read by a script from the translated sentences, two examples each.

{chr(10).join(address)}

## How a clause after a colon is written

Read from the same sentences: the reasons that stand in "{FRAME}".

{chr(10).join(colon)}

## The platform's own names

Taken by a script from the catalogues of the programs that show them, on Sparky Stereo OS ({'; '.join(dict.fromkeys(sources))}); `%1` there is a rate and falls away. Write them as they are here, in the form and case your sentence needs.

{chr(10).join(names)}

**Owed, found in none of them:** nothing. Every name of this list is here in all nine languages; the script that makes this page stops when one is not.
No sentence names a menu of a television or of a phone.

## The sentences

{chr(10).join(b)}
## The texts of the three files

They are entries of their own in `throw-other-texts.json`; the file's key is written from the table by a script.

{chr(10).join(f"- **{next(m for k, c, m, t in strings.FILES if k == key)}** (`{key.replace('|', ', ')}`){chr(10)}  - Where a person meets it: {w}.{chr(10)}  - In other words: {p}" for key, (w, p) in guide.FILES.items())}

## Glossary: how the translated entries say it

Taken from the {len(tr)} entries that have all nine translations; the shortest entries that hold each word.

{chr(10).join(g)}
## The page's headings, labels, buttons and choices, already translated

{chr(10).join(h)}
"""
wrong = pointers.faults(md, strings.LANGS)
if wrong: sys.exit("\n".join("FAIL " + w for w in wrong) + "\nnone of the three files is written")

# the texts of the three files, from the table (make-po.py writes them into the files)
other = []
for key, c, m, t in strings.FILES:
    path, group, name = key.split("|")
    entry = {"file": path, "group": group, "key": name, "context": c, "english": m, "translations_there_now": {l: t[l] for l in strings.LANGS if t.get(l)},
             "state": "owed" if key in files_owed else "translated"}
    if key in files_owed:
        where, para = guide.FILES[key]
        entry.update(keys_to_write=[f"{name}[{l}]" for l in strings.LANGS], where_it_shows=where, in_other_words=para)
    other.append(entry)
others_text = json.dumps({"package": f"sparky-stereo-throw {VERSION}", "build_commit": COMMIT, "owed": len(files_owed), "texts": other}, ensure_ascii=False, indent=1)
try: together.write(OUT, {"throw-sentences-owed.json": sentences_text, "translators-context-throw.md": md, "throw-other-texts.json": others_text})
except together.Refused as e: sys.exit(f"FAIL {e}\nnone of the three files is written")
except together.Mixed as e: sys.exit(f"FAIL {e}")
print(len(out), "sentences;", len(files_owed), "of", len(other), "texts of the three files owed;", len(tr), "translated entries read;", "names owed: none")
