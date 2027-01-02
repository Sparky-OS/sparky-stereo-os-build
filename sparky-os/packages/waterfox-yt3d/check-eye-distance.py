#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
"""check-eye-distance.py LAYER [--names LIST] FILE...

How far apart the two eye cameras of a real 3D scene stand is libstereo-policy's own
(stereo_policy_scene_eye_distance): no other file may hold a value of it, nor say how the values of two kinds of
display stand to each other. LAYER is the layer's library (libstereo-policy.so.1) or its source
(stereo-policy-display.c); the values are read from it, so this check holds none. FILE is any text, a patch (its
description, its added, context and removed lines), or "-" for the standard input (git log -p of a branch).
The two files that own the values, OWNERS below, are passed over, as files and inside a patch.
The name of every FILE is read as well, and the names a patch gives its files; LIST holds more names, one a line (pictures and
archives, whose text cannot be read).

The forms of a value: in micrometres, millimetres, centimetres, metres or inches, and half of it (the way of one eye from the
middle); with trailing zeros, a comma, an f, an exponent, a sign, no zero before the point, hexadecimal, its thousands set apart
(' _ or a space), in quotation marks.
A line fails when
  - it holds one of them and an eye-distance name stands in the lines around it (REACH before and after), or a
    length unit follows it, or it is in millimetres or metres with a decimal part, or it is given to a name,
    whatever the name (=, :, a brace, #define), or it stands alone in quotation marks;
  - it gives one of them, in millimetres, for a kind of screen (a worn display, a television, "this kind of screen");
  - it gives an eye-distance name any number other than 0, by =, : or a bracket;
  - its sentence says one kind of display's eye distance as a part or a multiple of another's (half, twice, 1:2).
A whole number without a name or a unit near it (a line number, a colour, a time), or behind a + or a - inside a word (a version),
is not a distance. A file's name fails when it holds one of them with its unit, or beside the word eye or ipd.
What it does not find: a number written in words, a sum, a product, a quotient or a shift that gives one, the bits of a floating
point number, a ratio written as code, a ratio in another language. Those are read by a person.
Exit 0: none. 1: at least one, each printed by its file and line without the value. 2: the check could not run."""
import ctypes
import re
import sys
from decimal import Decimal

OWNERS = ("src/policy/stereo-policy-display.c", "autotests/policytest.c")  # stereo-layer's: the values and their test
REACH = 6
CLOSE = 60  # how far the eye-distance name may stand from "half" or "twice" in the sentence
NAME = re.compile(r"eyes?[ _-]*(?:camera)?s?[ _-]*(?:mm|distance|separation|apart|spacing|offset)|(?:human|between the|two|far apart)[a-z ,']* eyes"
                  r"|eyes[^.]{0,60}\bapart|\bapart\b[^.]{0,60}\beyes|separation|interpupillary|interocular|\bipd\b|scene_eyes", re.I)
GIVEN = re.compile(r"\w*(?:eye(?:s|_?distance|_?separation)|interpupillary|\bipd)_?(?:mm|cm|um|m)?\b\s*(?:=|:|\(|\{)\s*[\"']?([0-9][0-9.]*)", re.I)
GROUPS = r"\d{1,3}(?:(?:['_\u00a0\u202f ]\d{3})+|(?:['_]\d+)+)(?:\.\d+)?"  # digits set apart
NUMBER = re.compile(r"(?<![\w.,])(?P<sign>[+-]?)(?P<number>0x[0-9a-f]+(?:\.[0-9a-f]*)?(?:p[-+]?\d+)?|" + GROUPS + r"|(?:\d+(?:[.,]\d+)?|[.,]\d+)(?:e[-+]?\d+)?)"
                    r"(?=(?P<unit>f\b|[ \u00a0\u202f-]?(?:mm|cm|m|um|[µμ]m|in|millimet\w*|centimet\w*|micromet\w*|microns?|metres?|meters?|inch(?:es)?)\b|\s?(?:\"|''|″)(?!\w))?)(?![\w]*\d|[.,]\d)", re.I)
