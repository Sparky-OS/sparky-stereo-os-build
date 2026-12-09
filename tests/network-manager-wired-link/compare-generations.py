#!/usr/bin/python3 -I
"""Compare every binary package of a successor build with the generation it replaces (row 671).

usage: compare-generations.py OLD_DIR NEW_DIR ARCH [ARCH ...]

For each package name found in both folders for an architecture (and for "all"): the control fields that carry
relations or identity (Depends, Pre-Depends, Recommends, Suggests, Enhances, Breaks, Conflicts, Replaces, Provides,
Multi-Arch, Section, Priority, Built-Using, Static-Built-Using), with the two versions written as VERSION; then the
file list of `dpkg-deb -c` (paths, kinds, modes, owners, link targets) and, for regular files, the contents (SHA-256
of each member). A package present in one folder only is listed. Exit 0 always; the report is the result.
"""
import hashlib
import re
import subprocess
import sys
import tarfile
import io
from pathlib import Path

FIELDS = ('Depends', 'Pre-Depends', 'Recommends', 'Suggests', 'Enhances', 'Breaks', 'Conflicts', 'Replaces',
          'Provides', 'Multi-Arch', 'Section', 'Priority', 'Built-Using', 'Static-Built-Using', 'Architecture')


def debs(folder, arch):
    out = {}
    for deb in sorted(Path(folder).glob(f'*_{arch}.deb')):
        name, version, _ = deb.name[:-4].split('_')
        out[name] = (version, deb)
    return out


def control(deb):
    text = subprocess.run(['dpkg-deb', '-f', str(deb)], check=True, capture_output=True, text=True).stdout
    fields, key = {}, None
    for line in text.splitlines():
        if line[:1] in (' ', '\t') and key:
            fields[key] += '\n' + line
        elif ':' in line:
            key, value = line.split(':', 1)
            fields[key] = value.strip()
    return fields


def members(deb):
    """path -> (kind, mode, owner, link target, sha256 or '')"""
    data = subprocess.run(['dpkg-deb', '--fsys-tarfile', str(deb)], check=True, capture_output=True).stdout
    out = {}
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        for m in tar.getmembers():
            digest = ''
            if m.isfile():
                digest = hashlib.sha256(tar.extractfile(m).read()).hexdigest()
            kind = 'f' if m.isfile() else 'd' if m.isdir() else 'l' if m.issym() else 'h' if m.islnk() else '?'
            out[m.name] = (kind, oct(m.mode), f'{m.uname or m.uid}/{m.gname or m.gid}', m.linkname or '', digest)
    return out


def norm(value, old_v, new_v):
    value = value.replace(new_v, 'VERSION').replace(old_v, 'VERSION')
    upstream = lambda v: re.sub(r'\+lc1$', '', v)
    return value.replace(upstream(new_v), 'VERSION').replace(upstream(old_v), 'VERSION')


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    old_dir, new_dir, arches = sys.argv[1], sys.argv[2], sys.argv[3:]
    for arch in arches:
        old, new = debs(old_dir, arch), debs(new_dir, arch)
        for name in sorted(set(old) - set(new)):
            print(f'{arch} {name}: ONLY IN OLD ({old[name][0]})')
        for name in sorted(set(new) - set(old)):
            print(f'{arch} {name}: ONLY IN NEW ({new[name][0]})')
        for name in sorted(set(old) & set(new)):
            (ov, odeb), (nv, ndeb) = old[name], new[name]
            oc, nc = control(odeb), control(ndeb)
            lines = []
            for field in FIELDS:
                a, b = norm(oc.get(field, ''), ov, nv), norm(nc.get(field, ''), ov, nv)
                if a != b:
                    lines.append(f'  field {field}: {a!r} -> {b!r}')
            om, nm = members(odeb), members(ndeb)
            for path in sorted(set(om) - set(nm)):
                lines.append(f'  file only in old: {path}')
            for path in sorted(set(nm) - set(om)):
                lines.append(f'  file only in new: {path}')
            same = changed = 0
            for path in sorted(set(om) & set(nm)):
                a, b = om[path], nm[path]
                if a[:4] != b[:4]:
                    lines.append(f'  entry changed: {path}: {a[:4]} -> {b[:4]}')
                elif a[4] != b[4]:
                    changed += 1
                    lines.append(f'  content changed: {path}')
                else:
                    same += 1
            print(f'{arch} {name} {ov} -> {nv}: {len(nm)} entries, {same} same, {changed} contents changed, '
                  f'{len(set(om) ^ set(nm))} paths added or gone')
            for line in lines:
                print(line)
    return 0


if __name__ == '__main__':
    sys.exit(main())
