#!/usr/bin/env python3
"""Defaults through real KConfig; capability/failure routes with the real engine.
Run in a disposable container. Kernel sleep and bus endpoints are fixtures.
"""
import importlib.machinery
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from unittest.mock import patch

pkg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
helper = pkg / 'bin/sparky-stereo-hibernate-check'
with tempfile.TemporaryDirectory() as tmp:
    w = Path(tmp)
    config = w / 'edition'
    config.mkdir()
    shutil.copy2(pkg / 'share/powerdevilrc', config / 'powerdevilrc')
    home = w / 'person'
    home.mkdir()
    os.environ.update(XDG_CONFIG_HOME=str(home), XDG_CONFIG_DIRS=str(config),
                      XDG_STATE_HOME=str(w / 'person-state'), SPARKY_STEREO_ROOT=str(w / 'engine'),
                      SPARKY_STEREO_PROBLEMS_CATALOG=str(w / 'catalog') + ':/usr/lib/systemd/catalog', LANG='C.UTF-8')
    def read(profile, key, default='absent'):
        return subprocess.check_output(['kreadconfig6', '--file', 'powerdevilrc', '--group', profile,
                                        '--group', 'SuspendAndShutdown', '--key', key, '--default', default], text=True).strip()
    for profile in ('Battery', 'LowBattery'):
        assert read(profile, 'SleepMode') == '3', (profile, read(profile, 'SleepMode'))
        assert read(profile, 'LidAction') == '1'
        assert read(profile, 'InhibitLidActionWhenExternalMonitorPresent') == 'false'
    assert read('AC', 'LidAction') == '0'
    assert all(read(profile, 'PowerButtonAction') == '8' for profile in ('AC', 'Battery', 'LowBattery'))
    assert 'HibernateDelaySec=2h' in (pkg / 'share/50-sparky-hibernate.conf').read_text()
    print('PASS edition battery/lid/external-monitor/power-button defaults and two-hour native timer')
    (home / 'powerdevilrc').write_text('[Battery][SuspendAndShutdown]\nSleepMode=1\nLidAction=0\n')
    assert read('Battery', 'SleepMode') == '1' and read('Battery', 'LidAction') == '0'
    assert read('LowBattery', 'SleepMode') == '3'
    (home / 'powerdevilrc').unlink()
    print('PASS person KConfig choices override edition values')
    subprocess.run(['sparky-stereo-problems', 'catalog', 'sparky-stereo-power-profiles',
                    str(pkg / 'problems-lang'), str(w / 'catalog'), '--subject', 'LOCAL1'], check=True)
    module = importlib.machinery.SourceFileLoader('hibernate_check', str(helper)).load_module()
    real_call = module.call
    state = dict(capability='s "yes"\n', status=0)
    def call(command):
        if command[0] == 'busctl':
            return subprocess.CompletedProcess(command, state['status'], state['capability'],
                                               'fixture bus failure' if state['status'] else '')
        if command[0] == 'journalctl':
            return subprocess.CompletedProcess(command, 0, 'Failed to put system to sleep: No space left on device\n', '')
        # systemd's merged sleep settings as `systemd-analyze cat-config --tldr systemd/sleep.conf` prints them, and
        # dpkg's answers about the file that sets AllowHibernation (row 1024)
        if command[:2] == ['systemd-analyze', 'cat-config']:
            return subprocess.CompletedProcess(command, state.get('sleep_status', 0), state.get('sleep', ''),
                                               'fixture reader failure' if state.get('sleep_status') else '')
        if command[0] == 'dpkg-query':
            out = state.get('dpkg', {}).get(tuple(command[1:]))
            return subprocess.CompletedProcess(command, 0 if out is not None else 1, out or '',
                                               '' if out is not None else 'dpkg-query: no path found')
        return real_call(command)
    read_text = Path.read_text
    def read_fixture(path, *args, **kwargs):
        if str(path) == '/sys/power/state':
            return 'freeze mem disk\n'
        if str(path) == '/proc/cmdline':
            return 'quiet\n'
        return read_text(path, *args, **kwargs)
    def records(machine=False):
        scope = '--machine' if machine else '--person'
        p = subprocess.run(['sparky-stereo-problems', 'list', scope, '--json'], text=True, capture_output=True, check=True)
        return json.loads(p.stdout)
    with patch.object(module, 'call', call), patch.object(Path, 'read_text', read_fixture):
        assert module.boot_check() == 0 and not records(True)
        state['capability'] = 's "na"\n'
        assert module.boot_check() == 0 and module.boot_check() == 0
        (problem,) = records(True)
        assert problem['message'] == 'LOCAL7'
        assert problem['repair'] == [[module.REPAIR, 'hibernate']], problem
        assert problem['data']['notify'] is False, problem
        print('PASS one repairable hibernation problem on the Problems page')
        state['capability'] = 's "challenge"\n'
        assert module.boot_check() == 0 and not records(True)
        state['status'] = 7
        assert module.boot_check() == 0
        (problem,) = records(True)
        assert problem['message'] == 'LOCAL8' and not problem['repair'], problem
        state['status'] = 0
        assert module.boot_check() == 0 and not records(True)
        print('PASS the recorded system response explains a failed capability query')
        # row 1024: the person's own systemd sleep settings forbid hibernation (the station's /etc/systemd/sleep.conf,
        # a file of 2024 that differs from systemd's), and logind answers "no": their choice, not a fault
        person = w / 'person-sleep.conf'
        person.write_text('[Sleep]\nAllowSuspend=no\nAllowHibernation=no\nAllowSuspendThenHibernate=no\nAllowHybridSleep=no\n')
        state['capability'] = 's "no"\n'
        state['sleep'] = '# %s\n[Sleep]\nAllowSuspend=no\nAllowHibernation=no\nAllowSuspendThenHibernate=no\nAllowHybridSleep=no\n' % person
        assert module.boot_check() == 0
        assert not records(True), records(True)
        assert person.read_text().count('AllowHibernation=no') == 1
        print('PASS (row 1024) AllowHibernation=no in the person\'s own sleep settings: no notice, their file untouched')
        # the same answer from logind without that setting (reason not known): the notice stays, as before
        state['sleep'] = '# /usr/lib/systemd/sleep.conf.d/50-sparky-hibernate.conf\n[Sleep]\nHibernateDelaySec=2h\n'
        assert module.boot_check() == 0
        (problem,) = records(True)
        assert problem['message'] == 'LOCAL8', problem
        print('PASS (row 1024) without the person\'s setting the notice is kept as before')
        # a later drop-in that allows it again wins over the main file (systemd-sleep.conf(5): drop-ins override it)
        state['sleep'] = ('# %s\n[Sleep]\nAllowHibernation=no\n# /etc/systemd/sleep.conf.d/90-mine.conf\n[Sleep]\n'
                          'AllowHibernation=yes\n' % person)
        assert module.boot_check() == 0 and records(True)
        print('PASS (row 1024) the last file systemd reads decides: a drop-in that allows hibernation is no opt-out')
        # a setting of the edition's own never counts as the person's: a file of an edition package, as it shipped
        ours = w / '40-edition.conf'
        ours.write_text('[Sleep]\nAllowHibernation=no\n')
        import hashlib
        digest = hashlib.md5(ours.read_bytes()).hexdigest()
        state['sleep'] = '# %s\n[Sleep]\nAllowHibernation=no\n' % ours
        state['dpkg'] = {('-S', str(ours)): 'sparky-stereo-power-profiles: %s\n' % ours,
                         ('-W', '-f', '${Maintainer}\n${Conffiles}\n', 'sparky-stereo-power-profiles'):
                             'Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\n\n',
                         ('--control-show', 'sparky-stereo-power-profiles', 'md5sums'):
                             '%s  %s\n' % (digest, str(ours).lstrip('/'))}
        assert module.boot_check() == 0 and records(True)
        print('PASS (row 1024) AllowHibernation=no shipped by an edition package is not the person\'s opt-out')
        # the same file changed by the person is theirs
        ours.write_text('[Sleep]\n# mine now\nAllowHibernation=no\n')
        assert module.boot_check() == 0 and not records(True)
        print('PASS (row 1024) an edition package\'s file the person changed is their own')
        # a reader that fails is said, never guessed
        state['sleep_status'] = 1
        try:
            module.boot_check()
            raise AssertionError('a failed reader was not said')
        except OSError as error:
            assert 'fixture reader failure' in str(error)
        state.update(sleep_status=0, sleep='', dpkg={}, capability='s "yes"\n')
        assert module.boot_check() == 0 and not records(True)
        print('PASS (row 1024) a sleep settings reader that fails stops the check with its error')
        if os.geteuid() == 0:
            for operation, action in [('suspend-then-hibernate', 'suspend-after-failed-hibernate'),
                                      ('hybrid-sleep', 'suspend-after-failed-hybrid-sleep')]:
                os.environ['SYSTEMD_SLEEP_ACTION'] = action
                assert module.sleep_hook('pre', operation) == 1 and records(True)
                assert 'No space left on device' in json.dumps(records(True))
                os.environ['SYSTEMD_SLEEP_ACTION'] = 'suspend'
                assert module.sleep_hook('post', operation) == 0 and records(True)
                os.environ['SYSTEMD_SLEEP_ACTION'] = 'hibernate' if operation == 'suspend-then-hibernate' else operation
                assert module.sleep_hook('post', operation) == 0 and not records(True)
            print('PASS failed hibernate/hybrid phases kept before re-suspend; intermediate wake does not clear them')
        else:
            print('Machine-store hook cases require the companion root fixture run.')
