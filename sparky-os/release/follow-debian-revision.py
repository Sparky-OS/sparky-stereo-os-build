#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/24
# Copyright 2026 under the GNU GPL3 License
"""follow-debian-revision.py: a published edition source carried onto the next Debian revision of the same package.

Three source packages meet: the Debian revision the edition's source was made from (old), Debian's next one (new) and the
edition's own +lc1 source (edition). The result is Debian's new source with the edition's packaging changes and patches.
  - debian/ is merged file by file (git merge-file: base old, ours edition, theirs new). A file only one side changed is
    that side's; a conflict stops, unless the manifest names the resolved file under "resolved".
  - debian/patches: Debian's new series as it is, then the edition's own entries in their order. Every entry of the edition
    has one fate: unchanged; "replace" (a rebased file beside the manifest, with what changed); "without" (the patch less its
    section for a file whose change Debian now carries); "drop" (with the commit that makes it redundant). "add_patches"
    brings a patch of this step, before ("first") or after the edition's. A patch of Debian's that the edition's source had
    changed or left out stops, unless "debian_patches" says what becomes of it.
  - every patch is applied with patch -p1 -F0, one by one, before the source is packed; fates.tsv keeps one row for each,
    with the lines patch moved it by and the files Debian's newly added patches also touch (those hunks are read by a person).
  - the changelog is the new entry, Debian's entries above the old revision, then the edition's own changelog.
  - this tree's Lean Code toolkit takes the place of the one the published source carries, as lc-successor.py --in-place.
Usage: follow-debian-revision.py MANIFEST OLD_DIR NEW_DIR EDITION_DIR OUT   (each DIR holds the .dsc the manifest names)
SOURCE_DATE_EPOCH: the recipe's date (repo/reproducible.py epoch). Runs in a container with dpkg-dev and git; no network.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SPARKY_OS = HERE.parent
sys.path[:0] = [str(SPARKY_OS), str(SPARKY_OS / 'repo')]
import importlib.util  # noqa: E402
import reproducible  # noqa: E402

spec = importlib.util.spec_from_file_location('lc_successor', SPARKY_OS / 'repo/lc-successor.py')
lcs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lcs)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def stop(why):
    sys.exit(f'follow-debian-revision: {why}')


def descriptor(folder, name, wanted):
    dsc = folder / name
    if sha(dsc) != wanted:
        stop(f'{dsc}: not the descriptor the manifest names')
    block = re.search(r'^Checksums-Sha256:\n((?:[ \t].*\n)+)', dsc.read_text(), re.M)
    for line in block[1].splitlines():
        digest, _, part = line.split()
        if Path(part).name != part or sha(folder / part) != digest:
            stop(f'{folder / part}: differs from {name}')
    return dsc


def entries(patches):
    series = patches / 'series'
    if not series.is_file():
        return []
    return [s.split('#')[0].split()[0] for s in series.read_text().splitlines() if s.split('#')[0].strip()]


def touched(text):
    return set(re.findall(rb'^\+\+\+ (?:b/|[^/\s]+/)(\S+)', text, re.M))


def without(patch, path):
    """The patch without its section for one file (plain diff -u sections: a --- line, a +++ line, hunks)."""
    parts = re.split(rb'^(?=--- .*\n\+\+\+ .*\n@@ )', patch, flags=re.M)
    kept = [p for p in parts if path not in touched(p)]
    if len(kept) != len(parts) - 1:
        stop(f'{path.decode()}: not in exactly one section of the patch')
    return b''.join(kept)


def files(root):
    return {str(p.relative_to(root)) for p in root.rglob('*') if p.is_file() or p.is_symlink()}


def main():
    if len(sys.argv) != 6:
        sys.exit(__doc__)
    manifest_path = Path(sys.argv[1]).resolve()
    here = manifest_path.parent
    m = json.loads(manifest_path.read_text())
    old_dir, new_dir, ed_dir, out = (Path(a).resolve() for a in sys.argv[2:])
    stamp = int(os.environ['SOURCE_DATE_EPOCH'])
    lcs.STAMP = stamp
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        stop(f'{out} is not empty')
    with tempfile.TemporaryDirectory(prefix='follow-', dir=os.environ.get('SPARKY_SCRATCH')) as tmp:
        tmp = Path(tmp)
        tree = {}
        for key, folder in (('old', old_dir), ('new', new_dir), ('edition', ed_dir)):
            dsc = descriptor(folder, m[key], m[key + '_sha256'])
            tree[key] = tmp / key
            subprocess.run(['dpkg-source', '--no-copy', '--skip-patches', '-x', str(dsc), str(tree[key])], check=True, stdout=subprocess.DEVNULL)
        old, new, ed = (tree[k] / 'debian' for k in ('old', 'new', 'edition'))
        kits = {p.parent.parent.name for p in ed.glob('sparky-lean*/lean/__init__.py')}
        if len(kits) != 1:
            stop(f'no single bundled toolkit in the edition source: {sorted(kits)}')
        kit = kits.pop()
        skip = lambda rel: rel == 'changelog' or rel.startswith(('patches/', kit + '/'))
        merged, notes = tmp / 'merged', []
        merged.mkdir()
        for rel in sorted(files(old) | files(new) | files(ed)):
            if skip(rel):
                continue
            a, b, c = (p / rel if (p / rel).is_file() else None for p in (ed, old, new))
            data = lambda p: p.read_bytes() if p else None
            mode = c or a
            if rel in m.get('resolved', {}):
                take = here / m['resolved'][rel]['file']
                text, how = take.read_bytes(), 'resolved: ' + m['resolved'][rel]['why']
            elif data(a) == data(c):
                text, how = data(a), 'same'
            elif data(a) == data(b):
                text, how = data(c), 'Debian changed it' if c else 'Debian removed it'
            elif data(c) == data(b):
                text, how = data(a), 'the edition\'s'
                mode = a or c
            elif a and b and c:
                r = subprocess.run(['git', 'merge-file', '-p', str(a), str(b), str(c)], capture_output=True)
                if r.returncode:
                    (out / 'conflict').mkdir(exist_ok=True)
                    (out / 'conflict' / rel.replace('/', '%')).write_bytes(r.stdout)
                    notes.append((rel, 'CONFLICT'))
                    continue
                text, how = r.stdout, 'merged'
                mode = a
            else:
                notes.append((rel, 'CONFLICT (one side removed it, the other changed it)'))
                continue
            if how not in ('same', "the edition's"):
                notes.append((rel, how))
            if text is None:
                continue
            (merged / rel).parent.mkdir(parents=True, exist_ok=True)
            (merged / rel).write_bytes(text)
            shutil.copymode(mode, merged / rel)
        (out / 'packaging.tsv').write_text(''.join(f'{a}\t{b}\n' for a, b in notes))
        if any('CONFLICT' in how for _, how in notes):
            stop('debian/ does not merge: ' + ', '.join(r for r, h in notes if 'CONFLICT' in h) + f' (see {out})')

        # the series
        debian_old, debian_new, edition = (entries(p / 'patches') for p in (old, new, ed))
        pd = merged / 'patches'
        pd.mkdir(exist_ok=True)
        said = m.get('debian_patches', {})
        for name in debian_old:
            changed = name not in edition or (ed / 'patches' / name).read_bytes() != (old / 'patches' / name).read_bytes()
            if changed and name not in said:
                stop(f"Debian's patch {name} is not in the edition's series as Debian had it; say what becomes of it")
        for rel in files(new / 'patches'):
            (pd / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(new / 'patches' / rel, pd / rel)
        ours = [n for n in edition if n not in debian_old]
        fate = m.get('patches', {})
        if set(fate) - set(ours):
            stop(f'the manifest names patches the edition does not have: {sorted(set(fate) - set(ours))}')
        rows, carried = [], []
        for name in ours:
            f = fate.get(name, {})
            if 'drop' in f:
                rows.append([name, 'dropped', f['drop']])
                continue
            if name in debian_new:
                stop(f'{name} is in both series')
            src = here / f['replace'] if 'replace' in f else ed / 'patches' / name
            (pd / name).parent.mkdir(parents=True, exist_ok=True)
            data = src.read_bytes()
            for path in f.get('without', []):
                data = without(data, path.encode())
            (pd / name).write_bytes(data)
            carried.append(name)
            rows.append([name, 'rebased' if f.keys() & {'replace', 'without'} else 'unchanged', f.get('why', '')])
        for extra in m.get('add_patches', []):
            src = here / extra['file'] if (here / extra['file']).is_file() else SPARKY_OS / extra['file']
            shutil.copyfile(src, pd / src.name)
            carried.insert(0 if extra.get('first') else len(carried), src.name)
            rows.append([src.name, 'added' + (', first of the edition' if extra.get('first') else ''), extra['why']])
        series_text = (new / 'patches/series').read_text() if (new / 'patches/series').is_file() else ''
        if series_text and not series_text.endswith('\n'):
            series_text += '\n'
        (pd / 'series').write_text(series_text + '# Sparky Stereo OS\n' + ''.join(n + '\n' for n in carried))
        dropped = {n for n, f in fate.items() if 'drop' in f}
        listing = merged / 'sparky-provenance-files'
        if listing.is_file() and dropped:
            listing.write_text(''.join(line for line in listing.read_text().splitlines(True)
                                       if line.strip().removeprefix('debian/patches/') not in dropped))

        # every patch, one at a time, no fuzz; -N as dpkg-source has it: without it patch --batch takes a change Debian already
        # made for a reversed one, removes Debian's and reports success
        work = tmp / 'apply'
        shutil.copytree(tree['new'], work, symlinks=True, ignore=lambda d, n: ['debian'] if Path(d) == tree['new'] else [])
        fresh = [n for n in debian_new if n not in debian_old]
        fresh_files = {}
        for name in fresh:
            for f in touched((pd / name).read_bytes()):
                fresh_files.setdefault(f, []).append(name)
        for name in debian_old:
            if name not in debian_new and (old / 'patches' / name).is_file():
                for f in touched((old / 'patches' / name).read_bytes()):
                    fresh_files.setdefault(f, []).append('gone:' + name)
        bad, result = [], {}
        for name in debian_new + carried:
            r = subprocess.run(['patch', '-p1', '-F0', '-t', '-N', '--no-backup-if-mismatch', '-i', str(pd / name)], cwd=work, capture_output=True, text=True,
                               env={**os.environ, 'LC_ALL': 'C'})
            moved = len(re.findall(r'^Hunk #\d+ succeeded', r.stdout, re.M))
            result[name] = f'applies, {moved} hunk(s) moved' if moved else 'applies'
            if r.returncode:
                result[name] = 'DOES NOT APPLY'
                bad.append(name)
                (out / 'rejects').mkdir(exist_ok=True)
                (out / 'rejects' / (name.replace('/', '%') + '.log')).write_text(r.stdout + r.stderr)
        with open(out / 'fates.tsv', 'w') as w:
            w.write('patch\tfate\treason\tpatch -p1 -F0\tfiles Debian\'s change also touches\n')
            for name, f, why in rows:
                both = sorted(touched((pd / name).read_bytes()) & set(fresh_files)) if f != 'dropped' else []
                w.write('\t'.join([name, f, why, result.get(name, '-'),
                                   '; '.join(f'{b.decode()} ({", ".join(fresh_files[b])})' for b in both)]) + '\n')
        if bad:
            stop(f'{len(bad)} patch(es) do not apply with no fuzz: {bad}')

        # the source
        source = tmp / 'source'
        shutil.copytree(tree['new'], source, symlinks=True, ignore=lambda d, n: ['debian'] if Path(d) == tree['new'] else [])
        shutil.copytree(merged, source / 'debian', symlinks=True)
        for rel, src in lcs.toolkit_files(SPARKY_OS).items():
            (source / 'debian' / kit / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, source / 'debian' / kit / rel)
        # files outside debian/ that the edition's Debian tarball carries (binary fixtures)
        parts = [p for p in ed_dir.glob(m['edition'].removesuffix('.dsc') + '.debian.tar.*')]
        if parts:
            names = [n for n in subprocess.check_output(['tar', '-tf', str(parts[0])], text=True).splitlines()
                     if not n.endswith('/') and n.removeprefix('./').split('/')[0] != 'debian']
            for n in names:
                n = n.removeprefix('./')
                if (source / n).exists() and (source / n).read_bytes() != (tree['edition'] / n).read_bytes():
                    stop(f'{n}: the edition carries another content than the new source')
                (source / n).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(tree['edition'] / n, source / n)
        old_log, new_log, ed_log = ((p / 'changelog').read_text() for p in (old, new, ed))
        if not new_log.endswith(old_log):
            stop("Debian's new changelog does not end with the old one")
        name = new_log.split(' ', 1)[0]
        version = m['version']
        ed_version = ed_log.split('(', 1)[1].split(')', 1)[0]
        for lower in (ed_version, new_log.split('(', 1)[1].split(')', 1)[0]):
            subprocess.run(['dpkg', '--compare-versions', version, 'gt', lower], check=True)
        head = lcs.entry(name, version, m['items'])
        lean = (f'{name} ({version}+lc1) UNRELEASED; urgency=medium\n\n{lcs.LEAN_ITEM}\n\n'
                f' -- {lcs.NAME} <{lcs.MAIL}>  {reproducible.rfc2822(stamp)}\n\n')
        (source / 'debian/changelog').write_text(lean + head + new_log[:-len(old_log)] + ed_log)
        for f in new_dir.glob(f'{name}_*.orig*'):
            os.symlink(f, tmp / f.name)
        reproducible.pack(tmp, 'source', stamp, stdout=subprocess.DEVNULL)
        stem = f'{name}_{version.split(":", 1)[-1]}+lc1'
        for p in sorted(tmp.glob(stem + '.*')) + sorted(tmp.glob(f'{name}_*.orig*')):
            shutil.copyfile(p, out / p.name)
        print(f'{stem}: {len(carried)} patches of the edition on {m["new"]}, {len(dropped)} dropped')


if __name__ == '__main__':
    main()