TO_A_NAME = re.compile(r"(?:[A-Za-z_]\w*(?:\[\w*\])?[\"']?\s*(?:=|:|\{)\s*\{?\s*[\"']?|#\s*define\s+\w+(?:\([^)]*\))?\s+\(?[\"']?)$")
AFTER_A_NAME = re.compile(r"[fFlL]?[\"']?\s*(?:[;,)}\]>]|/>|$|//|/\*|#)")
SCREEN = re.compile(r"\b(?:worn|headsets?|framed|televisions?|tvs?|monitors?|projectors?|glasses|anaglyph|3d screens?|kinds? of (?:3d )?(?:screen|display)s?)\b", re.I)
OTHER_UNIT = re.compile(r"\s?(?:%|°|(?:px|pixels?|hz|fps|ms|s|seconds?|minutes?|degrees?|frames?|rows?|lines?|files?|bits?|bytes?|[kmg]i?b|times|percent|per cent)\b)|\s?[x×]\s?\d|[:/]\d", re.I)
IN_A_NAME = re.compile(r"(?<![\d.])(?P<number>\d+(?:[.,_]\d+)?)[ _-]?(?P<unit>mm|cm|um|m(?![a-z]))?(?!\d|\.\d)", re.I)
PART = re.compile(r"\b(?:half|halves|halved|halving|twice|doubled?|doubles|two times|one to two|two to one|fifty per ?cent)\b|(?<![\d.,:/])(?:1\s?[:/]\s?2|2\s?:\s?1|50\s?%|0?\.5\s?(?:x|×|times)|2\s?(?:x|×|times))(?![\d:/])", re.I)
KIND = re.compile(r"\b(?:worn|headsets?|framed|televisions?|tvs?|monitors?|projectors?|glasses|anaglyph|3d screens?)\b", re.I)
EYES_APART = re.compile(NAME.pattern + r"|\bworn (?:distance|value|figure)|\beye cameras?\b|\beyes\b", re.I)
ENDS = r"[.!?;](?=\s|$)|\0|\||\",\s"  # of a sentence: its stop, an empty line, a table's cell, a string of a list
MARK = re.compile(r"^[-+ ]?\s*(?:#+|//+|/?\*+|<!--|\.)?\s?")


def values(layer):
    if layer.endswith(".c"):
        found = {Decimal(v) for v in re.findall(r"^#define SCENE_EYES_\w+_MM ([0-9.]+)", open(layer).read(), re.M)}
    else:
        ask = ctypes.CDLL(layer).stereo_policy_scene_eye_distance
        ask.argtypes = [ctypes.c_int, ctypes.POINTER(ctypes.c_double)]
        found = set()
        for kind in range(16):
            mm = ctypes.c_double(0)
            if ask(kind, ctypes.byref(mm)) == 0:
                found.add(Decimal(str(mm.value)))
    if not found:
        raise ValueError(f"{layer} gives no eye distance")
    return found


class Wanted:
    """The values in every length unit. A number with a unit is compared in that unit, one without in all; strict (mm, m) needs no name
    beside it when it has a decimal part, loose (cm, and inches as rounded to the two or more digits written) needs a name or a unit."""

    def __init__(self, mm):
        both = mm | {v / 2 for v in mm}
        self.by_unit = {"mm": both, "um": {v * 1000 for v in both}, "cm": {v / 10 for v in both}, "m": {v / 1000 for v in both},
                        "in": {v / Decimal("25.4") for v in both}}

    def form(self, text, unit):
        """(a value, one that needs no name beside it)"""
        text = re.sub("['_\u00a0\u202f ]", "", text)
        try:
            if text[:2].lower() == "0x":
                value, whole = Decimal(repr(float.fromhex(text))), "." not in text and "p" not in text.lower()
            else:
                value, whole = Decimal(("0" if text[0] in ".," else "") + text.replace(",", ".")), text.isdigit()
            digits = -value.normalize().as_tuple().exponent
        except (ArithmeticError, ValueError, OverflowError):
            return False, False
        inches = max(1 if unit == "in" else 2, digits)
        found = {u for u, them in self.by_unit.items() if unit in ("", u)
                 and (value in them if u != "in" else digits <= 6 and any(round(v, inches) == value for v in them))}
        return bool(found), not whole and bool(found & {"mm", "m"})


UNITS = (("mm", ("mm", "millimet")), ("um", ("um", "µm", "μm", "micro")), ("cm", ("cm", "centimet")), ("in", ("in", '"', "''", "″")), ("m", ("m",)))
QUOTES = "\"'"


def unit_of(text):
    text = (text or "").strip(" -\u00a0\u202f").lower()
    return next((u for u, starts in UNITS if text.startswith(starts)), "")


def quoted(line, m):
    """the number is all that stands between two quotation marks"""
    before, after = line[:m.start()][-1:], line[m.end():][:1]
    return before == after and before in QUOTES and before != ""


def mark_closes(line, m):
    """the quotation mark behind the number closes a string that began before it, so it is no inch sign"""
    mark = (m["unit"] or "").strip()
    return mark == '"' and line[:m.start()].count('"') % 2 == 1


def sentence(lines, i, start, end):
    """(what stands before, what stands after) a place of line i, in its own sentence, two lines around it read; in a table, its whole row"""
    if lines[i].count("|") > 1:
        return lines[i][:start], lines[i][end:]
    around = [MARK.sub("", x) if x.strip("+- \t#*/") else "\0" for x in lines[max(0, i - 2):i + 3]]
    raw, here = lines[i], min(2, i)
    cut = len(raw) - len(around[here]) if raw.endswith(around[here]) else 0
    before = " ".join(around[:here] + [raw[cut:start]])
    after = " ".join([raw[end:]] + around[here + 1:])
    return re.split(ENDS, before)[-1], re.split(ENDS, after)[0]


