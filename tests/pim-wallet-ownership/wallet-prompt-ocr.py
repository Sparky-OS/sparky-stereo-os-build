#!/usr/bin/python3
"""Read text from the wallet or lock screen in a synthetic guest scanout."""
from io import BytesIO
import subprocess
import sys

from PIL import Image, ImageOps, ImageStat


def lock_password_field(image):
    width, height = image.size
    # The native Plasma password placeholder lies below the centered avatar.
    field = image.crop((width * 391 // 1000, height * 579 // 1000,
                        width * 53 // 100, height * 606 // 1000))
    low, high = field.getextrema()
    if low == high:
        return None
    field = ImageOps.autocontrast(ImageOps.invert(field))
    field = field.resize((field.width * 3, field.height * 3))
    return ImageOps.expand(field, border=12, fill=255)


def main():
    image = Image.open(BytesIO(sys.stdin.buffer.read())).convert('L')
    if sys.argv[1:] == ['lock-form']:
        text_image, mode = lock_password_field(image), '7'
    else:
        width, height = image.size
        center = image.crop((width // 4, height // 4, 3 * width // 4, 3 * height // 4))
        if ImageStat.Stat(center).median[0] < 128:
            center = ImageOps.invert(center)
        # A light, enlarged, two-tone image gives the dark theme readable text.
        text_image = center.resize((center.width * 2, center.height * 2))
        text_image = text_image.point(lambda pixel: 255 if pixel > 128 else 0)
        mode = '11'
    if text_image is None:
        return 1
    encoded = BytesIO()
    text_image.save(encoded, format='PNG')
    return subprocess.run(
        ['tesseract', 'stdin', 'stdout', '-l', 'eng', '--psm', mode],
        input=encoded.getvalue()).returncode


if __name__ == '__main__':
    raise SystemExit(main())
