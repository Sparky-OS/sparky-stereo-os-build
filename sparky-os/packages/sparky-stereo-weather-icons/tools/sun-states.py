#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The Sun's three states in the Sparky Stereo Real Weather look, made from the approved clear-day pairs (row 857).

Quiet is the approved sun itself (weather-clear), untouched. Active is the pilot Daniel approved on 2026-12-17: the
corona and the disc's brightest regions livelier, the same numbers. Flaring is the active sun with a flash on the disc,
the pilot's flash at 64 px and above and a stronger one at 48 px and below, so it reads at 16 to 48 px. A state changes
light and colour only: each eye is changed from its own pixels about its own disc, so every part keeps the depth the
approved pair has and the flash lies on the disc's plane. No depth number of ours.

  sun-states.py stills THEME                 weather-clear-active.png and weather-clear-flaring.png beside
                                             weather-clear.png in THEME/stereo/NxN/status, every size
  sun-states.py loops THEME TOOL WORK        their hover loops from weather-clear.loop.jxl's own frames: TOOL is
                                             weather-loop-frames (split and join), WORK a scratch folder
  sun-states.py sheet THEME OUT              a marked pair (.pns) with quiet, active and flaring in three rows, every size
  sun-states.py measure THEME                each size: the disc's shift eye against eye in each state, the flash's
                                             shift, and how much flaring differs from active (the pilot's flash beside)
"""
import os
import shutil
import struct
import subprocess
import sys
import zlib

import numpy as np
import png  # python3-png: 16-bit RGBA both ways

SIZES = [256, 128, 64, 48, 32, 24, 22, 16]
NAME = 'weather-clear'
STATES = ('active', 'flaring')
FLASH_COLOUR = np.array([1.0, 0.97, 0.85])


def pad_of(size):
    # sTER: the right view starts at a multiple of 8 columns (PNG Extensions 1.4.0, 3.6)
    return 7 - ((size - 1) % 8)


def folder(theme, size):
    return os.path.join(theme, 'stereo', '%dx%d' % (size, size), 'status')


def read_png(path):
    width, height, rows, info = png.Reader(filename=path).asRGBA()
    pixels = np.array([np.array(r, dtype=np.uint16) for r in rows]).reshape(height, width, 4).astype(np.float64)
    return pixels / (65535.0 if info['bitdepth'] == 16 else 255.0)


def chunks(data):
    offset, found = 8, []
    while offset < len(data):
        length, = struct.unpack('>I', data[offset:offset + 4])
        found.append((data[offset + 4:offset + 8], data[offset:offset + 12 + length]))
        offset += 12 + length
    return found


def write_png(path, pixels, ancillary):
    """16-bit RGBA, with the approved file's own ancillary chunks (sRGB, sTER) right after IHDR, as it has them."""
    height, width = pixels.shape[:2]
    rows = np.round(np.clip(pixels, 0, 1) * 65535).astype(np.uint16).reshape(height, width * 4)
    out = path + '.new'
    with open(out, 'wb') as f:
        png.Writer(width, height, greyscale=False, alpha=True, bitdepth=16, compression=9).write(f, rows)
    data = open(out, 'rb').read()
    parts = chunks(data)
    assert parts[0][0] == b'IHDR'
    body = b''.join(raw for kind, raw in parts[1:])
    open(out, 'wb').write(data[:8] + parts[0][1] + b''.join(ancillary) + body)
    os.replace(out, path)


def pair_of(pixels, size):
    pad = pad_of(size)
    return pixels[:, :size], pixels[:, size + pad:size + pad + size]


def disc(eye):
    """The Sun's disc as the pilot measured it: the bright opaque core; centre and radius from its area."""
    lum = (0.2126 * eye[..., 0] + 0.7152 * eye[..., 1] + 0.0722 * eye[..., 2]) * eye[..., 3]
    core = lum >= np.quantile(lum[eye[..., 3] > 0.5], 0.5) if (eye[..., 3] > 0.5).any() else lum > 0
    core &= eye[..., 3] > 0.9
    ys, xs = np.nonzero(core)
    return xs.mean(), ys.mean(), np.sqrt(core.sum() / np.pi)


def flash_parameters(size):
    """The flash's width (a Gaussian sigma: a share of the disc's radius, with a floor in pixels) and its gain (above 1
    the core is saturated). The pilot's flash at 64 px and above; at 48 px and below a pixel wide at least and saturated,
    so it is still a flash and not a tint at 16 to 48 px."""
    if size >= 64:
        return 0.22, 0.6, 1.0
    return 0.22, 1.0, 1.6


def ramp(t):
    """a soft edge one pixel wide: 0 before, 1 after, so a boundary moved by part of a pixel changes pixels by that part"""
    return np.clip(t + 0.5, 0.0, 1.0)


def state(eye, which, size, where):
    """One eye of one frame in a state. where: that eye's disc as measured on the approved still: 'face' and 'limb' (the
    centre of the disc's face and of its outline, each moved in the right eye by that part's own disparity), 'r' (the
    disc's radius, as the pilot measured it) and 'bright' (the luminance of the disc's brightest fifth, from the left view,
    the same for both eyes). The pilot's numbers, with soft edges and one geometry for the pair.
    The approved disc is a dome: measured ring by ring on the pair, its face stands about 0.8 px popped at the centre and
    0.5 px at 0.8 of the radius, its outline 0.08 px, and the rays pop out again to about 0.7 px at twice the radius, at
    every size. So the edges of the regions the pilot changes (the corona outside the disc, the brightest fifth inside it)
    lie on the outline and follow the outline's disparity; inside and outside those edges a gain is the same for both eyes,
    so every part keeps its depth. Only the flash is drawn on the face, at the face's disparity."""
    out = eye.copy()
    if which == 'quiet':
        return out
    h, w = eye.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    r = where['r']
    to_face = np.hypot(xx - where['face'][0], yy - where['face'][1])
    to_limb = np.hypot(xx - where['limb'][0], yy - where['limb'][1])
    corona = ramp(to_limb - r)[..., None]
    lum = 0.2126 * eye[..., 0] + 0.7152 * eye[..., 1] + 0.0722 * eye[..., 2]
    bright = ((1 - ramp(to_limb - r)) * np.clip((lum - where['bright']) / 0.02 + 0.5, 0, 1))[..., None]
    # active: the corona and the disc's brightest regions livelier, colour kept: 1.35, 1.25 and 1.15 (the pilot's numbers)
    out[..., :3] = np.clip(eye[..., :3] * (1 + 0.35 * corona), 0, 1)
    out[..., 3:] = np.clip(eye[..., 3:] * (1 + 0.25 * corona), 0, 1)
    out[..., :3] = np.clip(out[..., :3] * (1 + 0.15 * bright), 0, 1)
    if which == 'flaring':
        # a flash on the disc's face near its upper right limb, at the same place on the face in both eyes
        share, floor, gain = flash_parameters(size)
        fx = where['face'][0] + 0.62 * r * np.cos(np.radians(-35))
        fy = where['face'][1] + 0.62 * r * np.sin(np.radians(-35))
        sigma = max(share * r, floor)
        g = np.clip(gain * np.exp(-((xx - fx) ** 2 + (yy - fy) ** 2) / (2 * sigma ** 2)), 0, 1)[..., None]
        out[..., :3] = out[..., :3] * (1 - g) + FLASH_COLOUR * g
        out[..., 3:] = np.maximum(out[..., 3:], g * (1 - ramp(to_limb - 1.15 * r))[..., None])
    return out


def pilot_state(eye, which, size):
    """The pilot as Daniel saw it (evidence/scripts-build/pilot.py of row 857): each eye's own disc(), hard edges, the
    flash's width max(0.22 r, 0.6 px) at gain 1. Kept for the measurement beside the new flash, never for the icons."""
    out = eye.copy()
    if which == 'quiet':
        return out
    h, w = eye.shape[:2]
    cx, cy, r = disc(eye)
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.hypot(xx - cx, yy - cy) / max(r, 1e-6)
    corona = (d > 1.0)[..., None]
    lum = 0.2126 * eye[..., 0] + 0.7152 * eye[..., 1] + 0.0722 * eye[..., 2]
    bright = ((d <= 1.0) & (lum > np.quantile(lum[d <= 1.0], 0.8)))[..., None]
    out[..., :3] = np.where(corona, np.clip(eye[..., :3] * 1.35, 0, 1), out[..., :3])
    out[..., 3:] = np.where(corona, np.clip(eye[..., 3:] * 1.25, 0, 1), out[..., 3:])
    out[..., :3] = np.where(bright, np.clip(out[..., :3] * 1.15, 0, 1), out[..., :3])
    if which == 'flaring':
        fx, fy = cx + 0.62 * r * np.cos(np.radians(-35)), cy + 0.62 * r * np.sin(np.radians(-35))
        sigma = max(0.22 * r, 0.6)
        g = np.exp(-((xx - fx) ** 2 + (yy - fy) ** 2) / (2 * sigma ** 2))[..., None]
        out[..., :3] = out[..., :3] * (1 - g) + FLASH_COLOUR * g
        out[..., 3:] = np.maximum(out[..., 3:], g * (d <= 1.15)[..., None])
    return out


def sample(image, dx, dy):
    """image moved by (dx, dy) pixels, bilinear, edges held"""
    h, w = image.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    x, y = np.clip(xx + dx, 0, w - 1), np.clip(yy + dy, 0, h - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    x1, y1 = np.minimum(x0 + 1, w - 1), np.minimum(y0 + 1, h - 1)
    fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    return (image[y0, x0] * (1 - fx) * (1 - fy) + image[y0, x1] * fx * (1 - fy) + image[y1, x0] * (1 - fx) * fy
            + image[y1, x1] * fx * fy)


def lum(eye):
    return (0.2126 * eye[..., 0] + 0.7152 * eye[..., 1] + 0.0722 * eye[..., 2]) * eye[..., 3]


def aligned_shift(left, right, mask, value=lum):
    """Where what mask covers stands in the right view against the left one (x, y), to 0.02 px: the disparity measured
    from the pixels by laying one view onto the other"""
    ys, xs = np.nonzero(mask)
    y0, y1 = max(ys.min() - 3, 0), min(ys.max() + 4, mask.shape[0])
    x0, x1 = max(xs.min() - 3, 0), min(xs.max() + 4, mask.shape[1])
    left, right, mask = left[y0:y1, x0:x1], right[y0:y1, x0:x1], mask[y0:y1, x0:x1]
    target = value(left)

    def cost(dx, dy):
        return (((value(sample(right, dx, dy)) - target) ** 2) * mask).sum()
    best = min(((cost(dx, dy), dx, dy) for dx in np.arange(-2, 2.01, 0.25) for dy in np.arange(-2, 2.01, 0.25)))
    for step in (0.1, 0.02):
        _, bx, by = best
        best = min(((cost(dx, dy), dx, dy) for dx in np.arange(bx - 5 * step, bx + 5.01 * step, step)
                    for dy in np.arange(by - 5 * step, by + 5.01 * step, step)))
    # the right view read (dx, dy) further on matches the left: there it stands at left + (dx, dy)
    return best[1], best[2]


def face(size, where):
    """The disc's face: inside 0.7 of the disc's radius (the core radius of disc() is about 0.77 of it), a pixel at least"""
    yy, xx = np.mgrid[0:size, 0:size]
    return (np.hypot(xx - where[0], yy - where[1]) <= max(0.7 * 1.3 * where[2], 1.2)).astype(np.float64)


def ring(size, where):
    """the disc's outline: from 0.8 to 1.25 of the disc's radius"""
    yy, xx = np.mgrid[0:size, 0:size]
    d = np.hypot(xx - where[0], yy - where[1]) / (1.3 * where[2])
    return ((d >= 0.8) & (d <= 1.25)).astype(np.float64)


def approved(theme, size):
    """The approved pair and where its disc is in each eye. The disc is found in the left view (disc(), the pilot's
    measure); in the right view the disc's face is that place moved by the face's own disparity and its outline by the
    outline's, each measured on the pair by laying the right view onto the left one. So both eyes are changed about the
    same disc, every part at the depth it has, and a flash drawn on the face lies on the face's plane. (The pilot took each
    eye's disc() on its own: brightness-weighted, it found the disc between the face and the outline, near the outline at
    small sizes, so its flash stood behind the face there.)"""
    path = os.path.join(folder(theme, size), NAME + '.png')
    pixels = read_png(path)
    left, right = pair_of(pixels, size)
    ancillary = [raw for kind, raw in chunks(open(path, 'rb').read()) if kind in (b'sRGB', b'sTER', b'gAMA', b'iCCP', b'cHRM')]
    cx, cy, r = disc(left)
    fx, fy = aligned_shift(left, right, face(size, (cx, cy, r)))
    lx, ly = aligned_shift(left, right, ring(size, (cx, cy, r)), lambda e: e[..., 3])
    yy, xx = np.mgrid[0:size, 0:size]
    lum = 0.2126 * left[..., 0] + 0.7152 * left[..., 1] + 0.0722 * left[..., 2]
    bright = float(np.quantile(lum[np.hypot(xx - cx, yy - cy) <= r], 0.8))
    where_left = {'face': (cx, cy), 'limb': (cx, cy), 'r': r, 'bright': bright}
    where_right = {'face': (cx + fx, cy + fy), 'limb': (cx + lx, cy + ly), 'r': r, 'bright': bright}
    return pixels, left, right, ancillary, (where_left, where_right)


def stills(theme):
    for size in SIZES:
        pixels, left, right, ancillary, (dl, dr) = approved(theme, size)
        for which in STATES:
            out = pixels.copy()
            pad = pad_of(size)
            out[:, :size] = state(left, which, size, dl)
            out[:, size + pad:size + pad + size] = state(right, which, size, dr)
            target = os.path.join(folder(theme, size), '%s-%s.png' % (NAME, which))
            write_png(target, out, ancillary)
            print(target)


def loops(theme, tool, work):
    env = dict(os.environ, QT_QPA_PLATFORM='offscreen', LC_ALL='C.UTF-8')
    for size in SIZES:
        _, _, _, _, (dl, dr) = approved(theme, size)
        source = os.path.join(folder(theme, size), NAME + '.loop.jxl')
        split = os.path.join(work, str(size), 'approved')
        shutil.rmtree(os.path.join(work, str(size)), ignore_errors=True)
        subprocess.run([tool, 'split', source, split], check=True, env=env, stdout=subprocess.DEVNULL)
        frames = [int(line.split()[0]) for line in open(os.path.join(split, 'frames.txt')) if line.strip()]
        for which in STATES:
            made = os.path.join(work, str(size), which)
            os.makedirs(made)
            for keep in ('frames.txt', 'packet.xml', 'profile.icc'):
                if os.path.exists(os.path.join(split, keep)):
                    shutil.copy(os.path.join(split, keep), made)
            for index in frames:
                for eye, where in (('left', dl), ('right', dr)):
                    name = '%03d-%s.png' % (index, eye)
                    pixels = read_png(os.path.join(split, name))
                    write_png(os.path.join(made, name), state(pixels, which, size, where), [])
            target = os.path.join(folder(theme, size), '%s-%s.loop.jxl' % (NAME, which))
            subprocess.run([tool, 'join', made, target], check=True, env=env, stdout=subprocess.DEVNULL)
            print(target, len(frames), 'frames')


def write_pns(left, right, path, texts):
    from PIL import Image, ImageDraw, ImageFont
    h, w = left.shape[:2]
    assert w % 8 == 0  # the sheet's eye width is a multiple of 8: no padding column
    font_file = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
    images = []
    for eye in (left, right):
        img = Image.fromarray((np.clip(eye, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
        draw = ImageDraw.Draw(img)
        for x, y, text, size in texts:  # the same in both eyes: at the screen plane
            draw.text((x, y), text, font=ImageFont.truetype(font_file, size), fill=(230, 230, 230, 255))
        images.append(img)
    sheet = Image.new('RGBA', (2 * w, h))
    sheet.paste(images[0], (0, 0))
    sheet.paste(images[1], (w, 0))
    sheet.save(path + '.tmp', 'PNG')
    data = open(path + '.tmp', 'rb').read()
    os.remove(path + '.tmp')
    end = 8 + 12 + struct.unpack('>I', data[8:12])[0]
    mark = struct.pack('>I', 1) + b'sTER\x01' + struct.pack('>I', zlib.crc32(b'sTER\x01') & 0xffffffff)
    open(path, 'wb').write(data[:end] + mark + data[end:])


def sheet(theme, out):
    """The approved sheet's layout: one row per state, every size, cells of 272 px on Oxygen's dark panel colour."""
    cell, background = 272, np.array([49, 54, 59, 255]) / 255.0
    rows = [('quiet', NAME + '.png', 'quiet: the approved sun (weather-clear), unchanged'),
            ('active', NAME + '-active.png', 'active: X-ray class C (the approved pilot)'),
            ('flaring', NAME + '-flaring.png', 'flaring: X-ray class M or X (the flash stronger at 48 px and below)')]
    width = ((cell * len(SIZES) + 32 + 15) // 16) * 16
    height = 60 + cell * len(rows) + 40
    eyes = [np.zeros((height, width, 4)), np.zeros((height, width, 4))]
    for e in eyes:
        e[...] = background
    texts = [(16, 12, 'Sparky Stereo Real Weather sun: quiet, active, flaring (row 857; the icons as made for the package)', 18)]
    for r, (_, file, label) in enumerate(rows):
        texts.append((16, 44 + r * cell, label, 14))
        for i, size in enumerate(SIZES):
            pair = pair_of(read_png(os.path.join(folder(theme, size), file)), size)
            x = 16 + i * cell + (cell - size) // 2
            y = 64 + r * cell + (cell - 8 - size) // 2
            for e, view in zip(eyes, pair):
                region = e[y:y + size, x:x + size]
                a = view[..., 3:]
                region[..., :3] = view[..., :3] * a + region[..., :3] * (1 - a)
    texts.append((16, height - 30, 'Solar disc: Courtesy of STEREO/SECCHI consortium. STEREO Ahead EUVI, 304 Å, 2024-05-10, false colour.', 13))
    write_pns(eyes[0], eyes[1], out, texts)
    print(out)


def premultiplied(eye):
    """colour times alpha, alpha kept: what an eye adds to the screen"""
    out = eye.copy()
    out[..., :3] = eye[..., :3] * eye[..., 3:]
    return out


def energy(change):
    """a change's size per pixel, colour and alpha together"""
    return np.abs(change).sum(axis=2)


def centroid(diff):
    m = np.abs(diff[..., :3]).sum(axis=2)
    if m.max() <= 0:
        return float('nan'), float('nan')
    m = np.where(m > 0.25 * m.max(), m, 0)
    ys, xs = np.nonzero(m)
    return (xs * m[ys, xs]).sum() / m[ys, xs].sum(), (ys * m[ys, xs]).sum() / m[ys, xs].sum()


def measure(theme):
    print('size  right view against left (x, y), px; negative x is popped')
    print('      the disc\'s face (aligned): quiet | active | flaring   its outline (alpha): quiet | active | flaring'
          '   the flash: new | pilot')
    for size in SIZES:
        files = {w: pair_of(read_png(os.path.join(folder(theme, size), NAME + ('' if w == 'quiet' else '-' + w) + '.png')), size)
                 for w in ('quiet',) + STATES}
        _, left, right, _, (wl, wr) = approved(theme, size)
        where = (wl['face'][0], wl['face'][1], wl['r'])
        faces = ['%+.2f,%+.2f' % aligned_shift(files[w][0], files[w][1], face(size, where)) for w in ('quiet',) + STATES]
        limbs = ['%+.2f,%+.2f' % aligned_shift(files[w][0], files[w][1], ring(size, where), lambda e: e[..., 3])
                 for w in ('quiet',) + STATES]
        flash = []
        pilot = (pilot_state(left, 'flaring', size), pilot_state(right, 'flaring', size))
        pilot_active = (pilot_state(left, 'active', size), pilot_state(right, 'active', size))
        for made, base in ((files['flaring'], files['active']), (pilot, pilot_active)):
            cl = centroid(made[0] - base[0])
            cr = centroid(made[1] - base[1])
            flash.append('%+.2f,%+.2f' % (cr[0] - cl[0], cr[1] - cl[1]))
        print('%4d  %s | %s | %s   %s | %s | %s   %s | %s' % (size, *faces, *limbs, *flash))
    # each change on its own, right against left: what active changes (around the outline: the corona's edge) against the
    # outline's disparity, and the flash alone (flaring minus active) against the face's; nothing else is changed
    print('size  the change active makes, on the outline ring | the outline (quiet)    the flash alone | the face (quiet)')
    for size in SIZES:
        files = {w: pair_of(read_png(os.path.join(folder(theme, size), NAME + ('' if w == 'quiet' else '-' + w) + '.png')), size)
                 for w in ('quiet',) + STATES}
        _, left, right, _, (wl, wr) = approved(theme, size)
        where = (wl['face'][0], wl['face'][1], wl['r'])
        delta = [premultiplied(files['active'][i]) - premultiplied(files['quiet'][i]) for i in (0, 1)]
        flash = [premultiplied(files['flaring'][i]) - premultiplied(files['active'][i]) for i in (0, 1)]
        yy, xx = np.mgrid[0:size, 0:size]
        d = np.hypot(xx - where[0], yy - where[1]) / where[2]
        edge = ((d >= 0.6) & (d <= 1.6)).astype(np.float64)
        a = aligned_shift(delta[0], delta[1], edge, energy)
        b = aligned_shift(files['quiet'][0], files['quiet'][1], ring(size, where), lambda e: e[..., 3])
        c = aligned_shift(flash[0], flash[1], (d <= 1.3).astype(np.float64), energy)
        f = aligned_shift(files['quiet'][0], files['quiet'][1], face(size, where))
        print('%4d  %+.2f,%+.2f | %+.2f,%+.2f    %+.2f,%+.2f | %+.2f,%+.2f' % (size, *a, *b, *c, *f))
    # how much flaring differs from active at 22 px, new against the pilot's flash (left eye; luminance 0 to 1)
    size = 22
    _, left, right, _, (wl, wr) = approved(theme, size)
    for label, made, active in (('new', state(left, 'flaring', size, wl), state(left, 'active', size, wl)),
                                ('pilot', pilot_state(left, 'flaring', size), pilot_state(left, 'active', size))):
        d = lum(made) - lum(active)
        print('22 px flaring - active, %s: largest %.3f, sum %.2f, pixels brighter by 0.10 or more %d, by 0.25 or more %d'
              % (label, d.max(), d.sum(), (d >= 0.10).sum(), (d >= 0.25).sum()))
    # the new active against the pilot's active (both eyes, every size): the same numbers, soft edges
    for size in SIZES:
        _, left, right, _, (wl, wr) = approved(theme, size)
        a = [np.abs(state(e, 'active', size, w) - pilot_state(e, 'active', size))[..., :3].max() for e, w in ((left, wl), (right, wr))]
        m = [np.abs(state(e, 'active', size, w) - pilot_state(e, 'active', size))[..., :3].mean() for e, w in ((left, wl), (right, wr))]
        print('%4d px active, new against the pilot: largest difference left %.3f right %.3f, mean %.4f %.4f' % (size, *a, *m))


if __name__ == '__main__':
    command = sys.argv[1] if len(sys.argv) > 1 else ''
    if command == 'stills' and len(sys.argv) == 3:
        stills(sys.argv[2])
    elif command == 'loops' and len(sys.argv) == 5:
        loops(*sys.argv[2:5])
    elif command == 'sheet' and len(sys.argv) == 4:
        sheet(*sys.argv[2:4])
    elif command == 'measure' and len(sys.argv) == 3:
        measure(sys.argv[2])
    else:
        sys.exit(__doc__)
