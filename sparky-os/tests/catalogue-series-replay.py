#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
"""catalogue-series-replay.py DSC [--replace NAME=PATCH] [--after NAME=PATCH] [--append PATCH] [--work DIR]

Replays a source package's quilt series one patch at a time, as dpkg-source applies it, with fuzz 0, after changing
the series as the options say: --replace puts another file in a patch's place, --after inserts a patch right after a named one,
--append adds a patch at the end (each may be given more than once). Then compiles every gettext catalogue the series
touched (msgfmt --check --check-format) and reads every desktop-type file it touched for a key given twice in one
group. It answers whether a catalogue patch lands where the series puts it: a hunk that appends to a catalogue no
earlier patch has created stops here, at its series line, instead of in a package build.

Runs where dpkg-source, patch and msgfmt are (a build container). Exit 0: every patch applies and every touched catalogue
compiles. Exit 1: the first patch that does not apply, or a catalogue that does not compile, is named. Exit 2: bad input."""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def targets(text):
    out = []
    for line in text.split('\n'):
        m = re.match(r'^\+\+\+ (\S+)', line)
        if m and m.group(1) != '/dev/null':
            t = m.group(1)
            out.append(t[2:] if t.startswith('b/') else t)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('dsc')
    ap.add_argument('--replace', action='append', default=[])
    ap.add_argument('--after', action='append', default=[])
    ap.add_argument('--append', action='append', default=[])
    ap.add_argument('--work')
    a = ap.parse_args()
    dsc = Path(a.dsc).resolve()
    if not dsc.is_file():
        print(f'ERROR {dsc}: no such .dsc')
        return 2
    work = Path(a.work or tempfile.mkdtemp(prefix='replay-', dir=os.environ.get('TMPDIR')))
    work.mkdir(parents=True, exist_ok=True)
    src = work / 'src'
    if src.exists():
        shutil.rmtree(src)
    x = subprocess.run(['dpkg-source', '--skip-patches', '-x', str(dsc), str(src)], capture_output=True, text=True)
    if x.returncode:
        print(f'ERROR dpkg-source -x {dsc.name}: {x.stderr.strip()[-400:]}')
        return 2
    series_file = src / 'debian/patches/series'
    entries = []
    for line in series_file.read_text(encoding='utf-8').split('\n'):
        line = line.split('#', 1)[0].strip()
        if line:
            parts = line.split()
            entries.append((parts[0], parts[1:], src / 'debian/patches' / parts[0]))
    names = [e[0] for e in entries]
    for spec in a.replace:
        name, path = spec.split('=', 1)
        if name not in names:
            print(f'ERROR --replace {name}: not in the series of {dsc.name}')
            return 2
        i = names.index(name)
        entries[i] = (name + ' (replaced by ' + path + ')', entries[i][1], Path(path).resolve())
    for spec in a.after:
        name, path = spec.split('=', 1)
        if name not in names:
            print(f'ERROR --after {name}: not in the series of {dsc.name}')
            return 2
        i = [e[0].split(' ')[0] for e in entries].index(name)
        entries.insert(i + 1, (os.path.basename(path) + ' (inserted)', [], Path(path).resolve()))
    for path in a.append:
        entries.append((os.path.basename(path) + ' (appended)', [], Path(path).resolve()))
    touched_po, touched_desktop = set(), set()
    for n, (name, opts, path) in enumerate(entries, 1):
        text = path.read_text(encoding='utf-8', errors='replace')
        strip = [o for o in opts if o.startswith('-p')] or ['-p1']
        r = subprocess.run(['patch', '--batch', '--forward', '--fuzz=0', '-s', strip[0], '-i', str(path)], cwd=src,
                           capture_output=True, text=True)
        if r.returncode:
            print(f'FAIL series entry {n} of {len(entries)}: {name} does not apply with fuzz 0:')
            print('  ' + (r.stdout + r.stderr).strip().replace('\n', '\n  ')[:1500])
            return 1
        for t in targets(text):
            if t.endswith('.po'):
                touched_po.add(t)
            if re.search(r'\.(desktop|notifyrc|directory|actions)(\.in)?$', t):
                touched_desktop.add(t)
    bad = 0
    for t in sorted(touched_po):
        p = src / t
        if not p.exists():
            continue
        r = subprocess.run(['msgfmt', '--check', '--check-format', '-o', '/dev/null', str(p)], capture_output=True,
                           text=True)
        if r.returncode:
            print(f'FAIL {t}: msgfmt: {r.stderr.strip()[:600]}')
            bad += 1
    for t in sorted(touched_desktop):
        p = src / t
        if not p.exists():
            continue
        seen, group = set(), ''
        for line in p.read_text(encoding='utf-8', errors='replace').split('\n'):
            s = line.strip()
            if s.startswith('[') and s.endswith(']'):
                group = s
                continue
            if '=' in s and not s.startswith('#'):
                k = (group, s.split('=', 1)[0].strip())
                if k in seen:
                    print(f'FAIL {t}: {k[1]} given twice in {group}')
                    bad += 1
                seen.add(k)
    print(f'{"FAIL" if bad else "ok  "} {dsc.name}: {len(entries)} series entries applied with fuzz 0, '
          f'{len(touched_po)} catalogues and {len(touched_desktop)} desktop files checked')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
