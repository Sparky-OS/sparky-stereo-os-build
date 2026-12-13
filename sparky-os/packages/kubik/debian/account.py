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


# The manager and the saved login job must give the same advice even after removal.
LANGUAGES = ('en', 'pt', 'pl', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW')
MESSAGES = {
    'local': (
        "Kubik found a manual installation in {}. Run that copy’s uninstall.sh, then turn on Kubik again.",
        "O Kubik encontrou uma instalação manual em {}. Execute o uninstall.sh dessa cópia e ative o Kubik novamente.",
        "Znaleziono ręczną instalację Kubika w {}. Uruchom skrypt uninstall.sh tej kopii i ponownie włącz Kubik.",
        "Kubik a trouvé une installation manuelle dans {}. Exécutez le script uninstall.sh de cette copie, puis réactivez Kubik.",
        "Kubik wurde bereits manuell in {} installiert. Führen Sie uninstall.sh dieser Kopie aus und aktivieren Sie Kubik erneut.",
        "Kubik encontró una instalación manual en {}. Ejecute el archivo uninstall.sh de esa copia y vuelva a activar Kubik.",
        "{} に手動でインストールした Kubik があります。そのコピーの uninstall.sh を実行してから、Kubik を再度有効にしてください。",
        "{}에 수동으로 설치한 Kubik이 있습니다. 해당 사본의 uninstall.sh를 실행한 후 Kubik을 다시 켜세요.",
        "在 {} 中发现手动安装的 Kubik。请运行该版本的 uninstall.sh，然后重新开启 Kubik。",
        "在 {} 中找到手動安裝的 Kubik。請執行該版本的 uninstall.sh，然後重新開啟 Kubik。",
    ),
    'active': (
        "Another installation already enabled Kubik in KWin. Turn off the Kubik script and effect in System Settings, then try again.",
        "Outra instalação já ativou o Kubik no KWin. Desative o script e o efeito do Kubik nas Configurações do sistema e tente novamente.",
        "Inna instalacja włączyła już Kubik w KWin. Wyłącz skrypt i efekt Kubika w Ustawieniach systemowych i spróbuj ponownie.",
        "Une autre installation a déjà activé Kubik dans KWin. Désactivez le script et l’effet Kubik dans la configuration du système, puis réessayez.",
        "Eine andere Installation hat Kubik in KWin bereits aktiviert. Deaktivieren Sie Skript und Effekt von Kubik in den Systemeinstellungen und versuchen Sie es erneut.",
        "Otra instalación ya activó Kubik en KWin. Desactive el script y el efecto de Kubik en Preferencias del sistema y vuelva a intentarlo.",
        "別のインストールで Kubik が既に KWin で有効になっています。システム設定で Kubik のスクリプトと効果を無効にして、もう一度お試しください。",
        "다른 설치본이 이미 KWin에서 Kubik을 켰습니다. 시스템 설정에서 Kubik 스크립트와 효과를 끈 후 다시 시도하세요.",
        "其他安装版本已在 KWin 中启用 Kubik。请在系统设置中关闭 Kubik 脚本和特效，然后重试。",
        "其他安裝版本已在 KWin 中啟用 Kubik。請在系統設定中關閉 Kubik 指令稿和特效，然後再試一次。",
    ),
    'script': (
        "KWin did not load the Kubik script within six seconds. Sign out, sign back in and try again.",
        "O KWin não carregou o script do Kubik em seis segundos. Encerre a sessão, entre novamente e tente outra vez.",
        "KWin nie wczytał skryptu Kubika w ciągu sześciu sekund. Wyloguj się, zaloguj ponownie i spróbuj jeszcze raz.",
        "KWin n’a pas chargé le script Kubik dans les six secondes. Déconnectez-vous, reconnectez-vous et réessayez.",
        "KWin hat das Kubik-Skript nicht innerhalb von sechs Sekunden geladen. Melden Sie sich ab und wieder an und versuchen Sie es erneut.",
        "KWin no cargó el script de Kubik en seis segundos. Cierre la sesión, vuelva a iniciarla e inténtelo de nuevo.",
        "KWin は 6 秒以内に Kubik スクリプトを読み込めませんでした。ログアウトしてから再度ログインし、もう一度お試しください。",
        "KWin이 6초 안에 Kubik 스크립트를 불러오지 못했습니다. 로그아웃한 후 다시 로그인하여 시도하세요.",
        "KWin 未能在六秒内加载 Kubik 脚本。请注销后重新登录，然后重试。",
        "KWin 未能在六秒內載入 Kubik 指令稿。請登出並重新登入，然後再試一次。",
    ),
    'effect': (
        "KWin did not load the Kubik animation effect within six seconds. Sign out, sign back in and try again.",
        "O KWin não carregou o efeito de animação do Kubik em seis segundos. Encerre a sessão, entre novamente e tente outra vez.",
        "KWin nie wczytał efektu animacji Kubika w ciągu sześciu sekund. Wyloguj się, zaloguj ponownie i spróbuj jeszcze raz.",
        "KWin n’a pas chargé l’effet d’animation Kubik dans les six secondes. Déconnectez-vous, reconnectez-vous et réessayez.",
        "KWin hat den Kubik-Animationseffekt nicht innerhalb von sechs Sekunden geladen. Melden Sie sich ab und wieder an und versuchen Sie es erneut.",
        "KWin no cargó el efecto de animación de Kubik en seis segundos. Cierre la sesión, vuelva a iniciarla e inténtelo de nuevo.",
        "KWin は 6 秒以内に Kubik のアニメーション効果を読み込めませんでした。ログアウトしてから再度ログインし、もう一度お試しください。",
        "KWin이 6초 안에 Kubik 애니메이션 효과를 불러오지 못했습니다. 로그아웃한 후 다시 로그인하여 시도하세요.",
        "KWin 未能在六秒内加载 Kubik 动画特效。请注销后重新登录，然后重试。",
        "KWin 未能在六秒內載入 Kubik 動畫特效。請登出並重新登入，然後再試一次。",
    ),
    'key': (
        "KDE did not accept the shortcut change for “{}”. Check for conflicts in System Settings under Shortcuts, then try again.",
        "O KDE não aceitou a alteração do atalho de “{}”. Verifique se há conflitos em Atalhos nas Configurações do sistema e tente novamente.",
        "KDE odrzuciło zmianę skrótu dla działania „{}”. Sprawdź konflikty w sekcji Skróty w Ustawieniach systemowych i spróbuj ponownie.",
        "KDE a refusé de modifier le raccourci de « {} ». Vérifiez les conflits dans la rubrique Raccourcis de la configuration du système, puis réessayez.",
        "KDE hat die Änderung des Kurzbefehls für „{}“ abgelehnt. Prüfen Sie in den Systemeinstellungen unter Kurzbefehle, ob es Konflikte gibt, und versuchen Sie es erneut.",
        "KDE rechazó el cambio de atajo para «{}». Revise los conflictos en Atajos de teclado en Preferencias del sistema y vuelva a intentarlo.",
        "KDE は「{}」のショートカット変更を受け付けませんでした。システム設定の「ショートカット」で競合を確認してから、もう一度お試しください。",
        "KDE에서 “{}”의 단축키 변경을 거부했습니다. 시스템 설정의 단축키에서 충돌을 확인한 후 다시 시도하세요.",
        "KDE 拒绝了对“{}”快捷键的更改。请在系统设置的“快捷键”中检查冲突，然后重试。",
        "KDE 拒絕了「{}」的快捷鍵變更。請在系統設定的「快捷鍵」中檢查衝突，然後再試一次。",
    ),
    'other': (
        "Kubik could not finish this step ({}).",
        "O Kubik não conseguiu concluir esta etapa ({}).",
        "Kubik nie mógł ukończyć tego kroku ({}).",
        "Kubik n’a pas pu terminer cette étape ({}).",
        "Kubik konnte diesen Schritt nicht abschließen ({}).",
        "Kubik no pudo completar este paso ({}).",
        "Kubik はこの操作を完了できませんでした ({})。",
        "Kubik에서 이 단계를 완료하지 못했습니다({}).",
        "Kubik 无法完成此步骤（{}）。",
        "Kubik 無法完成此步驟（{}）。",
    ),
}


def message(kind, value=''):
    for locale in GLib.get_language_names():
        code, *tags = locale.lower().split('.')[0].replace('-', '_').split('_')
        if code == 'zh':
            code = 'zh_TW' if set(tags).intersection(('hant', 'tw', 'hk', 'mo')) else 'zh_CN'
        if code in LANGUAGES:
            return MESSAGES[kind][LANGUAGES.index(code)].format(value)
    return MESSAGES[kind][0].format(value)


class SwitchError(Exception):
    pass


def explain(error):
    if isinstance(error, SwitchError):
        return str(error)
    return message('other', str(error) or type(error).__name__)


def notify(text):
    subprocess.run(['notify-send', '-u', 'critical', 'Kubik', GLib.markup_escape_text(text)])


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
    try:
        accel.setForeignShortcutKeys(identity, [(seq,) for seq in keys])
        if get(name) == keys:
            return
    except dbus.DBusException as error:
        raise SwitchError(message('key', name)) from error
    raise SwitchError(message('key', name))


def loaded():
    return bool(script.isScriptLoaded('kubik'))


def animated():
    return bool(effect.isEffectLoaded('kubikanimations'))


def wait(predicate, step):
    for _ in range(60):
        if predicate():
            return
        time.sleep(0.1)
    if step in ('script', 'effect'):
        raise SwitchError(message(step))
    raise RuntimeError(step)


def setup_undo(snapshot):
    if START.exists() or UNDO.exists():
        raise RuntimeError('kubik-session.desktop')
    # The account may next log in after apt has removed the package.
    # Like Kubik's saved uninstall script, this copy can finish the undo by itself.
    atomic(UNDO, PROGRAM.read_text())
    # Quote the argument once for Exec. GLib serializes the key file itself.
    escapes = {ord(c): chr(92) + c for c in ('"', '$', chr(96), chr(92))}
    escapes[ord('%')] = '%%'
    entry = GLib.KeyFile()
    group = 'Desktop Entry'
    entry.set_string(group, 'Type', 'Application')
    entry.set_string(group, 'OnlyShowIn', 'KDE;')
    entry.set_string(group, 'Name', 'Kubik')
    entry.set_string(group, 'Exec', '/usr/bin/python3 "' + str(UNDO).translate(escapes) + '" login')
    atomic(STATE, json.dumps(snapshot))
    atomic(START, entry.to_data()[0])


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
    if STATE.exists():
        raise RuntimeError('KWin / Kubik')
    for folder in ['kwin/scripts/kubik', 'kwin/effects/kubikanimations',
                   'plasma/plasmoids/io.github.dionatansimioni.kubik']:
        path = Path(GLib.get_user_data_dir()) / folder
        if path.exists():
            raise SwitchError(message('local', path))
    values = [read(*pair) for pair in OPTIONS]
    if loaded() or animated() or any(v.lower() not in ('false', 'unset', '0') for v in values[:2]):
        raise SwitchError(message('active'))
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
        wait(loaded, 'script')
        if not animated():
            effect.loadEffect('kubikanimations')
        wait(animated, 'effect')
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
                fcntl.flock(lock, fcntl.LOCK_EX)
                try:
                    if not PROGRAM.exists():
                        disable()
                finally:
                    fcntl.flock(lock, fcntl.LOCK_UN)
            except Exception as error:
                notify(explain(error))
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
        text = explain(error)
        if sys.argv[1] in ('login', 'watch'):
            notify(text)
        print(text, file=sys.stderr)
        sys.exit(2)
