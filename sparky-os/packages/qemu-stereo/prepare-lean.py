#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright 2026 Daniel Campos Ramos
"""Integrate QEMU's explicit Debian make graph without replacing its builders."""
import argparse
import os
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
# the sparky-os folder: SPARKY_TOOLKIT where the recipe is mounted apart from it (packages/debian-successor), else this file's
TOOLKIT = Path(os.environ['SPARKY_TOOLKIT']) if 'SPARKY_TOOLKIT' in os.environ else HERE.parents[1]
sys.path.insert(0, str(TOOLKIT))
sys.path.insert(0, str(TOOLKIT / 'repo'))
from lean.debian_prepare import add_build_dependencies, prepare
import reproducible


def main(root, version):
    root = root.resolve()
    path = root / 'debian/rules'
    original = path.read_text()
    if '\n.NOTPARALLEL:\n' not in original or '\tbash debian/lean' in original:
        raise ValueError('Review the changed QEMU build graph')
    updated = original
    for target in ('configure-arch', 'build-arch', 'install-arch', 'build-indep', 'install-indep'):
        pattern = r'^' + target + r': (.+)$'
        if len(re.findall(pattern, updated, re.M)) != 1:
            raise ValueError(f'Review QEMU target {target}')
        updated = re.sub(pattern, target + r': lean-source \1', updated, flags=re.M)
    old = '\tdh_builddeb $a\n'
    if updated.count(old) != 1 or updated.count('clean:\tdebian/control\n') != 1:
        raise ValueError('Review QEMU assembly and cleanup hooks')
    updated = updated.replace(old,
        '\tPYTHONPATH=$(CURDIR)/debian/sparky-lean-toolkit python3 -m lean.debhelper --provenance $(CURDIR)/debian/sparky-lean-toolkit/provenance.sh\n')
    updated = updated.replace('clean:\tdebian/control\n',
        'clean:\tdebian/control\n'
        '\tPYTHONPATH=$(CURDIR)/debian/sparky-lean-toolkit python3 -m lean.source_tree restore $(CURDIR)\n'
        '\trm -rf .sparky-lc\n')
    updated += ('\n.PHONY: lean-source\nlean-source:\n'
                '\tPYTHONPATH=$(CURDIR)/debian/sparky-lean-toolkit python3 -m lean.source_tree project $(CURDIR)\n')
    saved = root / 'debian/rules.before-lean'
    if saved.exists():
        raise ValueError('Source is already integrated')
    saved.write_text(original)
    path.write_text('#!/usr/bin/make -f\n%:\n\tdh $@\n')
    # the lean entry is dated by the recipe's commit, never by the clock; a caller that has read it already gives it
    if 'SOURCE_DATE_EPOCH' not in os.environ:
        os.environ['SOURCE_DATE_EPOCH'] = str(reproducible.recipe_epoch([HERE]))
    try:
        prepare(root, version, TOOLKIT, preserve_sources=[
            ('roms/*', 'Cross-built firmware and its header generators need target-specific qualification'),
            ('tests/tcg/*', 'Target-specific compiler and assembly fixtures must remain exact test inputs'),
        ])
    except Exception:
        path.write_text(original)
        raise
    path.write_text(updated)
    edition_dependencies = (
        'libstereo-declare-dev (>= 1.3.0) [amd64]',
        'libstereo-dibr-dev (>= 1.17.1) [amd64]',
        'libspice-server-dev (>= 0.16.0+git20261010.acb8500-1+stereo3d2~) [amd64]',
    )
    control = root / 'debian/control'
    text = control.read_text()
    missing = tuple(item for item in edition_dependencies if item not in text)
    if missing:
        control.write_text(add_build_dependencies(text, missing))
    # control.mk regenerates debian/control during clean. Retain the checker
    # dependencies in its actual input too, so later source rebuilds keep them.
    template = root / 'debian/control-in'
    text = template.read_text()
    if not re.search(r'^Build-Depends:', text, re.M):
        raise ValueError('Review QEMU control template')
    dependencies = ('gcc', 'node-acorn', 'nodejs', 'perl', 'python3', 'python3-yaml')
    dependencies += tuple(item for item in edition_dependencies if item not in text)
    template.write_text(add_build_dependencies(text, dependencies))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('version')
    args = parser.parse_args()
    main(args.source, args.version)
