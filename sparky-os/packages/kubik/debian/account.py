#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""User session switch for Kubik. Keep an undo job until the last key is back."""
import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import time

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import Gio, GLib

SERVICE = 'io.github.dionatansimioni.kubik.Session'
PROGRAM = Path('/usr/lib/kubik/account')
ROOT = Path(GLib.get_user_state_dir()) / 'kubik'
STATE = ROOT / 'switch.json'
UNDO = ROOT / 'recover.py'
START = Path(GLib.get_user_config_dir()) / 'autostart/kubik-session.desktop'
OPTIONS = [('Plugins', 'kubikEnabled'), ('Plugins', 'kubikanimationsEnabled'), ('Script-kubik', 'Enabled')]
DIRECTIONS = ['Left', 'Right', 'Up', 'Down']
KDE = (['Window Quick Tile ' + d for d in ['Left', 'Right', 'Top', 'Bottom']]
       + ['Window to Previous Screen', 'Window to Next Screen']
       + ['Switch Window ' + d for d in DIRECTIONS])
# scripts/shortcuts.sh, plus the fixed handlers in Kubik.qml.
BINDINGS = {'Kubik: ' + verb + ' ' + d: base + n
            for verb, base in [('Focus', 285212690), ('Move', 318767122), ('Resize', 419430418)]
            for d, n in zip(DIRECTIONS, (0, 2, 1, 3))}
BINDINGS.update({'Kubik: Rotate split': 268435535, 'Kubik: Toggle floating': 268435526,
                 'Kubik: Toggle monocle': 268435533, 'Kubik: Toggle tiling': 268435545,
                 'Kubik: Next tab': 352321537, 'Kubik: Previous tab': 385875969})
ACTIONS = list(BINDINGS) + ['Kubik: Log state']


def atomic(path, text):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    tmp = path.with_suffix('.new')
    tmp.write_text(text)
    tmp.replace(path)


def call(*args):
    return subprocess.check_output(args, text=True, timeout=10).rstrip('\n')


def read(group, key):
    return call('kreadconfig6', '--file', 'kwinrc', '--group', group, '--key', key, '--default', 'unset')


def write(group, key, value):
    call('kwriteconfig6', '--file', 'kwinrc', '--group', group, '--key', key,
         '--delete' if value == 'unset' else value)
    if read(group, key) != value:
        raise RuntimeError(key)


def get(name):
    return [list(x[0]) for x in accel.shortcutKeys(['kwin', name, 'KWin', name])]


def assign(name, keys):
    identity = ['kwin', name, 'KWin', name]
    accel.setForeignShortcutKeys(identity, [(seq,) for seq in keys])
    if get(name) != keys:
        raise RuntimeError(name)


def loaded():
    return bool(script.isScriptLoaded('kubik'))


def animated():
    return bool(effect.isEffectLoaded('kubikanimations'))


def wait(predicate, step):
    for _ in range(60):
        if predicate():
            return
        time.sleep(0.1)
    raise RuntimeError(step)


def setup_undo(snapshot):
    if START.exists() or UNDO.exists():
        raise RuntimeError('kubik-session.desktop')
    # The account may next log in after apt has removed the package.
    # Like Kubik's saved uninstall script, this copy can finish the undo by itself.
    atomic(UNDO, PROGRAM.read_text())
    path = str(UNDO).replace('\\', '\\\\').replace('%', '%%')
    for char in '"$' + chr(96):
        path = path.replace(char, '\\' + char)
    path = path.replace('\\', '\\\\')
    atomic(STATE, json.dumps(snapshot))
    atomic(START, '[Desktop Entry]\nType=Application\nOnlyShowIn=KDE;\nName=Kubik\n'
           + 'Exec=/usr/bin/python3 "' + path + '" login\n')


def disable():
    if not STATE.exists():
        return
    data = json.loads(STATE.read_text())
    data['active'] = False
    atomic(STATE, json.dumps(data))
    for (group, key), old in zip(OPTIONS, data['options']):
        write(group, key, old)
    if loaded():
        script.unloadScript('kubik')
    if animated():
        effect.unloadEffect('kubikanimations')
    kwin.reconfigure()
    wait(lambda: not loaded() and not animated(), 'KWin')
    for action in ACTIONS:
        if get(action):
            assign(action, [])
        accel.unregister('kwin', action)
    for name, keys in data['keys'].items():
        if get(name) != keys:
            assign(name, keys)
    START.unlink(missing_ok=True)
    UNDO.unlink(missing_ok=True)
    STATE.unlink()


