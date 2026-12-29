#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
"""check-eye-distance.py LAYER FILE...

How far apart the two eye cameras of a real 3D scene stand is libstereo-policy's own
(stereo_policy_scene_eye_distance): no patch of a program may hold a value of it, in an added, a context or a
removed line, or in its description. LAYER is the layer's library (libstereo-policy.so.1) or its source
(stereo-policy-display.c); the values are read from it, so this check holds none. FILE is a patch, or "-" for
the standard input (git log -p of a branch).

A line fails when
  - it holds one of the values, in millimetres, centimetres or metres, however it is written (trailing zeros, a
    comma, an f, an exponent), and an eye-distance name stands in the lines around it (REACH before and after), or
    a length unit follows it, or it is in millimetres or metres with a decimal part;
  - it gives an eye-distance name any number other than 0, by =, : or a bracket.
A whole number without a name or a unit near it (a line number, a colour, a time), or behind a + or a - inside a line (a version),
is not a distance.
Exit 0: none. 1: at least one, each printed by its file and line without the value. 2: the check could not run."""
import ctypes
import re
import sys
from decimal import Decimal

REACH = 6
NAME = re.compile(r"eyes?[ _-]*(?:camera)?s?[ _-]*(?:mm|distance|separation|apart|spacing|offset)|(?:human|between the|two|far apart)[a-z ,']* eyes"
                  r"|eyes[^.]{0,60}\bapart|\bapart\b[^.]{0,60}\beyes|separation|interpupillary|interocular|\bipd\b|scene_eyes", re.I)
GIVEN = re.compile(r"\w*(?:eye(?:s|_?distance|_?separation)|interpupillary|\bipd)_?(?:mm|cm|m)?\b\s*(?:=|:|\(|\{)\s*([0-9][0-9.]*)", re.I)
NUMBER = re.compile(r"(?<![\w.])(\d+(?:[.,]\d+)?(?:e[-+]?\d+)?)(?=(f\b|\s*(?:mm|cm|m|millimet\w*|centimet\w*|metres?|meters?)\b)?)(?![\d]|[.,]\d)", re.I)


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
    return {v / d: d for v in found for d in (1, 10, 1000)}


def faults(text, wanted):
    lines = text.split("\n")
    named = [bool(NAME.search(x)) for x in lines]
    for i, line in enumerate(lines):
        given = GIVEN.search(line)
        if given and given[1].strip("0."):
            yield i + 1, "a number given to an eye distance"
            continue
        for m in NUMBER.finditer(line):
            try:
                value = Decimal(m[1].replace(",", "."))
            except ArithmeticError:
                continue
            whole = re.fullmatch(r"\d+", m[1])
            if whole and (m.start() > 1 and line[m.start() - 1] in "+-" or line.startswith("@@")):
                continue  # a version (+NN), a file's number (name-NN), a patch's line numbers
            near = any(named[max(0, i - REACH):i + REACH + 1])
            if value in wanted and (near or (m[2] or "").strip(" fF") or not whole and wanted[value] != 10):
                yield i + 1, "a value of the layer's eye distance"
                break


def main():
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        wanted, count = values(sys.argv[1]), 0
        for name in sys.argv[2:]:
            text = sys.stdin.read() if name == "-" else open(name, errors="replace").read()
            for number, why in faults(text, wanted):
                print(f"{name}:{number}: {why}")
                count += 1
    except (OSError, ValueError, AttributeError) as e:
        print(f"check-eye-distance: {e}", file=sys.stderr)
        return 2
    print(f"check-eye-distance: {len(sys.argv) - 2} files, {count} lines with a value")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())
