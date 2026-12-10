#!/usr/bin/python3 -I
"""Row 681: one line per probe target and the file calls of a server-away row (FOLDER holds timeline.txt, probe-*.tsv)."""
import pathlib
import re
import sys

d = pathlib.Path(sys.argv[1])
tl = (d / 'timeline.txt').read_text(encoding='utf-8').splitlines()
for line in tl:
    print('  ' + line)
for p in sorted(d.glob('probe-*.tsv')):
    rows = [r.split('\t') for r in p.read_text(encoding='utf-8').splitlines()[1:] if r]
    if not rows:
        print(f'{p.stem}: no answers')
        continue
    ms = [float(r[2]) for r in rows]
    bad = [r for r in rows if r[3] != 'ok']
    slow = [r for r in rows if float(r[2]) >= 1000]
    worst = max(rows, key=lambda r: float(r[2]))
    print(f'{p.stem}: {len(rows)} answers, longest {max(ms) / 1000:.1f} s at t={worst[0]} s, '
          f'{len(slow)} took 1 s or more, {len(bad)} not ok' + (f' ({bad[0][3]})' if bad else ''))
