#!/usr/bin/env python3
"""Exercise native KDE console handoff and compare the capability policy."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import shlex
from importlib.util import module_from_spec, spec_from_file_location

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location('static_route', HERE / 'run-static-route.py')
route = module_from_spec(spec)
spec.loader.exec_module(route)
TEST = route.TEST_DIR
FIXTURE = route.session.FIXTURE
CASES = ('sddm', 'autologin', 'live', 'console-plasma', 'console', 'ssh',
         'ssh-over-plasma', 'second-login', 'screen-unlock', 'changed-password',
         'own-password', 'linger')


def publish(archive):
    route.command('docker', 'cp', str(archive), FIXTURE + ':/run/pim66-public/wallet-session.deb')
    return hashlib.sha256(archive.read_bytes()).hexdigest()


def measure_engine(bench, case, digest):
    label = 'engine-' + case
    bench.boot(label)
    route.configure(bench, digest, label)
    profile = 'sshd' if case == 'ssh' else 'login'
    bench.send(label + '-profile', f'bash {TEST}/measure-native-engine.sh setup {profile}' +
               (' missing' if case == 'missing-socket' else ''))
    if case == 'ssh':
        bench.send(label + '-stop-sddm', 'systemctl stop sddm.service', 55)
        if route.setup_ssh(bench, label + '-ssh-setup').returncode:
            raise RuntimeError('OpenSSH fixture did not start')
        bench.send(label + '-login', f"""
source {TEST}/guest-session.sh
{route.SSH_COMMAND} sleep 160 </dev/null >/run/pim66-ssh-session.log 2>&1 &
""")
        find_session = """ssh_session=''
for tick in $(seq 40); do
    ssh_session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" {print $1; exit}')
    if test -n "$ssh_session"; then break; fi
    sleep .25
done
test -n "$ssh_session"
"""
    else:
        route.console(bench, label)
        find_session = 'ssh_session=\n'
    handoff = bench.send(label + '-native', find_session +
                         f'bash {TEST}/measure-native-engine.sh handoff "$ssh_session"',
                         35, allow_failure=True)
    result = route.request(bench, label, ssh=case == 'ssh')
    app = route.applications(bench, label, ssh=case == 'ssh')
    answer, files = route.text_report(bench, label, result, app)
    return answer + f', native handoff exit {handoff.returncode}', files + '; ' + label + '-native.txt'


def set_login_password(bench, value):
    if not re.fullmatch(r'[0-9a-f]{24}', value):
        raise ValueError('Invalid synthetic fixture password')
    bench.send(None, f"""
set -eu
hash=$(printf '%s' {shlex.quote(value)} | openssl passwd -6 -stdin)
usermod -p "$hash" pimrig
umask 077
printf '%s\n' {shlex.quote(value)} > /run/pim66-guest-login
""")


def case_with_password(bench, label, private_wallet):
    initial = bench.vm.joinpath('guest-login').read_text().strip()
    alternate = secrets.token_hex(12)
    if private_wallet:
        set_login_password(bench, alternate)
    route.sign_in(bench, label + '-seed')
    if route.wait_desktop(bench, label + '-seed-desktop').returncode:
        raise RuntimeError('The first desktop did not open')
    seed = route.request(bench, label + '-seed')
    if seed.returncode:
        raise RuntimeError('The first login did not seed a native store')
    bench.app(label + '-end-seed', 'relogin')
    set_login_password(bench, initial if private_wallet else alternate)
    route.sign_in(bench, label)


def ordinary_case(bench, side, digest, case):
    label = f'{side}-{case}'
    bench.boot(label)
    route.configure(bench, digest, label)
    if case in ('console', 'console-plasma'):
        route.console(bench, label)
        if case == 'console-plasma':
            bench.qmp_keys([*'startplasma', 'minus', *'wayland', 'ret'])
            if route.wait_desktop(bench, label + '-desktop').returncode:
                raise RuntimeError('Plasma did not start after a text login')
    elif case in ('ssh', 'linger'):
        bench.send(label + '-stop-sddm', 'systemctl stop sddm.service', 55)
        if case == 'linger':
            route.prepare_linger(bench, label)
        elif route.setup_ssh(bench, label + '-ssh-setup').returncode:
            raise RuntimeError('OpenSSH fixture did not start')
    elif case in ('autologin', 'live'):
        route.prepare_autologin(bench, label)
        if route.wait_desktop(bench, label + '-desktop').returncode:
            raise RuntimeError('The automatic session did not open')
    else:
        if case == 'ssh-over-plasma' and route.setup_ssh(bench, label + '-ssh-setup').returncode:
            raise RuntimeError('OpenSSH fixture did not start')
        if case in ('changed-password', 'own-password'):
            case_with_password(bench, label, private_wallet=case == 'own-password')
        else:
            route.sign_in(bench, label)
        if case != 'sddm' and route.wait_desktop(bench, label + '-desktop').returncode:
            raise RuntimeError('Plasma did not register the shell')
        if case == 'second-login':
            route.console(bench, label, keep_desktop=True)
        elif case == 'screen-unlock':
            route.unlock(bench, label)

    ssh = case in ('ssh', 'ssh-over-plasma')
    result = route.request(bench, label, ssh=ssh)
    if case == 'sddm':
        route.wait_desktop(bench, label + '-desktop')
        bench.send(label + '-clock', 'cat /run/pim66-login-clock')
    app = route.applications(bench, label, ssh=ssh)
    return route.text_report(bench, label, result, app)


def record(bench, name, red, green, started):
    bench.mark(name, red[0], green[0], red[1] + '; ' + green[1])
    bench.report(started)
    print(name, '|', red[0], '|', green[0], flush=True)


def checked_case(bench, function, *args):
    try:
        return function(bench, *args)
    except (OSError, RuntimeError) as error:
        return f'not run, {error}', '-'
    finally:
        bench.stop()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('work', type=Path)
    parser.add_argument('legacy', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--candidate', type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir()
    bench = route.Bench(args.work, args.output)
    started = route.now(), os.getloadavg()
    bench.check_network()
    route.session.publish_inputs(bench, args.legacy)
    legacy_hash = publish(args.legacy)
    for case in ('console', 'ssh', 'missing-socket'):
        result = checked_case(bench, measure_engine, case, legacy_hash)
        record(bench, 'engine ' + case, ('earlier static console', '-'), result, started)
    candidate_hash = publish(args.candidate)
    all_passed = True
    for side, digest in (('published', None), ('candidate', candidate_hash)):
        for case in CASES:
            if case == 'live':
                result = ('not run, the Plasma Login Manager live fixture was unavailable', '-')
            else:
                result = checked_case(bench, ordinary_case, side, digest, case)
            record(bench, side + ' ' + case, ('', '-'), result, started)
            all_passed &= result[0].startswith('credential pass') and result[0].endswith('VLC pass')
    return 0 if all_passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