def in_the_name(name, wanted):
    """a file's name holds a value with its unit, or beside the word eye or ipd"""
    eyes = re.search(r"eyes?(?![a-z])|ipd|interpupil|separation", name, re.I)
    return any(wanted.form(m["number"].replace("_", "."), (m["unit"] or "").lower() or "mm")[0] and (m["unit"] or eyes) for m in IN_A_NAME.finditer(name))


def faults(text, wanted):
    lines = text.split("\n")
    named = [bool(NAME.search(x)) for x in lines]
    owner = False
    for i, line in enumerate(lines):
        if line.startswith("+++ "):
            owner = line.split("\t")[0].strip().endswith(OWNERS)
        elif line.startswith(("diff --git ", "commit ", "--- ")):
            owner = line.startswith("--- ") and line.split("\t")[0].strip().endswith(OWNERS)
        if line.startswith(("diff --git a/", "rename to ", "+++ b/")) and in_the_name(line.split(" b/")[-1].split("\t")[0], wanted):
            yield i + 1, "a value of the layer's eye distance in a file's name"
            continue
        if owner:
            continue
        given = GIVEN.search(line)
        if given and given[1].strip("0."):
            yield i + 1, "a number given to an eye distance"
            continue
        near = any(named[max(0, i - REACH):i + REACH + 1])
        for m in NUMBER.finditer(line):
            unit = "" if mark_closes(line, m) else unit_of(m["unit"])
            found, alone = wanted.form(m["number"], unit)
            if not found or line.startswith("@@"):
                continue
            if not m["sign"] and re.search(r"\w[-+]$", line[:m.start()]):
                continue  # a version (3d+NN), a file's number (name-NN)
            to_a_name = TO_A_NAME.search(line[:m.start()]) and AFTER_A_NAME.match(line[m.end():])
            if m["sign"] == "+" and m["number"].isdigit() and not unit and not to_a_name:
                continue  # a version in prose (the staged +NN)
            if near or unit or alone or to_a_name or quoted(line, m):
                yield i + 1, "a value of the layer's eye distance"
                break
            if wanted.form(m["number"], "mm")[0] and not OTHER_UNIT.match(line[m.end():]):
                before, after = sentence(lines, i, m.start(), m.end())
                if SCREEN.search(before) or SCREEN.search(after):
                    yield i + 1, "a value of the layer's eye distance given for a kind of screen"
                    break
        else:
            if PART.search(line):
                around = [MARK.sub("", x) if x.strip("+- \t#*/") else "\0" for x in lines[max(0, i - 2):i + 3]]
                here = sum(len(x) + 1 for x in around[:min(2, i)])
                joined = " ".join(around)
                for m in PART.finditer(joined, here, here + len(around[min(2, i)])):
                    before = re.split(ENDS, joined[:m.start()])[-1]
                    after = re.split(ENDS, joined[m.end():])[0]
                    beside = before[-CLOSE:] + m[0] + after[:CLOSE]
                    packing = re.match(r"\s*(?:for )?(?:(?:and|or) full|side|top|sbs|over|height|width|resolution|the (?:width|height|resolution))\b|-", after, re.I)
                    if not packing and KIND.search(before + m[0] + after) and EYES_APART.search(beside):
                        yield i + 1, "one display's eye distance told by another's"
                        break


def main():
    args, names = sys.argv[1:], []
    if "--names" in args[:-1]:
        at = args.index("--names")
        names = [args[at + 1]]
        del args[at:at + 2]
    if len(args) < 2 and not (args and names):
        print(__doc__, file=sys.stderr)
        return 2
    try:
        wanted, count, owners = Wanted(values(args[0])), 0, 0
        listed = [x for f in names for x in open(f, errors="replace").read().split("\n") if x]
        for name in args[1:] + listed:
            if in_the_name(name, wanted):
                print(f"{re.sub('[0-9]', '#', name)}: a value of the layer's eye distance in a file's name")
                count += 1
        for name in args[1:]:
            if name.endswith(OWNERS):
                owners += 1
                continue
            text = sys.stdin.read() if name == "-" else open(name, errors="replace").read()
            for number, why in faults(text, wanted):
                print(f"{name}:{number}: {why}")
                count += 1
    except (OSError, ValueError, AttributeError) as e:
        print(f"check-eye-distance: {e}", file=sys.stderr)
        return 2
    print(f"check-eye-distance: {len(args) - 1 - owners} files and {len(listed)} names, {owners} that own the values passed over, {count} places with a value")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
