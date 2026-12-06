#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""tests/test-tmpdir.py for Wine 11.0 (row 609): the ownership fix is Debian's own since 10.0~repack-12.2
(Closes: #1110936), so the red is Debian 10.0~repack-12's include/wine/server_tmpdir.h and the green the header of
wine 11.0~repack-1+stereo3d1+lc1 (Debian 11.0~repack-1's, unchanged by our series). Same probe (tests/tmpdir.c),
same four cases, same expectations as the 10.0 test.
  test-tmpdir-11.py OLD_HEADER_DIR FIXED_HEADER_DIR TMPDIR_C WORK"""
import json, os, shutil, subprocess, sys
from pathlib import Path

old_dir, fixed_dir, probe_c, work = map(Path, sys.argv[1:5])
work = work.resolve()
if Path(f'/run/user/{os.getuid()}').exists():
    raise SystemExit('Use an isolated user without /run/user/UID to exercise the TMPDIR fallback')
work.mkdir(parents=True, exist_ok=False)
rows = []
for version, headers in (('old', old_dir), ('fixed', fixed_dir)):
    tree = work / version
    include = tree / 'include/wine'
    include.mkdir(parents=True)
    shutil.copy2(headers / 'server_tmpdir.h', include)
    subprocess.run(['cc', '-g', '-Wall', '-Wextra', '-Werror', '-fsanitize=address', '-I' + str(include), str(probe_c),
                    '-o', str(tree / 'probe')], check=True)
    for label, tmp in [('unset', None), ('tmp', '/tmp'), ('custom', str(work / 'custom')), ('spaces', str(work / 'with spaces'))]:
        cfg = work / (version + '-' + label)
        cfg.mkdir(mode=0o700)
        env = os.environ.copy()
        env.pop('TMPDIR', None)
        if tmp is not None:
            Path(tmp).mkdir(exist_ok=True)
            env['TMPDIR'] = tmp
        env['ASAN_OPTIONS'] = 'detect_leaks=0'
        result = subprocess.run([str(tree / 'probe'), str(cfg)], env=env, capture_output=True, text=True)
        (work / (version + '-' + label + '.log')).write_text(result.stdout + result.stderr)
        expected = (result.returncode == 0 if version == 'fixed' or tmp is None else
                    result.returncode != 0 and 'attempting free on address which was not malloc()-ed' in result.stderr)
        rows.append({'version': version, 'case': label, 'returncode': result.returncode, 'expected_result': expected})
(work / 'result.json').write_text(json.dumps(rows, indent=2) + '\n')
print(json.dumps(rows))
bad = [r for r in rows if not r['expected_result']]
print('PASS: unset TMPDIR control, three old-code negatives and all four corrected cases' if not bad else 'FAIL %s' % bad)
raise SystemExit(1 if bad else 0)
