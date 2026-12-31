#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
"""check-eye-distance.py LAYER FILE...

How far apart the two eye cameras of a real 3D scene stand is libstereo-policy's own
(stereo_policy_scene_eye_distance): no other file may hold a value of it, nor say how the values of two kinds of
display stand to each other. LAYER is the layer's library (libstereo-policy.so.1) or its source
(stereo-policy-display.c); the values are read from it, so this check holds none. FILE is any text, a patch (its
description, its added, context and removed lines), or "-" for the standard input (git log -p of a branch).
The two files that own the values, OWNERS below, are passed over, as files and inside a patch.

The forms of a value: in millimetres, centimetres, metres or inches, and half of it (the way of one eye from the
middle); with trailing zeros, a comma, an f, an exponent, a sign, no zero before the point, hexadecimal.
A line fails when
  - it holds one of them and an eye-distance name stands in the lines around it (REACH before and after), or a
    length unit follows it, or it is in millimetres or metres with a decimal part, or it is given to a name,
    whatever the name (=, :, a brace, #define);
  - it gives an eye-distance name any number other than 0, by =, : or a bracket;
  - its sentence says one kind of display's eye distance as a part or a multiple of another's (half, twice, 1:2).
A whole number without a name or a unit near it (a line number, a colour, a time), or behind a + or a - inside a word (a version),
is not a distance.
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
GIVEN = re.compile(r"\w*(?:eye(?:s|_?distance|_?separation)|interpupillary|\bipd)_?(?:mm|cm|m)?\b\s*(?:=|:|\(|\{)\s*([0-9][0-9.]*)", re.I)
NUMBER = re.compile(r"(?<![\w.,])(?P<sign>[+-]?)(?P<number>0x[0-9a-f]+(?:\.[0-9a-f]*)?(?:p[-+]?\d+)?|(?:\d+(?:[.,]\d+)?|[.,]\d+)(?:e[-+]?\d+)?)"
                    r"(?=(?P<unit>f\b|[ -]?(?:mm|cm|m|in|millimet\w*|centimet\w*|metres?|meters?|inch(?:es)?)\b|\s?(?:\"|''|″)(?!\w))?)(?![\w]*\d|[.,]\d)", re.I)
TO_A_NAME = re.compile(r"(?:[A-Za-z_]\w*(?:\[\w*\])?[\"']?\s*(?:=|:|\{)\s*\{?\s*|#\s*define\s+\w+(?:\([^)]*\))?\s+\(?)$")
AFTER_A_NAME = re.compile(r"[fFlL]?\s*(?:[;,)}\]]|$|//|/\*|#)")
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
        self.by_unit = {"mm": both, "cm": {v / 10 for v in both}, "m": {v / 1000 for v in both}, "in": {v / Decimal("25.4") for v in both}}

    def form(self, text, unit):
        """(a value, one that needs no name beside it)"""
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


UNITS = (("mm", ("mm", "millimet")), ("cm", ("cm", "centimet")), ("in", ("in", '"', "''", "″")), ("m", ("m",)))


def unit_of(text):
    text = (text or "").strip(" -").lower()
    return next((u for u, starts in UNITS if text.startswith(starts)), "")


def faults(text, wanted):
    lines = text.split("\n")
    named = [bool(NAME.search(x)) for x in lines]
    owner = False
    for i, line in enumerate(lines):
        if line.startswith("+++ "):
            owner = line.split("\t")[0].strip().endswith(OWNERS)
        elif line.startswith(("diff --git ", "commit ", "--- ")):
            owner = line.startswith("--- ") and line.split("\t")[0].strip().endswith(OWNERS)
        if owner:
            continue
        given = GIVEN.search(line)
        if given and given[1].strip("0."):
            yield i + 1, "a number given to an eye distance"
            continue
        near = any(named[max(0, i - REACH):i + REACH + 1])
        for m in NUMBER.finditer(line):
            unit = unit_of(m["unit"])
            found, alone = wanted.form(m["number"], unit)
            if not found or line.startswith("@@"):
                continue
            if not m["sign"] and re.search(r"\w[-+]$", line[:m.start()]):
                continue  # a version (3d+NN), a file's number (name-NN)
            to_a_name = TO_A_NAME.search(line[:m.start()]) and AFTER_A_NAME.match(line[m.end():])
            if m["sign"] == "+" and m["number"].isdigit() and not unit and not to_a_name:
                continue  # a version in prose (the staged +NN)
            if near or unit or alone or to_a_name:
                yield i + 1, "a value of the layer's eye distance"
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
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        wanted, count, owners = Wanted(values(sys.argv[1])), 0, 0
        for name in sys.argv[2:]:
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
    print(f"check-eye-distance: {len(sys.argv) - 2 - owners} files, {owners} that own the values passed over, {count} lines with a value")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
