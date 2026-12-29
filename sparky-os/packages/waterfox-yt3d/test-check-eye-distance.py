#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/29
# Copyright 2026 under the GNU GPL3 License
"""test-check-eye-distance.py LAYER: check-eye-distance.py on planted patches, made here from the values LAYER gives (none is written in this
file): each form in an added, a context and a removed line and in a description must fail, each look-alike must pass, the exit status read."""
import importlib.util
import pathlib
import subprocess
import sys
import tempfile
from decimal import Decimal

CHECK = pathlib.Path(__file__).with_name("check-eye-distance.py")
spec = importlib.util.spec_from_file_location("check", CHECK)
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)
mm = sorted({v for v in check.values(sys.argv[1]) if v > 10})
plain = lambda v: format(v.normalize(), "f")
bad = []
for v in mm:
    a, metres = plain(v), plain(v / 1000)
    bad += [f"constexpr double kFlatEyesMm = {a};", f"constexpr double kFlatEyesMm = {a}.0;" if "." not in a else f"kFlatEyesMm = {a}0;", f"const float eyeDistance = {metres}f;",
            f"  double eyes = {metres};", f"static double interpupillary({metres});", f"// the two eyes stand {a} mm apart", f"// {a} millimetres", f"{plain(v / 10)} cm between the eyes",
            f"#define EYE_SEPARATION_MM {a}", f"const separation = {metres};", f"offset.x = {metres};", f"the eyes are {a.replace('.', ',')} mm apart", f"ipd: {a}"]
number = plain(max(mm))
good = [f"@@ -{number},7 +{number},9 @@ the two eyes' separation", f" kwin +stereo3d{number}, build-{number}.sh, the eyes apart", "double eyes = 0.0;", "double eyesMm = 0;",
        f" color: rgb({number}, 0, 0);", "eyes = policy->sceneEyeDistance(kind, &eyesMm);", f" frame {number}: 12 draws", "the screen plane at 1000 mm"]


def run(line, place):  # the random file name is taken out of the output
    head = "Description: a change\n" + (f" {line}\n" if place == "description" else "") + "Forwarded: not-needed\n---\n--- a/f.cpp\n+++ b/f.cpp\n@@ -1,3 +1,3 @@\n int a;\n"
    mark = {"added": "+", "context": " ", "removed": "-"}.get(place)
    with tempfile.NamedTemporaryFile("w", suffix=".patch") as f:
        f.write(head + (f"{mark}{line}\n" if mark else "") + " int b;\n")
        f.flush()
        got = subprocess.run([sys.executable, "-I", str(CHECK), sys.argv[1], f.name], capture_output=True, text=True)
        got.stdout = got.stdout.replace(f.name, "")
        return got


wrong = 0
for line in bad:
    for place in ("added", "context", "removed", "description"):
        got = run(line, place)
        if got.returncode != 1 or any(plain(v) in got.stdout for v in mm):
            wrong += 1
            print("not found:", place, "form", bad.index(line))
for line in good:
    got = run(line, "context") if not line.startswith("@@") else run(line[0:], "context")
    if got.returncode != 0:
        wrong += 1
        print("taken for a value:", "look-alike", good.index(line))
absent = subprocess.run([sys.executable, "-I", str(CHECK), sys.argv[1], "/nonexistent.patch"], capture_output=True).returncode
wrong += absent != 2
print(f"test-check-eye-distance: {len(bad)} forms in 4 places, {len(good)} look-alikes, a missing file exits {absent}: {'PASS' if not wrong else f'{wrong} WRONG'}")
sys.exit(bool(wrong))
