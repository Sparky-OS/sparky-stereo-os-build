#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: Apache-2.0
"""Check and install the skills of anthropics/skills that this package ships, unchanged.

check SOURCE          every skill folder of SOURCE/skills is named in debian/skills.tsv; every file of a shipped skill has
                      the bytes and the mode debian/upstream-files.sha256 records, and no other file is there
install SOURCE DEST   the same check, then the shipped skills copied byte for byte into
                      DEST/usr/share/anthropic-agent-skills/skills, the record of what was shipped and left out, and the
                      line that names the tree for the edition's skills engine and link helper (agent-skills/paths.d)
"""
import hashlib
import os
from pathlib import Path
import shutil
import stat
import sys

TREE = '/usr/share/anthropic-agent-skills'


def table(source):
    rows = []
    for line in (source / 'debian/skills.tsv').read_text(encoding='utf-8').splitlines():
        if not line or line.startswith('#'):
            continue
        name, decision, licence, tree, reason = line.split('\t')
        if decision not in ('ship', 'leave'):
            sys.exit(f'skills.tsv: {name}: decision must be ship or leave, not {decision}')
        rows.append(dict(name=name, decision=decision, licence=licence, tree=tree, reason=reason))
    return rows


def pin(source):
    values = {}
    for line in (source / 'debian/pin').read_text().splitlines():
        if line and not line.startswith('#'):
            key, value = line.split('=', 1)
            values[key] = value
    return values


def recorded(source):
    files = {}
    for line in (source / 'debian/upstream-files.sha256').read_text().splitlines():
        mode, digest, path = line.split(' ', 2)
        path = path.lstrip(' ')
        if not path.startswith('skills/') or '..' in path.split('/') or mode not in ('100644', '100755'):
            sys.exit(f'upstream-files.sha256: refused entry {line!r}')
        files[path] = (mode, digest)
    return files


def check(source):
    rows, files = table(source), recorded(source)
    named = {row['name'] for row in rows}
    present = {p.name for p in (source / 'skills').iterdir() if p.is_dir()}
    if present - named:
        sys.exit('skills with no row in debian/skills.tsv (a licence row comes first): ' + ', '.join(sorted(present - named)))
    shipped = [row['name'] for row in rows if row['decision'] == 'ship']
    if set(shipped) - present:
        sys.exit('skills.tsv ships skills the source lacks: ' + ', '.join(sorted(set(shipped) - present)))
    # a skill left out for its licence is not redistributed in the source either (the +dfsg repack)
    kept = {row['name'] for row in rows if row['decision'] == 'leave'} & present
    if kept:
        sys.exit('skills left out for their licence are in the source: ' + ', '.join(sorted(kept)))
    found = {}
    for name in shipped:
        for path in sorted((source / 'skills' / name).rglob('*')):
            rel = path.relative_to(source).as_posix()
            if path.is_symlink() or not (path.is_file() or path.is_dir()):
                sys.exit(f'{rel}: not a plain file or folder')
            if path.is_file():
                data = path.read_bytes()
                mode = '100755' if path.stat().st_mode & stat.S_IXUSR else '100644'
                found[rel] = (mode, hashlib.sha256(data).hexdigest())
    expected = {path: value for path, value in files.items() if path.split('/')[1] in shipped}
    if set(expected) != set(found):
        sys.exit('files differ from the pinned commit: extra ' + ', '.join(sorted(set(found) - set(expected))[:10])
                 + '; missing ' + ', '.join(sorted(set(expected) - set(found))[:10]))
    changed = sorted(path for path in found if found[path] != expected[path])
    if changed:
        sys.exit('bytes or mode differ from the pinned commit: ' + ', '.join(changed[:10]))
    print(f'skills-check: {len(shipped)} of {len(rows)} skills shipped, {len(found)} files equal to the pinned commit; '
          f'left out: {", ".join(row["name"] for row in rows if row["decision"] == "leave")}')
    return rows, shipped


def install(source, dest):
    rows, shipped = check(source)
    values = pin(source)
    root = dest / TREE.lstrip('/')
    for name in shipped:
        for path in sorted((source / 'skills' / name).rglob('*')):
            target = root / 'skills' / path.relative_to(source / 'skills')
            if path.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                os.chmod(target, 0o755)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(path, target)
                os.chmod(target, 0o755 if path.stat().st_mode & stat.S_IXUSR else 0o644)
    lines = [f'source {values["URL"]}', f'commit {values["COMMIT"]}', f'tree {values["TREE"]}', f'date {values["DATE"]}']
    lines += [f'shipped {row["name"]} {row["tree"]} {row["licence"]}' for row in rows if row['decision'] == 'ship']
    lines += [f'left-out {row["name"]} {row["tree"]} {row["reason"]}' for row in rows if row['decision'] == 'leave']
    (root / 'SOURCE').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    os.chmod(root / 'SOURCE', 0o644)
    conf = dest / 'usr/share/agent-skills/paths.d/anthropic-agent-skills.conf'
    conf.parent.mkdir(parents=True, exist_ok=True)
    conf.write_text(f'user {TREE}/skills\n')
    os.chmod(conf, 0o644)
    print(f'skills-check: installed into {root}')


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == 'check':
        check(Path(sys.argv[2]).resolve())
    elif len(sys.argv) == 4 and sys.argv[1] == 'install':
        install(Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve())
    else:
        sys.exit(__doc__)
