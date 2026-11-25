#!/usr/bin/env python3
"""Check the saved wallet-case receipts and write a new acceptance table."""
import argparse
from pathlib import Path
import re
import subprocess
import sys


def now():
    return subprocess.check_output(['date', '-u', '+%Y-%m-%dT%H:%M:%SZ'], text=True).strip()


def loadavg():
    return ' '.join(Path('/proc/loadavg').read_text().split()[:3])


def digest_rows(path):
    return set(re.findall(r'^([0-9a-f]{64}\s+\./\S+)$', path.read_text(), re.M))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('evidence', type=Path)
    parser.add_argument('output', type=Path, help='A new output directory')
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    started = now(), loadavg()
    rows = []
    root = args.evidence

    def check(label, requirements):
        failed = []
        for name, required in requirements.items():
            path = root / name
            value = path.read_text() if path.is_file() else ''
            failed.extend(f'{name} lacks {expected!r}' for expected in required if expected not in value)
        rows.append((label, 'fail' if failed else 'pass', '; '.join(failed)))

    def same_original(case):
        before, after = (root / f'packaged-{case}-{part}.txt' for part in ('before', 'live' if case == 'mismatch' else 'after'))
        matches = before.is_file() and after.is_file() and digest_rows(before) and digest_rows(before) == digest_rows(after)
        rows.append((f'{case} original file digests', 'pass' if matches else 'fail', ''))

    check('fresh login and wallet clients', {
        'packaged-fresh-final-fixed.txt': ('sparky-stereo-wallet-session\t0.1.3', 'Early owner before activation',
                                              'Exe=/usr/bin/ksecretd', '(<false>,)',
                                              'without needing any second input'),
        'packaged-fresh-final-apis.txt': ('sparky-stereo-wallet-session\t0.1.3',
                                         'Exe=/usr/bin/plasmashell', 'Exe=/usr/bin/ksecretd', '(<false>,)',
                                         'QtKeychain write and read-back matched',
                                         'SignOn password read back correctly',
                                         'SignOn synthetic token read back correctly'),
    })
    check('three existing consumer credentials', {
        'packaged-old-app-writers.txt': ('credential_prompts=0', 'Pinentry returned_fixture=True cached=True'),
        'packaged-vlc-native.txt': ('VLC playback=True login_prompts=0',),
        'packaged-recovery.txt': ('Exe=/usr/bin/ksecretd', 'credential_prompts=0',
                                  'Pinentry returned_fixture=True cached=True', 'VLC playback=True login_prompts=0'),
    })
    for case, evidence, message in (('mismatch', 'live', 'LOCAL3'), ('refusal', 'after', 'LOCAL4'),
                                    ('locked', 'after', 'LOCAL2')):
        check(case + ' keeps GNOME Keyring and offers retry', {
            f'packaged-{case}-{evidence}.txt': ('Exe=/usr/bin/gnome-keyring-daemon',
                                               f'Problem message={message}', 'Problem actions=retry'),
        })
        same_original(case)
    check('existing preference before and after upgrade', {
        'packaged-explicit-before-verified.txt': ('Exe=/usr/bin/gnome-keyring-daemon',),
        'packaged-explicit-after-verified.txt': ('Exe=/usr/bin/gnome-keyring-daemon', 'Preference=false'),
    })
    check('repeat logins do not repeat carry', {
        'packaged-idempotent.txt': ('Copies before=1 after=1', 'credential_prompts=0'),
        'packaged-recovery.txt': ('Problem records=0',),
    })
    with (args.output / 'results.tsv').open('w') as report:
        report.write('claim\tresult\tdetail\n')
        for row in rows:
            report.write('\t'.join(row) + '\n')
    finished = now(), loadavg()
    (args.output / 'load.tsv').write_text(f'start\t{started[0]}\t{started[1]}\nend\t{finished[0]}\t{finished[1]}\n')
    for label, verdict, _ in rows:
        print(f'{verdict}\t{label}')
    return any(verdict != 'pass' for _, verdict, _ in rows)


if __name__ == '__main__':
    sys.exit(main())
