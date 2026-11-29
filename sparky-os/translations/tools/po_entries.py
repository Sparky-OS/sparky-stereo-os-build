#!/usr/bin/python3
# po_entries.py: read a gettext catalogue into (msgctxt, msgid) -> msgstr with continuation lines joined, and write new
# entries in the catalogue's own form. Used by order990-po.py; a small reader so a build image needs no polib.
import re

_TOKEN = re.compile(r'^(msgctxt|msgid|msgid_plural|msgstr(?:\[\d+\])?)\s+"(.*)"\s*$')
_CONT = re.compile(r'^"(.*)"\s*$')


def unquote(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(n, "\\" + n))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def quote(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\t", "\\t").replace("\n", "\\n")


def read(path):
    entries, cur, key = {}, {}, None
    def flush():
        if "msgid" in cur and not cur.get("obsolete"):
            entries[(cur.get("msgctxt"), cur["msgid"])] = cur.get("msgstr", cur.get("msgstr[0]", ""))
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if line.startswith("#~"):
                cur["obsolete"] = True
                continue
            m = _TOKEN.match(line)
            if m:
                if m.group(1) in ("msgctxt",) or (m.group(1) == "msgid" and "msgid" in cur and "msgctxt" not in cur):
                    flush(); cur = {}
                elif m.group(1) == "msgid" and "msgstr" in cur:
                    flush(); cur = {}
                key = m.group(1)
                cur[key] = unquote(m.group(2))
                continue
            m = _CONT.match(line)
            if m and key:
                cur[key] += unquote(m.group(1))
                continue
            if not line.strip():
                flush(); cur = {}; key = None
    flush()
    return entries


def format_entry(ctxt, msgid, msgstr, comment):
    lines = [f"#. {comment}"] if comment else []
    if ctxt:
        lines.append(f'msgctxt "{quote(ctxt)}"')
    for name, text in (("msgid", msgid), ("msgstr", msgstr)):
        parts = text.split("\n")
        if len(parts) > 1:
            lines.append(f'{name} ""')
            for i, p in enumerate(parts):
                lines.append('"' + quote(p) + ("\\n" if i < len(parts) - 1 else "") + '"')
        else:
            lines.append(f'{name} "{quote(text)}"')
    return "\n".join(lines) + "\n"
