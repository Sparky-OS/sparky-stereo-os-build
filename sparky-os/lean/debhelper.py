# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: MIT
"""Replacement for dh_builddeb, after ordinary debhelper staging and gencontrol.

Run from an extracted Debian source tree. Supply the bundled provenance helper.
Runtime, automatic dbgsym and generated HR archives all enter debian/files before
dpkg-genbuildinfo and dpkg-genchanges calculate their final checksums.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess

from . import buildrecord, linkcheck, package, release, source_tree


def link_gate(built):
    """Link and start gate: the build fails, and its archives are removed, unless every
    rebuilt ELF resolves like its predecessor in SPARKY_LC_PREVIOUS_DIR (when set) and the programs
    of lean/smoke.tsv start. The runtime dependencies are installed in the build environment."""
    gated = [deb for deb in built if not deb.name.split('_')[0].endswith(('-dbgsym', '-lc-hr'))]
    table = Path(release.__file__).with_name('smoke.tsv')
    try:
        if not table.is_file():
            raise ValueError(f'{table}: the toolkit lacks the smoke table')
        siblings_file = os.environ.get('SPARKY_LC_SIBLINGS_FILE')
        previous_file = os.environ.get('SPARKY_LC_PREVIOUS_SIBLINGS_FILE')
        release.check_link(
            gated, os.environ.get('SPARKY_LC_PREVIOUS_DIR') or None, str(table),
            siblings=Path(siblings_file).read_text().splitlines() if siblings_file else (),
            previous_siblings=Path(previous_file).read_text().splitlines() if previous_file else (),
            min_free_gib=int(os.environ['SPARKY_LC_MIN_FREE_GIB']) if 'SPARKY_LC_MIN_FREE_GIB' in os.environ else None,
            root_min_free_gib=int(os.environ.get('SPARKY_LC_ROOT_MIN_FREE_GIB', '1')),
        )
    except (ValueError, OSError, subprocess.CalledProcessError):
        for deb in built:
            deb.unlink(missing_ok=True)
        raise


PAYLOAD_PLAN = 'debian/sparky-lean-payload-preserve.json'


def payload_plans(root, names):
    """The source's payload preservation plans: {binary package: {installed pattern: reason}} in PAYLOAD_PLAN.
    Each binary package named keeps those payload files exactly as built, with the reason in its lc1 manifest
    (package.prepare). A Multi-Arch: same package whose file every architecture ships keeps it as authored there, so
    dpkg compares the same bytes on every architecture. Every named package must be built here."""
    path = root / PAYLOAD_PLAN
    if not path.exists():
        return {}
    plans = json.loads(path.read_text())
    if not isinstance(plans, dict) or not plans or not all(
            isinstance(name, str) and isinstance(plan, dict) and plan for name, plan in plans.items()):
        raise ValueError(f'{PAYLOAD_PLAN}: maps binary package names to payload preservation plans '
                         '({installed pattern: reason})')
    for plan in plans.values():
        package.preservation(plan)
    unknown = sorted(set(plans) - set(names))
    if unknown:
        raise ValueError(f'{PAYLOAD_PLAN}: names packages this build does not make: ' + ', '.join(unknown))
    return plans


COMPANION_RELATIONS = 'debian/sparky-lean-companion-relations.json'


def companion_relations(root, names):
    """The relations the source gives its companions: {binary package: {Breaks or Replaces: line}} in COMPANION_RELATIONS.
    Every named package must be built here, and package.prepare refuses one that gets no companion."""
    path = root / COMPANION_RELATIONS
    if not path.exists():
        return {}
    relations = json.loads(path.read_text())
    if not isinstance(relations, dict) or not relations:
        raise ValueError(f'{COMPANION_RELATIONS}: maps binary package names to the relations of their companions')
    for value in relations.values():
        package.companion_relations(value)
    unknown = sorted(set(relations) - set(names))
    if unknown:
        raise ValueError(f'{COMPANION_RELATIONS}: names packages this build does not make: ' + ', '.join(unknown))
    return relations


def build(root, provenance):
    controls = sorted(list((root / 'debian').glob('*/DEBIAN/control')) +
                      list((root / 'debian/.debhelper').glob('*/dbgsym-root/DEBIAN/control')))
    if not controls:
        raise ValueError('No staged binary controls; run after dh_gencontrol')
    buildrecord.note_start(root.parent)
    # every declared generated output matches an installed file of some package, before anything is built
    source_tree.require_generated(root, [control.parent.parent for control in controls])
    # the stereo imports this source stopped calling on purpose go into every archive's lc1 record, where the gates read them
    retired = linkcheck.declared_retirements(root)
    names = [package.identity(package.control(control.parent.parent))[0] for control in controls]
    plans, relations = payload_plans(root, names), companion_relations(root, names)
    built = []
    for control in controls:
        staging = control.parent.parent
        fields = package.control(staging)
        name, version, arch = package.identity(fields)
        source_tree.restore_payload(root, staging, check_coverage=False)
        subprocess.run(['bash', str(provenance), '--tree', str(staging), '--source', str(root)], check=True)
        before = set(root.parent.glob('*.deb'))
        release.build_tree(staging, root.parent, preserve=plans.get(name),
                           retired=None if name.endswith('-dbgsym') else retired, companion=relations.get(name))
        outputs = sorted(set(root.parent.glob('*.deb')) - before)
        built += outputs
        files = root / 'debian/files'
        entries = files.read_text().splitlines() if files.exists() else []
        prefix = f'{name}_{version.split(":", 1)[-1]}_{arch}.'
        old_auto = any(line.split()[0].startswith(prefix) and 'automatic=yes' in line for line in entries)
        entries = [line for line in entries if not line.split()[0].startswith(prefix)]
        files.write_text(''.join(line + '\n' for line in entries))
        for deb in outputs:
            is_hr = deb.name.startswith(name + '-lc-hr_')
            section = 'doc' if is_hr else fields.get('section', 'libs')
            subprocess.run(['dpkg-distaddfile', deb.name, section, fields.get('priority', 'optional')], cwd=root, check=True)
            if is_hr or old_auto or name.endswith('-dbgsym'):
                entries = files.read_text().splitlines()
                files.write_text(''.join(line + (' automatic=yes' if line.split()[0] == deb.name and 'automatic=yes' not in line else '') + '\n' for line in entries))
    link_gate(built)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--provenance', type=Path, required=True)
    args = parser.parse_args()
    try:
        build(Path.cwd(), args.provenance.resolve())
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, str(error) + '\n')
