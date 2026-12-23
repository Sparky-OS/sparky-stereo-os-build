#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/18
# Copyright 2026 under the GNU GPL3 License
"""Build sparky-chrooter 0.1.20+stereo3d2+lc1: SparkyLinux's published 0.1.20 with two patches to its scripts (queue rows 890 and 1287)
and its language files completed.

SparkyLinux's source package for sparky-chrooter (0.1.20-1) is a dh_make stub that installs nothing; the published .deb is
made from the repository's own files. So, as for sparky-about (packages/carried-sparkylinux-tool), the published .deb and the
repository's commit are pinned in upstream.json, every payload file is compared with the commit's file, the patch is applied to
the commit's scripts, and the results replace usr/bin/sparky-chrooter and opt/sparky/sparky-chrooter-help. lang/ of this recipe holds
the reviewed texts of row 1286: LOCAL30.tsv, the one sentence of ours, put into the language files of the ten languages Chrooter has
(es_ES and es_AR take the Spanish one), and the whole files ko, zh_CN and zh_TW, which Chrooter does not have. A language file keeps
every published byte, line ends and encoding included; the sentence is a UTF-8 line before the file's closing notes. Any other payload
byte stays as published.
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

PATCHES = ('efi-system-partition-and-variables.patch', 'mount-reason-and-language-files.patch')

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
    # the patches are written against the commit's own tree (a/bin/sparky-chrooter)
    for patch in PATCHES:
        subprocess.run(['patch', '-p1', '--no-backup-if-mismatch', '-d', str(source), '-i', str(recipe / 'patches' / patch)], check=True)
    shutil.copy2(source / 'bin' / name, tree / 'usr/bin' / name)
    shutil.copy2(source / 'opt' / f'{name}-help', tree / 'opt/sparky' / f'{name}-help')
    languages = tree / 'usr/share/sparky' / name
    for new in ('ko', 'zh_CN', 'zh_TW'):
        if (languages / new).exists():
            raise SystemExit(f'{new}: the published package has this language file now: read it before adding ours')
        shutil.copyfile(recipe / 'lang' / new, languages / new)
        (languages / new).chmod(0o644)
    sentences = dict(line.split('\t') for line in (recipe / 'lang/LOCAL30.tsv').read_text(encoding='utf-8').splitlines())
    sentences['es_ES'] = sentences['es_AR'] = sentences.pop('es')
    marks = (b'### sparky-chrooter.desktop', b'# Name[')
    for language, sentence in sorted(sentences.items()):
        file = languages / language
        data = file.read_bytes()
        if b'LOCAL30=' in data:
            raise SystemExit(f'{language}: LOCAL30 is already there')
        lines = data.splitlines(keepends=True)
        at = next((i for i, line in enumerate(lines) if line.startswith(marks)), None)
        if at is None:
            raise SystemExit(f'{language}: no closing notes to put the sentence before')
        lines.insert(at, f'LOCAL30="{sentence}"\n'.encode())
        file.write_bytes(b''.join(lines))
    print(f'{len(sentences)} language files carry LOCAL30')
    control = tree / 'DEBIAN/control'
    text = control.read_text()
    text = '\n'.join('Version: ' + spec['version'] if line.startswith('Version: ') else line
                     for line in text.splitlines()) + '\n'
    control.write_text(text)
    shutil.copy2(recipe / 'ATTRIBUTIONS.md', tree / 'usr/share/doc' / name / 'ATTRIBUTIONS.md')
    for number, patch in enumerate(PATCHES, 1):
        shutil.copy2(recipe / 'patches' / patch, tree / 'usr/share/doc' / name / f'stereo3d{number}-{patch}')
    # Lean Code and provenance run in the normal pipeline, as for the other carried SparkyLinux tools
    subprocess.run(['python3', '-m', 'lean.standalone', str(tree), str(output), '--authoring', str(recipe)], check=True)
