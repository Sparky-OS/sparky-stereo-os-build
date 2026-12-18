#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
"""Build sparky-chrooter 0.1.20+stereo3d1+lc1: SparkyLinux's published 0.1.20 with one patch to its script (queue row 890).

SparkyLinux's source package for sparky-chrooter (0.1.20-1) is a dh_make stub that installs nothing; the published .deb is
made from the repository's own files. So, as for sparky-about (packages/carried-sparkylinux-tool), the published .deb and the
repository's commit are pinned in upstream.json, every payload file is compared with the commit's file, the patch is applied to
the commit's script, and the result replaces usr/bin/sparky-chrooter. Any other payload byte stays as published.
Usage: build-tool.py RECIPE OUTPUT INPUTS   (INPUTS: the folder make-orig.sh filled; OUTPUT: an empty folder)
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('recipe', type=Path)
parser.add_argument('output', type=Path)
parser.add_argument('inputs', type=Path)
args = parser.parse_args()
recipe = args.recipe.resolve()
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
spec = json.loads((recipe / 'upstream.json').read_text())
name = spec['name']
for filename, digest in spec['files'].items():
    if hashlib.sha256((args.inputs / filename).read_bytes()).hexdigest() != digest:
        raise SystemExit(f'{filename}: upstream checksum mismatch')
with tempfile.TemporaryDirectory(prefix='sparky-chrooter-', dir=output) as temporary:
    work = Path(temporary)
    with tarfile.open(args.inputs / 'source.tar.gz') as archive:
        archive.extractall(work / 'upstream', filter='data')
    source = next((work / 'upstream').iterdir())
    tree = work / 'tree'
    subprocess.run(['dpkg-deb', '-R', str(args.inputs / spec['binary']), str(tree)], check=True)
    mapped = 0
    for path in sorted(tree.rglob('*')):
        if not path.is_file() or 'DEBIAN' in path.parts:
            continue
        relative = path.relative_to(tree).as_posix()
        if relative == f'usr/bin/{name}':
            original = source / 'bin' / name
        elif relative == f'opt/sparky/{name}-help':
            original = source / 'opt' / f'{name}-help'
        elif relative.startswith(f'usr/share/sparky/{name}/'):
            original = source / 'lang' / path.name
        elif relative.startswith('usr/share/applications/') or relative.startswith('usr/share/menu/'):
            original = source / 'share' / path.name
        elif relative == f'usr/share/doc/{name}/copyright':
            original = source / 'copyright'
        else:
            raise SystemExit(f'{relative}: no pinned source mapping')
        if original.read_bytes() != path.read_bytes():
            raise SystemExit(f'{relative}: published payload differs from pinned source')
        mapped += 1
    print(f'{mapped} payload files equal the pinned source commit {spec["sourceCommit"]}')
    # the patch is written against the commit's own tree (a/bin/sparky-chrooter)
    subprocess.run(['patch', '-p1', '--no-backup-if-mismatch', '-d', str(source), '-i', str(recipe / 'patches/efi-system-partition-and-variables.patch')], check=True)
    script = tree / 'usr/bin' / name
    shutil.copy2(source / 'bin' / name, script)
    control = tree / 'DEBIAN/control'
    text = control.read_text()
    text = '\n'.join('Version: ' + spec['version'] if line.startswith('Version: ') else line
                     for line in text.splitlines()) + '\n'
    control.write_text(text)
    shutil.copy2(recipe / 'ATTRIBUTIONS.md', tree / 'usr/share/doc' / name / 'ATTRIBUTIONS.md')
    shutil.copy2(recipe / 'patches/efi-system-partition-and-variables.patch', tree / 'usr/share/doc' / name / 'stereo3d1-efi-system-partition-and-variables.patch')
    # Lean Code and provenance run in the normal pipeline, as for the other carried SparkyLinux tools
    subprocess.run(['python3', '-m', 'lean.standalone', str(tree), str(output), '--authoring', str(recipe)], check=True)
