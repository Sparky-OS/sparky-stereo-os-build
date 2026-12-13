#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""A new account's GTK theme comes from the selected look only (queue row 1221).

KDE's one-time update gtk_theme (kde-config-gtk-style, gtkconfig.upd) writes Breeze to GTK 3's settings.ini, GSettings,
xsettingsd and ~/.gtkrc-2.0 when an account has no GTK theme yet; at a first login it ran beside sparky-stereo-gtk-sync
and whichever wrote last won. sparky-stereo-gtk names the update done in /etc/xdg/kconf_updaterc.
This runs KDE's real kconf_update on the installed gtkconfig.upd and the installed sync in fresh accounts.

Usage, as an ordinary user in a container with the packages installed (kde-config-gtk-style, libkf6config-bin, dbus,
dconf, sparky-stereo-problems):
    test_gtk_first_login.py SYSTEM_CONFIG_DIR SYNC OUTPUT
SYSTEM_CONFIG_DIR is what the account's XDG_CONFIG_DIRS names (/etc/xdg on an installed system); SYNC the sync to run.
Red on a system without the file: the update alone writes Breeze. Green with it.
"""
import argparse
import glob
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('system', type=Path)
parser.add_argument('sync', type=Path)
parser.add_argument('output', type=Path)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=True)
UPDATE_FILE = Path('/usr/share/kconf_update/gtkconfig.upd')
found = glob.glob('/usr/lib/*/libexec/kf6/kconf_update')
if not found or not UPDATE_FILE.exists():
    raise SystemExit('kconf_update (libkf6config-bin) and gtkconfig.upd (kde-config-gtk-style) must be installed')
KCONF_UPDATE = found[0]
SCHEME, THEME = 'SparkyStereoOxygenDark', 'Sparky-Stereo-Oxygen-Dark'
OTHER_IDS = ('dont_use_gtk_css_for_window_decorations', 'remove_deprecated_gtk4_option_v2')


def environment(home, system=None):
    env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / '.config'), XDG_CONFIG_DIRS=str(system or args.system),
               XDG_STATE_HOME=str(home / '.local/state'), XDG_DATA_HOME=str(home / '.local/share'),
               XDG_RUNTIME_DIR=str(home / 'run'), LC_ALL='C.UTF-8', LANGUAGE='en',
               QT_LOGGING_RULES='kf.config.kconf_update.debug=true')
    for variable in ('DISPLAY', 'WAYLAND_DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'XAUTHORITY', 'GTK2_RC_FILES'):
        env.pop(variable, None)
    return env


def account(root, name):
    home = root / name
    (home / '.config').mkdir(parents=True)
    (home / 'run').mkdir(mode=0o700)
    (home / '.config/kdeglobals').write_text('[General]\nColorScheme=' + SCHEME + '\n')
    return home


def session(home, steps, system=None):
    """Run steps in order in one D-Bus session of the account; dconf's service is that session's.

    update: kconf_update on gtkconfig.upd alone; update-all: kconf_update as kded6 runs it at a login (every update
    file whose recorded times differ); sync: the GTK sync; seed-breeze: GSettings left on Breeze, as the fault left it.
    """
    words = {'update': f'"{KCONF_UPDATE}" "{UPDATE_FILE}"', 'update-all': f'"{KCONF_UPDATE}"', 'sync': f'sh "{args.sync}"',
             'seed-breeze': 'gsettings set org.gnome.desktop.interface gtk-theme Breeze'}
    script = 'set -u\n' + ''.join(f'echo "== {s}"\n{words[s]}; echo "== {s} exit $?"\n' for s in steps)
    return subprocess.run(['dbus-run-session', '--', 'sh', '-c', script], env=environment(home, system), text=True,
                          capture_output=True, timeout=300)


def stores(home):
    def last(path, pattern):
        try:
            text = path.read_text()
        except FileNotFoundError:
            return None
        values = re.findall(pattern, text, re.M)
        return values[-1] if values else None
    config = home / '.config'
    dconf = subprocess.run(['dconf', 'read', '/org/gnome/desktop/interface/gtk-theme'], env=environment(home),
                           text=True, capture_output=True)
    return {'gtk3': last(config / 'gtk-3.0/settings.ini', r'^gtk-theme-name\s*=\s*(.*?)\s*$'),
            'gtk4': last(config / 'gtk-4.0/settings.ini', r'^gtk-theme-name\s*=\s*(.*?)\s*$'),
            'gtk2': last(home / '.gtkrc-2.0', r'^gtk-theme-name\s*=\s*"?([^"\n]*)"?\s*$'),
            'xsettingsd': last(config / 'xsettingsd/xsettingsd.conf', r'^Net/ThemeName\s+"?([^"\n]*)"?\s*$'),
            'gsettings': dconf.stdout.strip().strip("'") or None}


def selected(seen):
    """Every place names the look's theme; xsettingsd's file may be absent (KDE's GTK module makes it in a session, and
    the sync updates it only where it exists, as xsettingsd reads nothing else)."""
    return all(seen[k] == THEME for k in ('gtk3', 'gtk4', 'gtk2', 'gsettings')) and seen['xsettingsd'] in (None, THEME)


def done(home):
    path = home / '.config/kconf_updaterc'
    if not path.exists():
        return []
    group = re.search(r'^\[gtkconfig\.upd\]\n((?:[^\[].*\n?)*)', path.read_text(), re.M)
    line = re.search(r'^done=(.*)$', group.group(1), re.M) if group else None
    return line.group(1).split(',') if line else []


results = []


def record(name, run, checks, extra=None):
    (args.output / (name + '.log')).write_text((run.stdout + run.stderr) if run else '')
    result = dict(case=name, checks=checks, passed=all(checks.values()), **(extra or {}))
    results.append(result)
    print(json.dumps(result))


with tempfile.TemporaryDirectory(prefix='gtk-first-login-') as temporary:
    root = Path(temporary)

    # The system file names the update done (read through KConfig's cascade, as kconf_update reads it).
    home = account(root, 'system-file')
    read = subprocess.run(['kreadconfig6', '--file', 'kconf_updaterc', '--group', 'gtkconfig.upd', '--key', 'done'],
                          env=environment(home), text=True, capture_output=True)
    record('system-file', read, {'names_gtk_theme': 'gtk_theme' in read.stdout.strip().split(',')})

    # A new account: KDE's updater alone writes no theme; its two other updates still run and are recorded.
    home = account(root, 'update-alone')
    run = session(home, ['update'])
    seen = stores(home)
    record('update-alone', run, {'update_exit_zero': '== update exit 0' in run.stdout,
                                 'gtk_theme_not_run': 'Running script "gtk_theme"' not in run.stderr,
                                 'no_theme_written': all(v in (None, '') for v in seen.values()),
                                 'other_updates_ran': all(i in done(home) for i in OTHER_IDS)}, {'stores': seen})

    # Either order of the updater and the sync leaves the selected look's theme in every place.
    for order in (['sync', 'update'], ['update', 'sync']):
        name = '-then-'.join(order)
        home = account(root, name)
        run = session(home, order)
        seen = stores(home)
        record(name, run, {'exit_zero': f'== {order[0]} exit 0' in run.stdout and f'== {order[1]} exit 0' in run.stdout,
                           'gtk_theme_not_run': 'Running script "gtk_theme"' not in run.stderr,
                           'every_store_selected': selected(seen)}, {'stores': seen})

    # An account that logged in before the upgrade (its first login on a system without the file, as published): at its
    # next login after the upgrade the updater, run as kded6 runs it, changes nothing of it, and the sync keeps the theme.
    without = root / 'system-without-the-file'
    without.mkdir()
    home = account(root, 'existing-account')
    first = session(home, ['update-all', 'sync'], system=without)
    before = {str(p): p.read_bytes() for p in sorted((home / '.config').rglob('*')) if p.is_file() and 'dconf' not in p.parts}
    before_stores = stores(home)
    run = session(home, ['update-all'])
    after = {str(p): p.read_bytes() for p in sorted((home / '.config').rglob('*')) if p.is_file() and 'dconf' not in p.parts}
    changed = sorted(p for p in set(before) | set(after) if before.get(p) != after.get(p))
    again = session(home, ['sync'])
    record('existing-account', run, {'first_login_exit_zero': first.returncode == 0,
                                      'files_unchanged': not changed,
                                      'stores_unchanged': stores(home) == before_stores,
                                      'gtk_theme_not_run': 'Running script "gtk_theme"' not in run.stderr,
                                      'next_sync_selected': again.returncode == 0 and selected(stores(home))},
           {'changed': changed, 'first_login_gtk_theme_ran': 'Running script "gtk_theme"' in first.stderr})

    # An account that got Breeze from the race before the fix: at its next login the sync puts the look's theme everywhere.
    home = account(root, 'breeze-before')
    first = session(home, ['update-all'], system=without)
    for version in ('3.0', '4.0'):
        (home / f'.config/gtk-{version}').mkdir(exist_ok=True)
        (home / f'.config/gtk-{version}/settings.ini').write_text('[Settings]\ngtk-theme-name=Breeze\n')
    (home / '.gtkrc-2.0').write_text('gtk-theme-name="Breeze"\n')
    (home / '.config/xsettingsd').mkdir(exist_ok=True)
    (home / '.config/xsettingsd/xsettingsd.conf').write_text('Net/ThemeName "Breeze"\n')
    seeded = session(home, ['seed-breeze'])
    left = stores(home)
    run = session(home, ['update-all', 'sync'])
    seen = stores(home)
    record('breeze-before', run, {'seeded_breeze': all(v == 'Breeze' for v in left.values() if v is not None) and seeded.returncode == 0,
                                  'exit_zero': run.returncode == 0,
                                  'every_store_selected': selected(seen)},
           {'before': left, 'stores': seen})

(args.output / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
failed = sum(not r['passed'] for r in results)
print(f'{len(results)} cases; {failed} failed')
raise SystemExit(bool(failed))
