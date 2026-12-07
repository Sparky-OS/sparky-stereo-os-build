#!/usr/bin/env python3
# Sparky Stereo OS: Debian's libraw packaging (0.22.3-2, library libraw25) turned to the library version of LibRaw's master
# (libraw.so.27 and libraw_r.so.27, binary package libraw27), with nothing else changed (queue row 642).
# Created by Daniel Ramos (Capitain Jack) 2026/12/07
# Copyright 2026 under the GNU GPL3 License
# Usage: new-soname.py DEBIAN_DIR SYMBOLS_FILE
#   DEBIAN_DIR: Debian's debian/ folder, edited in place; SYMBOLS_FILE: this recipe's libraw27.symbols
# Every edit must match exactly where Debian has it, or the script stops: a new Debian revision is read before it is used.
import shutil
import sys
from pathlib import Path

OLD, NEW = 'libraw25', 'libraw27'


def replace_once(path, old, new):
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit(f'{path}: expected {old!r} once, found {text.count(old)}')
    path.write_text(text.replace(old, new))


def main():
    debian = Path(sys.argv[1])
    symbols = Path(sys.argv[2])
    control = debian / 'control'
    replace_once(control, f'Package: {OLD}\n', f'Package: {NEW}\n')
    replace_once(control, f' {OLD} (= ${{binary:Version}}),\n', f' {NEW} (= ${{binary:Version}}),\n')
    if OLD in control.read_text():
        sys.exit(f'{control}: {OLD} is still named')
    install = debian / f'{OLD}.install'
    if install.read_text() != 'usr/lib/*/lib*so.*\n':
        sys.exit(f'{install}: not the one line Debian 0.22.3-2 has')
    install.rename(debian / f'{NEW}.install')
    overrides = debian / f'{OLD}.lintian-overrides'
    text = overrides.read_text()
    expected = ('libraw25: spelling-error-in-binary Optio Option [usr/lib/*/libraw.so.25.0.0]\n'
                'libraw25: spelling-error-in-binary Optio Option [usr/lib/*/libraw_r.so.25.0.0]\n')
    if text != expected:
        sys.exit(f'{overrides}: not the two lines Debian 0.22.3-2 has')
    (debian / f'{NEW}.lintian-overrides').write_text(text.replace(OLD, NEW).replace('.so.25.0.0', '.so.27.0.0'))
    overrides.unlink()
    old_symbols = debian / f'{OLD}.symbols'
    if not old_symbols.read_text().splitlines()[1] == 'libraw.so.25 libraw25 #MINVER#':
        sys.exit(f'{old_symbols}: not the header Debian 0.22.3-2 has')
    old_symbols.unlink()
    shutil.copyfile(symbols, debian / f'{NEW}.symbols')
    left = [str(p) for p in debian.rglob('*') if p.is_file() and OLD in p.read_text(errors='replace') and p.name != 'changelog']
    if left:
        sys.exit('still naming ' + OLD + ': ' + ', '.join(left))


if __name__ == '__main__':
    main()
