#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2027 Daniel Campos Ramos
# SPDX-License-Identifier: GPL-3.0-or-later
"""Usage: clean-texts-21.py patches DEBIAN OVERLAY
       clean-texts-21.py changelog CHANGELOG

Writes into OVERLAY the patches of DEBIAN, or rewrites CHANGELOG in its place, where entries, headers and comments name a request
by its number or quote who asked and when: those words say nothing about the code. The meaning and the credits stay, and so does
the line count of every hunk. A patch that does not change is not written; a text the patterns leave behind, or another number of
patches, is an error."""
import re
import sys
import textwrap
from pathlib import Path

DAY = r'(?:20\d\d-\d\d-\d\d|\d\d? [A-Z][a-z]+\s+20\d\d)'
REQUEST = r'(?:(?:[Qq]ueue )?[Rr]ow\s+\d+|ORDER \d+[a-z]?)'
RULES = (
    (r'(Origin: other, )(?:Sparky-OS )?' + REQUEST, r'\1Sparky Stereo OS'),
    (r'\s*\((?:Sparky Stereo OS )?' + REQUEST + r'\)', ''),
    (r'\(row\s+\d+; ', '('),
    (r'(\([^()]*), ' + REQUEST + r'\)', r'\1)'),  # the last of several things in one bracket
    (r'\s*\([A-Z][a-z]+, ' + DAY + r'(?::[^()]*)?\)', ''),
    (r'(?m)^[A-Z][a-z]+ [A-Z][a-z]+, ' + DAY + r' and ' + DAY + r': the ', 'The '),
    (r'(?m)^ ' + REQUEST + r'[.:] ([a-z])', lambda m: ' ' + m[1].upper()),
    (r'(?m)^ ' + REQUEST + r'[.:] ', ' '),
    (r'(?m)^([ +-]\s*// )' + REQUEST + r': ', r'\1'),
)
LEFT = re.compile(REQUEST + r'|\([A-Z][a-z]+, ' + DAY)


def hunk_lines(text):
    start = re.search(r'(?m)^(?:diff |--- a/)', text)
    return text[start.start():].count('\n') if start else 0


def cleaned(path):
    text = path.read_text()
    for pattern, by in RULES:
        text = re.sub(pattern, by, text)
    if LEFT.search(text):
        raise SystemExit(f'{path.name}: not cleaned: {LEFT.search(text)[0]!r}')
    return text


def patches(debian, overlay):
    changed = []
    for path in sorted((debian / 'patches').glob('*.patch')):
        old, new = path.read_text(), cleaned(path)
        if new == old:
            continue
        if hunk_lines(old) != hunk_lines(new):
            raise SystemExit(f'{path.name}: a hunk changed its length')
        changed.append(path.name)
        (overlay / 'patches' / path.name).write_text(new)
    if len(changed) != 13:
        raise SystemExit(f'13 patches carry such words, changed {len(changed)}: {changed}')


def changelog(path):
    # a removal can join two lines
    lines = (textwrap.wrap(line, 80, subsequent_indent='    ', break_on_hyphens=False) if len(line) > 80 and line[:2] == '  ' else [line]
             for line in cleaned(path).split('\n'))
    path.write_text('\n'.join(line for part in lines for line in part))


{'patches': patches, 'changelog': changelog}[sys.argv[1]](*map(Path, sys.argv[2:]))
