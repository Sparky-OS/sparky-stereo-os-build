#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare-test.py DEBIAN_TAR: prepare.py on Debian's packaging as it is, and on copies where Debian names the carried modules itself.
DEBIAN_TAR is the .debian.tar.xz of the source the recipe names. Run in a container with python3, tar, xz and patch."""
from pathlib import Path
import subprocess
import sys
import tempfile

RECIPE = Path(__file__).resolve().parent.parent
PLACE = '         fonts-dejavu,\n'
CASES = (("Debian's own text", (), 0, ''),
         ('Debian names both modules of the merge request', ('python3-cattr', 'python3-requests'), 1,
          'python3-cattr and python3-requests now: packaging/python3-cattr-requests.patch can go'),
         ('Debian names one of them', ('python3-cattr',), 1, 'python3-cattr but not on all of'),
         ('Debian names numpy', ('python3-numpy',), 1, 'python3-numpy now: packaging/python3-numpy.patch can go'),
         ('another package names both', None, 0, ''))
failed = 0
for title, planted, status, words in CASES:
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(['tar', '-C', folder, '-xf', sys.argv[1]], check=True)
        control = Path(folder) / 'debian/control'
        text = control.read_text()
        if planted is None:
            changed = text.replace('Depends: python3,\n', 'Depends: python3,\n         python3-cattr,\n         python3-requests,\n', 1)
        else:
            changed = text.replace(PLACE, PLACE + ''.join(f'         {n},\n' for n in planted), 1)
        if changed == text and planted != ():
            sys.exit(f'{title}: the text was not planted')
        control.write_text(changed)
        run = subprocess.run([sys.executable, str(RECIPE / 'prepare.py'), folder], capture_output=True, text=True)
        lines = [l for l in run.stderr.split('\n') if l]
        good = run.returncode == status and words in run.stderr and (status == 0 or len(lines) == 1 and control.read_text() == changed)
        if status == 0:
            blender = control.read_text().split('\nPackage: blender\n', 1)[1].split('\n\n', 1)[0]
            good = good and all(blender.count(f' {n},\n') == 1 for n in ('python3-numpy', 'python3-cattr', 'python3-requests'))
        failed += not good
        print('PASS' if good else 'FAIL', title, '| exit', run.returncode, '|', ' '.join(lines))
print('failed', failed)
sys.exit(1 if failed else 0)
