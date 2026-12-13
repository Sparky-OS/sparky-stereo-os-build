#!/usr/bin/env python3
"""Retain signed APT indexes and only the downloads used by the link gate, for a build that runs with no network.

link-gate-offline-archive.py DEB...: run in a networked builder container after apt-get update, with the published tree
at /round and the output folder at /archive-out. Keeps the signed InRelease and amd64 Packages of Debian testing
(deb.debian.org) and deb-multimedia from apt's lists, downloads what the given packages need with an empty status
(apt-get --download-only), lays each download whose SHA-256 a signed index names into that archive's pool, and writes
/archive-out/sources.json with file: sources (the published tree as file:/round) and the keyrings beside it.
From row 78's m3b-offline-archive.py (a dated snapshot there); queue row 769.
"""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import subprocess
import sys

out = Path('/archive-out')
lists = Path('/var/lib/apt/lists')


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def signed_index(mirror_name, filename_pattern):
    mirror = out / mirror_name
    indices = []
    suites = {}
    for release in sorted(lists.glob(filename_pattern)):
        prefix, suite = release.name.removesuffix('_InRelease').rsplit('_dists_', 1)
        if suite in suites:
            raise ValueError('more than one dated release for ' + suite)
        suite_dir = mirror / 'dists' / suite
        suite_dir.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(release, suite_dir / 'InRelease')
        comps = []
        for index in sorted(lists.glob(f'{prefix}_dists_{suite}_*_binary-amd64_Packages*')):
            component = index.name.removeprefix(f'{prefix}_dists_{suite}_').split('_binary-amd64_')[0]
            target = suite_dir / component / 'binary-amd64/Packages'
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open('wb') as stream:
                run('/usr/lib/apt/apt-helper', 'cat-file', str(index), stdout=stream)
            comps.append(component)
            indices.append((mirror, target))
        if comps:
            suites[suite] = sorted(set(comps))
    if not indices:
        raise ValueError(f'no authenticated amd64 {mirror_name} indexes')
    return indices, suites


def retain(supplied, indexes):
    debs = out / 'downloads'
    (debs / 'partial').mkdir(parents=True, exist_ok=True)
    status = out / 'empty-status'
    status.touch()
    if supplied:
        run('apt-get', '-y', '--download-only', '--no-install-recommends',
            '-o', f'Dir::State::status={status}', '-o', f'Dir::Cache::archives={debs}',
            'install', *supplied)
    saved = {}
    for blob in debs.glob('*.deb'):
        with blob.open('rb') as stream:
            saved[sha256(stream.read()).hexdigest()] = blob
    known = set()
    for mirror, index in indexes:
        record = {}
        with index.open('rt', encoding='utf-8') as stream:
            for line in stream:
                if line == '\n':
                    digest, name = record.get('SHA256'), record.get('Filename')
                    if digest in saved:
                        if not name or not name.startswith('pool/') or '..' in Path(name).parts:
                            raise ValueError(f'{index}: unsafe package path {name!r}')
                        path = mirror / name
                        path.parent.mkdir(parents=True, exist_ok=True)
                        if not path.exists():
                            path.hardlink_to(saved[digest])
                        known.add(digest)
                    record.clear()
                elif line.startswith(('Filename: ', 'SHA256: ')):
                    key, value = line.rstrip('\n').split(': ', 1)
                    record[key] = value
    print(f'{len(known)} archives matched the signed index; {len(saved)-len(known)} others retained in downloads')


def main():
    indexes, suites = signed_index('debian', 'deb.debian.org_debian_dists_*_InRelease')
    dmo_indexes, dmo_suites = signed_index('dmo', '*deb-multimedia.org*_dists_*_InRelease')
    retain(sys.argv[1:], indexes + dmo_indexes)
    run('gpg', '--batch', '--yes', '--dearmor', '--output', str(out / 'edition.gpg'), '/round/sparky-stereo-repo.asc')
    source = [{'uri': 'file:/round', 'suite': 'mashtabba', 'components': ['main'], 'keyring': '/archive/edition.gpg'}]
    source += [{'uri': 'file:/archive/debian', 'suite': suite, 'components': components,
                'keyring': '/archive/debian-archive-keyring.pgp', 'check_valid_until': False}
               for suite, components in sorted(suites.items())]
    source += [{'uri': 'file:/archive/dmo', 'suite': suite, 'components': components,
                'keyring': '/archive/deb-multimedia-keyring.pgp', 'check_valid_until': False}
               for suite, components in sorted(dmo_suites.items())]
    for keyring in ('debian-archive-keyring.pgp', 'deb-multimedia-keyring.pgp'):
        shutil.copyfile('/usr/share/keyrings/' + keyring, out / keyring)
    (out / 'sources.json').write_text(json.dumps(source, indent=2) + '\n')


if __name__ == '__main__':
    main()
