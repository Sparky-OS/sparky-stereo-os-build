#!/usr/bin/python3
"""Read text from the centered dialog in a synthetic guest scanout."""
from io import BytesIO
import subprocess
import sys

from PIL import Image, ImageOps, ImageStat


def main():
    image = Image.open(BytesIO(sys.stdin.buffer.read())).convert('L')
    width, height = image.size
    center = image.crop((width // 4, height // 4, 3 * width // 4, 3 * height // 4))
    if ImageStat.Stat(center).median[0] < 128:
        center = ImageOps.invert(center)
    # A light, enlarged, two-tone image gives the dark theme readable text.
    text_image = center.resize((center.width * 2, center.height * 2))
    text_image = text_image.point(lambda pixel: 255 if pixel > 128 else 0)
    encoded = BytesIO()
    text_image.save(encoded, format='PNG')
    return subprocess.run(
        ['tesseract', 'stdin', 'stdout', '-l', 'eng', '--psm', '11'],
        input=encoded.getvalue()).returncode


if __name__ == '__main__':
    raise SystemExit(main())