def enable():
    if STATE.exists() or loaded() or animated():
        raise RuntimeError('KWin / Kubik')
    for folder in ['kwin/scripts/kubik', 'kwin/effects/kubikanimations',
                   'plasma/plasmoids/io.github.dionatansimioni.kubik']:
        if (Path(GLib.get_user_data_dir()) / folder).exists():
            raise RuntimeError(folder)
    values = [read(*pair) for pair in OPTIONS]
    if any(v.lower() not in ('false', 'unset', '0') for v in values[:2]):
        raise RuntimeError('kwinrc [Plugins]')
    saved = {a: get(a) for a in KDE}
    snapshot = {'keys': saved, 'options': values, 'active': False}
    try:
        setup_undo(snapshot)
        for name, keys in saved.items():
            # Keep any additional sequences the person assigned to these actions.
            keep = [k for k in keys if k[0] not in BINDINGS.values()]
            if keys != keep:
                assign(name, keep)
        for pair in OPTIONS:
            write(*pair, 'true')
        kwin.reconfigure()
        script.start()
        wait(loaded, 'kubik')
        if not animated():
            effect.loadEffect('kubikanimations')
        wait(animated, 'kubikanimations')
        custom = read('Script-kubik', 'CustomShortcuts').split(',')
        time.sleep(.5)
        for name, number in BINDINGS.items():
            if name not in custom and not get(name):
                assign(name, [[number, 0, 0, 0]])
        snapshot['active'] = True
        atomic(STATE, json.dumps(snapshot))
        subprocess.Popen([sys.executable, PROGRAM, 'watch'], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        wait(lambda: bus.name_has_owner(SERVICE), SERVICE)
    except Exception:
        disable()
        raise


def watch():
    loop = GLib.MainLoop()
    def changed(*args):
        if not STATE.exists():
            loop.quit()
        elif not PROGRAM.exists():
            try:
                with lock:
                    disable()
            except Exception as error:
                subprocess.run(['notify-send', '-u', 'critical', 'Kubik', str(error)])
            loop.quit()
        return False
    monitors = []
    for path in (STATE, PROGRAM):
        monitor = Gio.File.new_for_path(str(path)).monitor_file(Gio.FileMonitorFlags.NONE, None)
        monitor.connect('changed', lambda *args: GLib.timeout_add(400, changed))
        monitors.append(monitor)
    if bus.request_name(SERVICE, dbus.bus.NAME_FLAG_DO_NOT_QUEUE) != 1:
        return
    GLib.idle_add(changed)
    loop.run()


def main(action):
    if action == 'watch':
        watch()
        return
    if action == 'login' and PROGRAM.exists() and Path(__file__) != PROGRAM:
        os.execv(PROGRAM, [str(PROGRAM), 'login'])
    if action == 'login' and STATE.exists() and PROGRAM.exists() and json.loads(STATE.read_text())['active']:
        watch()
        return
    fcntl.flock(lock, fcntl.LOCK_EX)
    if action == 'on':
        enable()
    elif action in ('off', 'login'):
        disable()
    elif action == 'status':
        print('on' if STATE.exists() else 'off')
    else:
        raise ValueError(action)


if __name__ == '__main__':
    os.umask(0o077)
    DBusGMainLoop(set_as_default=True)
    try:
        bus = dbus.SessionBus()
        accel = dbus.Interface(bus.get_object('org.kde.kglobalaccel', '/kglobalaccel'), 'org.kde.KGlobalAccel')
        def interface(path, name):
            return dbus.Interface(bus.get_object('org.kde.KWin', path), name)
        script = interface('/Scripting', 'org.kde.kwin.Scripting')
        effect = interface('/Effects', 'org.kde.kwin.Effects')
        kwin = interface('/KWin', 'org.kde.KWin')
        lock = open(Path(GLib.get_user_runtime_dir()) / 'kubik.lock', 'a')
        main(sys.argv[1])
    except Exception as error:
        if sys.argv[1] == 'login':
            subprocess.run(['notify-send', '-u', 'critical', 'Kubik', str(error)])
        sys.exit(str(error))
