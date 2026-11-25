#!/usr/bin/python3
"""Ask the installed GNOME Pinentry to save or reuse a synthetic passphrase."""
import argparse
import os
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=('seed', 'reuse'))
    parser.add_argument('expected_value', type=Path)
    args = parser.parse_args()
    wanted = args.expected_value.read_bytes().strip()
    requests = (b'OPTION allow-external-password-cache\n'
                b'OPTION default-pwmngr=Save in the password store\n'
                b'SETKEYINFO u/PIM66-SYNTHETIC-GPG-KEY\n'
                b'SETDESC PIM66%20Pinentry%20fixture\n'
                b'SETPROMPT Fixture%20passphrase\n'
                b'SETTIMEOUT 120\nGETPIN\nBYE\n')
    timeout = 140 if args.mode == 'seed' else 8
    env = dict(os.environ, PINENTRY_KDE_USE_WALLET='1')
    try:
        process = subprocess.run(['/usr/bin/pinentry-gnome3'], input=requests,
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 timeout=timeout, env=env, check=False)
    except subprocess.TimeoutExpired:
        print('Pinentry did not return its cached value without input')
        return 1
    lines = process.stdout.splitlines()
    values = [line[2:] for line in lines if line.startswith(b'D ')]
    cached = any(line.startswith(b'S PASSWORD_FROM_CACHE') for line in lines)
    good = values == [wanted]
    print(f'Pinentry returned_fixture={good} cached={cached} mode={args.mode}')
    return 0 if good and cached == (args.mode == 'reuse') else 1


if __name__ == '__main__':
    raise SystemExit(main())
