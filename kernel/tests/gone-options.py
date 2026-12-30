#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""gone-options.py OLD.config NEW.config TREE [NAMED]: what the kernel of OLD.config had on and the kernel of NEW.config has not.

A new line renames options and removes drivers. An old name that a base configuration still carries is only a "transitional" entry, or no
entry at all, and the function is off with no message. Each option that was y or m and is not set now is printed with what TREE says about
it: renamed (a transitional entry, with the option whose default reads it and that option's value now), known and off, or gone from the
tree. Kconfig says nothing about the last kind, so each one is named in NAMED (gone-options.txt beside this script) with its successor, or
with "-" and the reason it has none. An option that was built in and is a module now, under its own name or a new one, does its work only
once something loads the module, so it is named in NAMED as well, with what loads it. Exit status 1 while a renamed or known option is off,
a gone option or one that went from built in to a module is not named there, or a named successor is off.
"""
import pathlib
import re
import sys


def read(path):
    return dict(re.findall(r'(?m)^CONFIG_(\w+)=(.*)$', pathlib.Path(path).read_text()))


old, new, tree = read(sys.argv[1]), read(sys.argv[2]), pathlib.Path(sys.argv[3])
names = pathlib.Path(sys.argv[4]) if len(sys.argv) > 4 else pathlib.Path(__file__).with_name('gone-options.txt')
named = {}
for line in names.read_text().splitlines():
    if line and not line.startswith('#'):
        option, successor, reason = line.split(None, 2)
        named[option] = successor, reason
known, transitional, heirs = set(), set(), {}
for kconfig in tree.rglob('Kconfig*'):
    name = None
    for line in kconfig.read_text(errors='replace').splitlines():
        if entry := re.match(r'\s*(?:menu)?config (\w+)', line):
            name = entry[1]
            known.add(name)
        elif name and re.match(r'\s+transitional\s*$', line):
            transitional.add(name)
        elif name and (default := re.match(r'\s+default (\w+)\s*(?:$|if)', line)):
            heirs.setdefault(default[1], []).append(name)
lost = unnamed = without = modules = 0


def module_now(option, now):
    """The words for an option that was built in, when NOW, the option that does its work, is a module; counts it unless NAMED has it."""
    global modules
    if old[option] != 'y' or new.get(now) != 'm':
        return ''
    if option in named and named[option][0] == now:
        return f'; was built in: {named[option][1]}'
    modules += 1
    return f'; was BUILT IN, a module now, NOT NAMED in {names.name}'


for option in sorted(old):
    if old[option] not in ('y', 'm') or new.get(option) == old[option]:
        continue
    if option in new:
        print(f'{option}: {old[option]} -> {new[option]}{module_now(option, option)}')
    elif option in transitional:
        values = [f'{heir}={new.get(heir, "off")}' for heir in heirs.get(option, [])]
        lost += not any(heir in new for heir in heirs.get(option, []))
        moved = ''.join(module_now(option, heir) for heir in heirs.get(option, []))
        print(f'{option}={old[option]}: renamed, {" ".join(values) or "no option reads it"}{moved}')
    elif option in known:
        lost += 1
        print(f'{option}={old[option]}: known, off')
    elif option not in named:
        unnamed += 1
        print(f'{option}={old[option]}: gone from the tree, NOT NAMED in {names.name}')
    else:
        successor, reason = named[option]
        if successor != '-' and new.get(successor) not in ('y', 'm'):
            without += 1
            print(f'{option}={old[option]}: gone from the tree, its successor {successor} is OFF')
        else:
            print(f'{option}={old[option]}: gone from the tree, ' + (f'{successor}={new[successor]}' if successor != '-' else f'none: {reason}'))
print(f'{lost} renamed or known options are off, {unnamed} gone options are not named, {without} named successors are off, '
      f'{modules} built-in options are modules now and not named')
sys.exit(bool(lost or unnamed or without or modules))
