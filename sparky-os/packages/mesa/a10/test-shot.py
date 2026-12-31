#!/usr/bin/env python3
"""test-shot.py SHOT PAIR.ppm FILM.ppm: the judge of the hardware rows on good captures and on the faults it is there for.

PAIR.ppm is a capture of "window egl pair" and FILM.ppm one of the marked film, both kept by rows.sh. Each fault is made from
them: two tiles of 8x8 exchanged in every 64 (in both eyes or inside one), the rows of a wrong pitch, the eyes exchanged, one
picture in both eyes, one eye black or nearly half black, half the width. Exit 0 when each good capture passes and each fault
fails.
Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np

shot, pair, film = sys.argv[1:4]


def load(name):
    with open(name, 'rb') as f:
        f.readline()
        w, h = map(int, f.readline().split())
        f.readline()
        return np.frombuffer(f.read(), np.uint8).reshape(h, w, 3).copy()


def tiles(a):
    b = a.copy()
    for x in range(0, a.shape[1] - 63, 64):
        b[:, x:x + 8], b[:, x + 8:x + 16] = a[:, x + 8:x + 16], a[:, x:x + 8]
    return b


p, f = load(pair), load(film)
s = p.shape[1] // 2
one, part, blocks = f.copy(), f.copy(), f.copy()
one[:, :s] = tiles(f[:, :s])
part[:, :int(s * 0.45)] = 0
blocks[:, s:s + 256], blocks[:, s + 256:s + 512] = f[:, s + 256:s + 512], f[:, s:s + 256]
rows = [('the capture as it is', 'pair', p, 0),
        ('tiles exchanged', 'pair', tiles(p), 1),
        ('rows of a wrong pitch', 'pair', np.stack([np.roll(r, 4 * y, axis=0) for y, r in enumerate(p)]), 1),
        ('eyes exchanged', 'pair', np.concatenate([p[:, s:], p[:, :s]], 1), 1),
        ('one picture in both eyes', 'pair', np.concatenate([p[:, :s], p[:, :s]], 1), 1),
        ('right eye black', 'pair', np.concatenate([p[:, :s], 0 * p[:, s:]], 1), 1),
        ('a flat screen', 'pair', p[:, :s], 1),
        ('one picture, wanted once', 'mono', p[:, :s], 0),
        ('one picture, tiles exchanged', 'mono', tiles(p[:, :s]), 1),
        ('nothing but black', 'mono', 0 * p, 1),
        ('the film as it is', 'film', f, 0),
        ('the film, tiles exchanged inside the left eye', 'film', one, 1),
        ('the film, two blocks of 256 columns exchanged inside the right eye', 'film', blocks, 1),
        ('the film, rows of a wrong pitch', 'film', np.stack([np.roll(r, 4 * y, axis=0) for y, r in enumerate(f)]), 1),
        ('the film, left eye 45 % black', 'film', part, 1),
        ('the film, left picture in both eyes', 'film', np.concatenate([f[:, :s], f[:, :s]], 1), 1),
        ('the film with its eyes exchanged', 'film', np.concatenate([f[:, s:], f[:, :s]], 1), 1),
        ('the film on a flat screen', 'film', f[:, :s], 1)]
wrong = 0
for name, kind, a, want in rows:
    with tempfile.NamedTemporaryFile(suffix='.ppm', delete=False) as t:
        t.write(b'P6\n%d %d\n255\n' % (a.shape[1], a.shape[0]) + a.tobytes())
    r = subprocess.run([shot, str(s), kind, '1280', '720'], env={**os.environ, 'SHOT_READ': t.name}, capture_output=True, text=True)
    os.unlink(t.name)
    wrong += r.returncode != want
    print(f'{"ok  " if r.returncode == want else "FAIL"} {name}: exit {r.returncode}, {r.stdout.strip()}')
print(f'{len(rows)} rows, {wrong} wrong')
sys.exit(wrong != 0)
