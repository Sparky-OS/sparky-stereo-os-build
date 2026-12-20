# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the actual decoded panel. A successful login alone cannot detect a second fit."""
from pathlib import Path
from statistics import median
import os
import sys

width, height = map(int, os.environ["REPLICA_SOURCE"].split("x"))
radius = height // 6
if sys.argv[1] == "paint":
    # The existing GL fixture draws its changing frame numbers over this image.
    with open("fit.ppm", "wb") as image:
        image.write(f"P6\n{width} {height}\n255\n".encode())
        row = bytes([220]) * width * 3
        side = (width // 2 - radius) * 3
        middle = row[:side] + bytes([40]) * (6 * radius) + row[:side]
        for y in range(height):
            image.write(middle if height // 2 - radius <= y < height // 2 + radius else row)
    raise SystemExit(0)


def edges(lines, bright):
    # Sample several lines through the middle of each eye. Ignore a one-pixel
    # border when finding the dark square. Neither the frame code nor any bars
    # belong to the square.
    spans = []
    for line in lines:
        hits = [i for i, value in enumerate(line)
                if (value > 120) == bright and (bright or 1 < i < len(line) - 2)]
        if not hits:
            raise SystemExit("FAIL missing picture or square")
        spans.append((hits[0], hits[-1] + 1))
    return tuple(map(median, zip(*spans)))


capture = max(Path().glob("taken-*.ppm"), key=lambda p: int(p.name.split("-")[1]), default=None)
if capture is None:
    raise SystemExit("FAIL no decoded picture for measurement")
with capture.open("rb") as image:
    if [image.readline() for _ in range(3)] != [b"P6\n", b"2340 1080\n", b"255\n"]:
        raise SystemExit("FAIL unexpected decoded panel size")
    green = image.read()[1::3]
if len(green) != 2340 * 1080:
    raise SystemExit("FAIL short picture")

scale = min(1170 / width, 1080 / height)
top = (1080 - round(height * scale)) // 2
side = radius * 2 * scale
print("Expected scale", scale, "top and bottom bars", top, "square side", side, "in", capture.name)
for eye in range(2):
    start = eye * 1170
    rows = [green[y * 2340 + start:y * 2340 + start + 1170] for y in range(510, 571, 6)]
    left, right = edges(rows, True)
    first, last = edges([green[start + x::2340] for x in range(820, 1100, 20)], True)
    x1, x2 = edges(rows, False)
    y1, y2 = edges([green[start + x::2340][310:770] for x in range(560, 611, 5)], False)
    dx, dy = x2 - x1, y2 - y1
    bars = (left, first, 1170 - right, 1080 - last)
    print("Eye", eye + 1, "bars LTRB", bars, "square", dx, dy)
    if max(left, 1170 - right, abs(first - top), abs(1080 - last - top),
           abs(dx - side), abs(dy - side), abs(dx - dy),
           abs((x1 + x2) / 2 - 585), abs((y1 + y2) / 2 - 230)) > 1:
        raise SystemExit("FAIL replica geometry")
print("PASS decoded replica geometry within one pixel in both eyes")
