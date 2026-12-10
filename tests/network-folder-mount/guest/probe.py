#!/usr/bin/python3 -I
"""Row 681: is the desktop still answering? Run as the person, in their session's bus.

  probe.py SECONDS OUT.tsv [TARGET...]     TARGET: dolphin, plasmashell, kded (default: all three)

Every half second each target is asked one question that its main thread must answer (a D-Bus call on an object of the
program's GUI thread), with a 60 s limit; a line per answer: seconds since the start, target, milliseconds, status.
A program whose main thread waits on a file system call answers late or not at all, which is what a person meets as a
frozen window.
"""
import subprocess
import sys
import time

CALLS = {
    # Dolphin: MainWindow.isUrlOpen runs in the main window's thread
    'dolphin': lambda name: ['gdbus', 'call', '--session', '--timeout', '60', '--dest', name, '--object-path',
                             '/dolphin/Dolphin_1', '--method', 'org.kde.dolphin.MainWindow.isUrlOpen', 'file:///'],
    # plasmashell: a property of the shell object, read in its main thread
    'plasmashell': lambda name: ['gdbus', 'call', '--session', '--timeout', '60', '--dest', 'org.kde.plasmashell',
                                 '--object-path', '/PlasmaShell', '--method', 'org.freedesktop.DBus.Properties.Get',
                                 'org.kde.PlasmaShell', 'editMode'],
    # kded6 (Solid's device notifier, the password server live here)
    'kded': lambda name: ['gdbus', 'call', '--session', '--timeout', '60', '--dest', 'org.kde.kded6',
                          '--object-path', '/kded', '--method', 'org.kde.kded6.loadedModules'],
}


def dolphin_name():
    out = subprocess.run(['gdbus', 'call', '--session', '--dest', 'org.freedesktop.DBus', '--object-path',
                          '/org/freedesktop/DBus', '--method', 'org.freedesktop.DBus.ListNames'],
                         capture_output=True, text=True, timeout=10).stdout
    for tok in out.replace('[', ' ').replace(']', ' ').replace(',', ' ').replace("'", ' ').split():
        if tok.startswith('org.kde.dolphin-'):
            return tok
    return None


def main(argv):
    seconds, out = float(argv[1]), argv[2]
    targets = argv[3:] or ['dolphin', 'plasmashell', 'kded']
    dname = dolphin_name() if 'dolphin' in targets else None
    t0 = time.monotonic()
    with open(out, 'w', encoding='utf-8') as f:
        f.write('t\ttarget\tms\tstatus\n')
        while time.monotonic() - t0 < seconds:
            for t in targets:
                if t == 'dolphin' and not dname:
                    continue
                s = time.monotonic()
                try:
                    r = subprocess.run(CALLS[t](dname), capture_output=True, text=True, timeout=65)
                    status = 'ok' if r.returncode == 0 else 'error:' + r.stderr.strip().splitlines()[-1][:80]
                except subprocess.TimeoutExpired:
                    status = 'timeout'
                ms = (time.monotonic() - s) * 1000
                f.write(f'{s - t0:.1f}\t{t}\t{ms:.0f}\t{status}\n')
                f.flush()
            time.sleep(0.5)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
