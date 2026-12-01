#!/usr/bin/env python3
"""Run the kit's whole-build step as far as its wasm targets, without the host's stage-2 compile.

Preparation only: a preparation machine never runs a whole Rust build. The step's own
environment and commands run unchanged (build_step.main from /scripts). The one difference is
debian/dh_auto_build.stamp, created just before the measured compile, so debian/rules skips the
host's stage-2 build and goes on to override_dh_auto_build-indep, whose bootstrap call names
the wasm targets. The compile runs without perf and GNU time, which need capabilities that a
preparation container is not given; the command and its environment are the step's own.
"""
import json
import os
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, '/scripts')
import build_step  # noqa: E402

WATCHED = ('CC', 'CXX', 'AR', 'RANLIB', 'CFLAGS', 'CXXFLAGS', 'MAKEFLAGS', 'DEB_BUILD_OPTIONS', 'LC_ALL')


def run(command, output, expected=0):
    output.mkdir(parents=True, exist_ok=False)
    if output.name == 'compile':
        Path('debian/dh_auto_build.stamp').touch()
    env = dict(os.environ, LC_ALL='C')
    given = {k: v for k, v in sorted(env.items())
             if k in WATCHED or k.startswith(('CC_', 'CXX_', 'AR_', 'TARGET_CC', 'CARGO_TARGET_'))}
    (output/'probe.json').write_text(json.dumps({'command': command, 'environment': given}, indent=2)+'\n')
    with (output/'stdout').open('wb') as out, (output/'stderr').open('wb') as err:
        r = subprocess.run(command, stdout=out, stderr=err, env=env)
    if r.returncode != expected:
        raise RuntimeError(f'command exit {r.returncode}, expected {expected}; inspect {output}/stderr')
    return {}


build_step.run = run
build_step.main(*sys.argv[1:])
