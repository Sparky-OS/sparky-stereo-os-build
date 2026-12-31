#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
"""test-check-eye-distance.py LAYER: check-eye-distance.py on planted patches, made here from the values LAYER gives (none is written in this
file): each form in an added, a context and a removed line and in a description must fail, each look-alike must pass, the exit status read.
CHECK=FILE in the environment tries another version of the check."""
import importlib.util
import os
import pathlib
import subprocess
import sys
import tempfile
from decimal import Decimal

HERE = pathlib.Path(__file__).with_name("check-eye-distance.py")
CHECK = pathlib.Path(os.environ.get("CHECK", HERE))
spec = importlib.util.spec_from_file_location("check", HERE)
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)
PARTS = ("half", "twice", "double", "two times", "1:2", "2:1", "50 %", "2x")

mm = sorted(check.values(sys.argv[1]))
plain = lambda v: format(v.normalize(), "f")
bad = []
for v in mm:
    a, metres, cm = plain(v), plain(v / 1000), plain(v / 10)
    inches, half, hexa = (lambda digits: plain(round(v / Decimal("25.4"), digits))), plain(v / 2), float(v).hex()
    bad += [("mm in a named constant", f"constexpr double kFlatEyesMm = {a};"),
            ("trailing zero", f"constexpr double kFlatEyesMm = {a}.0;" if "." not in a else f"kFlatEyesMm = {a}0;"),
            ("metres with an f", f"const float eyeDistance = {metres}f;"), ("metres", f"  double eyes = {metres};"),
            ("in brackets", f"static double interpupillary({metres});"), ("mm in words", f"// the two eyes stand {a} mm apart"),
            ("a unit and no name", f"// {a} millimetres"), ("cm", f"{cm} cm between the eyes"), ("a #define", f"#define EYE_SEPARATION_MM {a}"),
            ("separation in metres", f"const separation = {metres};"), ("metres without a name", f"offset.x = {metres};"),
            ("a comma", f"the eyes are {a.replace('.', ',')} mm apart"), ("ipd", f"ipd: {a}"),
            ("no zero before the point", f"const float shift = {metres[1:]}f;"), ("no zero, a comma", f"apart by {metres[1:].replace('.', ',')} m"),
            ("minus", f"left.x = -{metres};"), ("plus", f"move(+{a} mm)"), ("minus mm by a name", f"// one eye at -{a}, the two eyes apart"),
            ("half, one eye's way", f"left.x = -{plain(v / 2000)};"), ("half in mm", f"const shift = {half};"), ("half in cm", f"each eye {plain(v / 20)} cm from the middle"),
            ("hexadecimal", f"const kEyesApart = {hexa};"), ("hexadecimal without a name", f"static const double k7 = {hexa};"),
            ("inches, two digits", f"the eyes stand {inches(2)} inches apart"), ("inches, three digits", f"kEyeSeparationInches = {inches(3)};"),
            ("inches, one digit", f"about {inches(1)} in between lenses"), ("inches by a sign", f'a pair of cameras {inches(2)}" from each other'),
            ("centimetres without a name", f"const double b = {cm};"), ("an unknown name", f"constexpr double kGap = {a};"),
            ("an unknown name in JSON", f'  "gap": {a},'), ("an unknown #define", f"#define BASELINE {a}"), ("an exponent", f"const w = {v / 1000:e};")]
    if v == v.to_integral_value():
        bad += [("whole hexadecimal", f"const int gap = {int(v):#x};"), ("whole hexadecimal by a name", f"// eye separation, {int(v):#X}")]
# One display's distance told by another's: every word of PARTS, each display on either side, so these lines state nothing.
SAYINGS = ("The eye cameras stand {part} as far apart on a {one} as on a {other}.", "a {one}: {part} the worn distance, a {other} the whole",
           "a {one} takes {part} the eye distance of a {other}", "the eye separation of a {one} is {part} that of a {other}")
bad += [(f"a ratio, {part}", saying.format(part=part, one=one, other=other)) for part in PARTS for saying in SAYINGS
        for one, other in (("television", "headset"), ("headset", "monitor"))]
number = plain(max(mm))
good = [f"@@ -{number},7 +{number},9 @@ the two eyes' separation", f" kwin +stereo3d{number}, build-{number}.sh, the eyes apart", "double eyes = 0.0;", "double eyesMm = 0;",
        f" color: rgb({number}, 0, 0);", "eyes = policy->sceneEyeDistance(kind, &eyesMm);", f" frame {number}: 12 draws", "the screen plane at 1000 mm",
        "half side by side on a television: the two eyes' pictures, each at half the width", "a framed screen and a headset have eye distances of their own",
        "each camera moves by half the separation", "a 3D screen at 50 % brightness"]
OWNED = "--- a/src/policy/stereo-policy-display.c\n+++ b/src/policy/stereo-policy-display.c\n@@ -1,1 +1,2 @@\n int a;\n+#define SCENE_EYES_X_MM {}\n"


def ask(text, suffix=".patch"):  # the random file name is taken out of the output
    with tempfile.NamedTemporaryFile("w", suffix=suffix) as f:
        f.write(text)
        f.flush()
        got = subprocess.run([sys.executable, "-I", str(CHECK), sys.argv[1], f.name], capture_output=True, text=True)
        got.stdout = got.stdout.replace(f.name, "")
        return got


def run(line, place):
    head = "Description: a change\n" + (f" {line}\n" if place == "description" else "") + "Forwarded: not-needed\n---\n--- a/f.cpp\n+++ b/f.cpp\n@@ -1,3 +1,3 @@\n int a;\n"
    mark = {"added": "+", "context": " ", "removed": "-"}.get(place)
    return ask(head + (f"{mark}{line}\n" if mark else "") + " int b;\n")


wrong = 0
missed = {}
for form, line in bad:
    for place in ("added", "context", "removed", "description"):
        got = run(line, place)
        if got.returncode != 1 or any(plain(v) in got.stdout for v in mm):
            wrong += 1
            missed.setdefault(form, []).append(place)
for form, places in missed.items():
    print("not found:", form, "in", len(places), "places")
for line in good:
    if run(line, "context").returncode != 0:
        wrong += 1
        print("taken for a value: look-alike", good.index(line))
owned = ask(OWNED.format(number)).returncode
if owned != 0:
    wrong += 1
    print("an owner's own line is taken for a fault")
if ask(OWNED.format(number) + f"--- a/README.md\n+++ b/README.md\n@@ -1,1 +1,2 @@\n a\n+the eyes stand {number} mm apart\n").returncode != 1:
    wrong += 1
    print("not found: the file after an owner")
absent = subprocess.run([sys.executable, "-I", str(CHECK), sys.argv[1], "/nonexistent.patch"], capture_output=True).returncode
wrong += absent != 2
print(f"test-check-eye-distance: {len(bad)} lines of {len({f for f, _ in bad})} forms in 4 places, {len(good)} look-alikes, a missing file exits {absent}: {'PASS' if not wrong else f'{wrong} WRONG'}")
sys.exit(bool(wrong))
