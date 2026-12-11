#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 Daniel Campos Ramos
"""Extend the published TORCS source (+stereo3d4): Enable 3D and 3D display settings in the Display options, the first
start at the screen's mode, the separation fitted to the person's depth limits, the 3D sentences in ten languages."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

recipe = Path(__file__).resolve().parent
os_tree = recipe.parents[1]
name = recipe.name
base = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
expected = {'plib': '170ecf3258135ac60aeb5b187ff49e9c9fa2841a709621d46a7a3d88e720abb8',
            'torcs': 'a41922c2157f4255a2b59b6a0796d1acbed51f8a58bc073b304ea6f410986c1b'}
assert hashlib.sha256(base.read_bytes()).hexdigest() == expected[name], 'unexpected published descriptor'
assert os.environ['SOURCE_DATE_EPOCH'].isdigit()
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix=name+'-source-', dir=out.parent) as temp:
    work = Path(temp)
    subprocess.run(['dpkg-source', '--skip-patches', '-x', str(base), str(work/'published')], check=True)
    overlay = work/'overlay'
    (overlay/'patches').mkdir(parents=True)
    series = (work/'published/debian/patches/series').read_text().rstrip()+'\n'
    for patch in (recipe/'series').read_text().splitlines():
        assert patch not in series.splitlines(), patch
        shutil.copy2(recipe/'patches'/patch, overlay/'patches'/patch)
        series += patch+'\n'
    (overlay/'patches/series').write_text(series)
    if name == 'torcs':
        # debian/control and debian/rules are the published ones with this generation's lines put in. The recipe
        # keeps no copy of either: a copy names Debian's maintainers in our tree and goes stale with the next
        # published generation. Each anchor must be there exactly once, or the recipe stops.
        def put_after(file, anchor, lines):
            text = (work/'published/debian'/file).read_text()
            assert text.count(anchor) == 1, (file, anchor)
            (overlay/file).write_text(text.replace(anchor, anchor+lines))
            shutil.copymode(work/'published/debian'/file, overlay/file)
        # the stereo layer's depth limits; Pillow and the fonts the glyph files of the 3D sentences are made from
        put_after('control', ' libpng-dev,\n',
                  ' libstereo-declare-dev (>= 1.12.2),\n python3-pil,\n fonts-dejavu-core,\n fonts-noto-cjk,\n')
        put_after('rules', 'override_dh_auto_install:\n',
                  '\t# the glyphs of the 3D sentences beyond ASCII, for each language and font (installed with the fonts)\n'
                  '\tpython3 src/libs/tgfclient/make-glyphs.py src/libs/tgfclient/stereotext.h data/data/fonts\n')
        rules = (overlay/'rules').read_text()
        anchor = '\trm -rf .sparky-lc\n'
        assert rules.count(anchor) == 1, anchor
        (overlay/'rules').write_text(rules.replace(anchor, anchor+'\trm -f data/data/fonts/*.glfx\n'))
    version = {'plib':'1.8.5-15+stereo3d3','torcs':'1.3.7+dfsg-5+stereo3d5'}[name]
    item = ('Expose per-draw screen planes and infinite backgrounds, retaining environment overrides.' if name == 'plib'
            else 'Enable 3D and 3D display settings in the Display options; the first start takes the screen\'s mode; '
                 'the separation is fitted to the person\'s depth limits; the 3D sentences in ten languages.')
    subprocess.run(['python3', str(os_tree/'repo/lc-successor.py'), '--in-place', '--next', version,
                    '--item', item, '--overlay', str(overlay), '--work', str(work), str(base), str(out)], check=True)
    for archive in base.parent.glob(name+'_*.orig.tar.*'):
        shutil.copyfile(archive, out/archive.name)
