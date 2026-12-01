#!/usr/bin/python3
"""The menu entry and the AppStream metadata in the edition's ten languages (memory required-languages: "Every string
the edition adds ships in ten languages"), checked at build time so that a sentence missing in any language fails it.

  debian/check-languages.py DESKTOP_FILE METAINFO_FILE

English is the source text; the nine others must each have GenericName and Comment in the desktop entry, a summary in
the metainfo, and as many description paragraphs as English. Exit status 1 names every gap."""
import re
import sys
import xml.etree.ElementTree as ET

NINE = ["pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW"]
XML_LANG = "{http://www.w3.org/XML/1998/namespace}lang"
desktop, metainfo = sys.argv[1], sys.argv[2]
gaps = []

entry = open(desktop, encoding="utf-8").read().split("\n[", 1)[0]
for key in ("GenericName", "Comment"):
    if not re.search(r"^%s=\S" % key, entry, re.M):
        gaps.append("%s: no English %s" % (desktop, key))
    for lang in NINE:
        if not re.search(r"^%s\[%s\]=\S" % (key, lang), entry, re.M):
            gaps.append("%s: no %s[%s]" % (desktop, key, lang))

root = ET.parse(metainfo).getroot()
summaries = {s.get(XML_LANG) for s in root.findall("summary")}
paragraphs = {}
for p in root.findall("description/p"):
    lang = p.get(XML_LANG)
    paragraphs[lang] = paragraphs.get(lang, 0) + 1
if None not in summaries:
    gaps.append("%s: no English summary" % metainfo)
for lang in NINE:
    tag = lang.replace("_", "-")
    if tag not in summaries:
        gaps.append("%s: no summary in %s" % (metainfo, tag))
    if paragraphs.get(tag, 0) != paragraphs.get(None, 0):
        gaps.append("%s: %d description paragraphs in %s, %d in English" % (metainfo, paragraphs.get(tag, 0), tag, paragraphs.get(None, 0)))

for g in gaps:
    print("check-languages: " + g)
if gaps:
    sys.exit(1)
print("check-languages: the menu entry and the AppStream metadata in the ten languages")
