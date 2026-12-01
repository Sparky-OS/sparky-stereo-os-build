#!/usr/bin/env python3
"""Run one build step of the kit with plain process accounting instead of perf and GNU time.

Preparation only: a container without the kit's perf capabilities cannot start perf. The
step's environment, commands and checks are the kit's own (build_step.main from /scripts);
only the measuring wrapper differs, and no number it leaves is a measurement.
"""
import json
import os
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, '/scripts')
import build_step  # noqa: E402

WATCHED = ('CC', 'CXX', 'AR', 'RANLIB', 'MAKEFLAGS', 'DEB_BUILD_OPTIONS', 'LC_ALL')


def run(command, output, expected=0):
    output.mkdir(parents=True, exist_ok=False)
    env = dict(os.environ, LC_ALL='C')
    given = {k: v for k, v in sorted(env.items())
             if k in WATCHED or k.startswith(('CC_', 'CXX_', 'AR_', 'TARGET_CC', 'CARGO_TARGET_'))}
    (output/'plain.json').write_text(json.dumps({'command': command, 'environment': given}, indent=2)+'\n')
    with (output/'stdout').open('wb') as out, (output/'stderr').open('wb') as err:
        r = subprocess.run(command, stdout=out, stderr=err, env=env)
    if r.returncode != expected:
        raise RuntimeError(f'command exit {r.returncode}, expected {expected}; inspect {output}/stderr')
    return {}


build_step.run = run
build_step.main(*sys.argv[1:])
