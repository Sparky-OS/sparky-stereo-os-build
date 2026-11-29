#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
"""rebase-catalogue-patch.py TREE PATCH --lang LANG --out NEW_PATCH [--description TEXT]

A catalogue patch made for one version of a source stops applying when a later version changes the catalogues around
its hunks (package-translation-coverage: "the staged successor changed the patch context"). This writes, for one
language, the patch that the receiving version needs: TREE is that version unpacked with its whole series applied
(catalogue-series-replay.py --work leaves one in WORK/src); from PATCH it takes that language's gettext entries and its
localized desktop-type keys (Name[LANG]= and the like), and keeps only those TREE does not carry yet: each entry is
appended, word for word, at the end of its catalogue (a catalogue TREE lacks is created whole from the patch's post-image),
each key right after the last line of its group. An entry TREE carries with another translation is named and left as TREE
has it. The new patch is a plain unified diff against TREE, applied with -p1.

Exit 0: written (or nothing missing: then no file and a line saying so). Exit 1: a section cannot be placed. Exit 2: bad input."""
import argparse
import difflib
import importlib.util
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location('parity', HERE.parent.parent / 'tests' / 'translations-parity.py')
parity = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(parity)


def blocks(lines):
    """[(key, text)] of the entries whose lines the patch adds, in order; key is (msgctxt or None, msgid)."""
    out, cur = [], []

    def flush():
        if cur and any(added for _, added in cur):
            text = '\n'.join(l for l, _ in cur)
            entries = parity.read_po_text(text + '\n')
            for key in entries:
                out.append((key, text))
        cur.clear()

    for line, added in lines:
        if not line.strip():
            flush()
            continue
        cur.append((line, added))
    flush()
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('tree')
    ap.add_argument('patch')
    ap.add_argument('--lang', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--description', default='')
    a = ap.parse_args()
    tree = Path(a.tree)
    if not tree.is_dir():
        print(f'ERROR {tree}: not a folder')
        return 2
    changed = {}
    kept = []
    for target, lines in parity.patch_sections(Path(a.patch).read_text(encoding='utf-8')):
        po = re.search(r'(?:^|/)po/([^/]+)/[^/]+\.po$', target)
        if target.endswith('.po') and po:
            if po.group(1) != a.lang:
                continue
            path = tree / target
            if not path.exists():
                text = '\n'.join(l for l, added in lines if added).strip('\n') + '\n'
                changed[target] = ('', text)
                continue
            old = changed.get(target, (None, path.read_text(encoding='utf-8')))[1]
            have = parity.read_po_text(old)
            new = old
            for key, block in blocks(lines):
                if key in have:
                    if parity.read_po_text(block + '\n').get(key) != have[key]:
                        kept.append(f'{target}: {key[1][:60]!r} is carried with another translation; left as it is')
                    continue
                if key == (None, ''):
                    continue
                new = new.rstrip('\n') + '\n\n' + block + '\n'
                have[key] = True
            if new != old:
                changed[target] = (path.read_text(encoding='utf-8'), new)
            continue
        if re.search(r'\.(desktop|notifyrc|directory|actions)(\.in)?$', target):
            path = tree / target
            if not path.exists():
                print(f'FAIL {target}: the receiving tree has no such file')
                return 1
            old = changed.get(target, (None, path.read_text(encoding='utf-8')))[1]
            rows = old.split('\n')
            group = None
            for line, added in lines:
                s = line.strip()
                if s.startswith('[') and s.endswith(']'):
                    group = s
                    continue
                m = re.match(r'^([A-Za-z0-9-]+)\[([A-Za-z_@.-]+)\]=', s)
                if not (added and m and m.group(2) == a.lang):
                    continue
                if any(r.strip().startswith(f'{m.group(1)}[{a.lang}]=') for r in _group_rows(rows, group)):
                    continue
                at = _group_end(rows, group)
                if at is None:
                    print(f'FAIL {target}: group {group} is not in the receiving file')
                    return 1
                rows.insert(at, s)
            new = '\n'.join(rows)
            if new != old:
                changed[target] = (path.read_text(encoding='utf-8'), new)
    for k in kept:
        print(f'kept {k}')
    if not changed:
        print(f'nothing missing: {tree} carries every {a.lang} entry of {a.patch}')
        return 0
    out = []
    if a.description:
        out.append('Description: ' + a.description.replace('\n', '\n '))
        out.append('Author: Daniel Campos Ramos <Capitain_Jack@yahoo.com>')
        out.append('')
    for target, (old, new) in sorted(changed.items()):
        diff = difflib.unified_diff(old.splitlines(True) if old else [], new.splitlines(True),
                                    '/dev/null' if not old else f'a/{target}', f'b/{target}', n=3)
        out.append(''.join(diff).rstrip('\n'))
    Path(a.out).write_text('\n'.join(out) + '\n', encoding='utf-8')
    print(f'wrote {a.out}: {len(changed)} files')
    return 0


def _group_rows(rows, group):
    inside = group is None
    for r in rows:
        s = r.strip()
        if s.startswith('[') and s.endswith(']'):
            inside = s == group
            continue
        if inside:
            yield r


def _group_end(rows, group):
    """The index right after the last non-empty line of the group."""
    inside = group is None
    last = None
    for i, r in enumerate(rows):
        s = r.strip()
        if s.startswith('[') and s.endswith(']'):
            if inside and group is not None:
                break
            inside = s == group
            if inside:
                last = i + 1
            continue
        if inside and s:
            last = i + 1
    return last


if __name__ == '__main__':
    sys.exit(main())
