#!/usr/bin/env python3
"""Exercise native KDE console handoff and compare the capability policy."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import shlex
from concurrent.futures import ThreadPoolExecutor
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
    changed = case in ('changed-password', 'own-password')
    if changed:
        original = bench.vm.joinpath('guest-login').read_text().strip()
        alternate = secrets.token_hex(12)
        if case == 'own-password':
            set_login_password(bench, alternate)
        route.console(bench, label + '-seed', password=alternate if case == 'own-password' else original)
        handoff = bench.send(label + '-seed-native', f'bash {TEST}/measure-native-engine.sh handoff',
                             35, allow_failure=True)
        seed = route.request(bench, label + '-seed')
        if handoff.returncode or seed.returncode or 'Exe=/usr/bin/ksecretd' not in seed.stdout:
            return 'not run, native KDE store could not be seeded', label + '-seed.txt; ' + label + '-seed-native.txt'
        bench.app(label + '-end-seed', 'relogin')
        password = original if case == 'own-password' else alternate
        set_login_password(bench, password)
        route.console(bench, label, password=password)
        find_session = 'ssh_session=\n'
    elif case == 'ssh':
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


def graphical_request(bench, label):
    name = label + '-request.png'
    with ThreadPoolExecutor(max_workers=1) as workers:
        pending = workers.submit(route.request, bench, label)
        try:
            return pending.result(timeout=8)
        except TimeoutError:
            sock = bench.vm / (bench.active + '.qmp.sock')
            route.session.qmp_session(sock, [('screendump', {'filename': '/bench/' + name, 'format': 'png'})])
            frame = bench.vm / name
            if frame.is_file():
                frame.replace(bench.output / name)
        return pending.result()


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
        if case == 'live':
            bench.send(label + '-pristine', '''
test ! -d /home/pimrig/.local/share/keyrings
test ! -d /home/pimrig/.local/share/kwalletd
printf '%s\n' 'Reconstructed live autologin: disposable clean home, Plasma Wayland, no PAM login password.'
''')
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
    if case in ('autologin', 'live', 'changed-password', 'own-password'):
        result = graphical_request(bench, label)
    else:
        result = route.request(bench, label, ssh=ssh)
    if case == 'sddm':
        route.wait_desktop(bench, label + '-desktop')
        bench.send(label + '-clock', 'cat /run/pim66-login-clock')
    app = route.applications(bench, label, ssh=ssh)
    return route.text_report(bench, label, result, app)


def carry_from_console(bench, digest):
    bench.boot('carry-after-console')
    route.configure(bench, digest, 'carry-after-console')
    route.sign_in(bench, 'wallet-before-console')
    route.wait_desktop(bench, 'wallet-before-console-desktop')
    first = route.request(bench, 'wallet-before-console')
    if first.returncode or 'Exe=/usr/bin/ksecretd' not in first.stdout:
        return 'first KDE Wallet write failed', 'wallet-before-console.txt'
    bench.app('leave-wallet-before-console', 'relogin')
    route.console(bench, 'console-after-wallet')
    bench.send('wallet-only-from-console', f"""
source {TEST}/guest-session.sh
code=0
client timeout 12s secret-tool lookup sparky-test-suite wallet-login sparky-test-case wallet-before-console >/run/pim66-wallet-only || code=$?
test "$code" -eq 1
test ! -s /run/pim66-wallet-only
owner "$public" /usr/bin/gnome-keyring-daemon
printf '%s\n' 'wallet-only lookup exit 1 and no secret'
""", 30)
    stored = route.request(bench, 'text-item-for-carry')
    if stored.returncode or 'Exe=/usr/bin/gnome-keyring-daemon' not in stored.stdout:
        return 'console write failed', 'text-item-for-carry.txt'
    before = f"source {TEST}/guest-session.sh; original_digests"
    bench.send('text-keyring-before-carry', before)
    bench.app('leave-text-session', 'relogin')
    route.sign_in(bench, 'graphical-carry-of-text-item')
    route.wait_desktop(bench, 'graphical-carry-of-text-item-desktop')
    carried = bench.send('text-item-carry-record', f"""
source {TEST}/guest-session.sh
for tick in $(seq 60); do
    if test -s /home/pimrig/.local/state/sparky-stereo-wallet-session/carried; then break; fi
    sleep 1
done
test -s /home/pimrig/.local/state/sparky-stereo-wallet-session/carried
journalctl -b -o cat --no-pager | grep -F 'Sparky Wallet carry verified 1 new items.'
""", 75, allow_failure=True)
    bench.send('text-keyring-after-carry', before)
    bench.app('leave-graphical-carry', 'relogin')
    route.sign_in(bench, 'reopen-after-text-carry')
    route.wait_desktop(bench, 'reopen-after-text-carry-desktop')
    reuse = bench.send('reuse-text-item-from-kde', f"""
source {TEST}/guest-session.sh
owner "$public" /usr/bin/ksecretd
for item in wallet-before-console text-item-for-carry; do
    value=$(client timeout 12s secret-tool lookup sparky-test-suite wallet-login sparky-test-case "$item")
    test "$value" = pim66-ephemeral-credential
done
test "$(journalctl -b -o cat --no-pager | grep -Fc 'Sparky Wallet carry verified 1 new items.')" -eq 1
original_digests
echo 'both values match, one copy'
""", 50, allow_failure=True)
    old = (bench.output / 'text-keyring-before-carry.txt').read_text()
    new = (bench.output / 'text-keyring-after-carry.txt').read_text()
    digests = lambda text: sorted(re.findall(r'[0-9a-f]{64}  [^\n]+', text))
    passed = not carried.returncode and not reuse.returncode and bool(digests(old)) and digests(old) == digests(new)
    return ('carried once and reused' if passed else 'carry or reuse failed',
            'wallet-only-from-console.txt; text-item-carry-record.txt; reuse-text-item-from-kde.txt')


def timing(bench, side, digest):
    bench.boot(side + '-timing')
    route.configure(bench, digest, side + '-timing')
    result = []
    for index in range(1, 11):
        label = f'{side}-timing-{index}'
        if index > 1:
            bench.app(label + '-previous-logout', 'relogin')
        route.sign_in(bench, label)
        route.wait_desktop(bench, label + '-desktop')
        clock = bench.send(label + '-clock', 'cat /run/pim66-login-clock', allow_failure=True)
        entry = (bench.output / (label + '-greeter.txt')).read_text()
        times = dict((key, int(value)) for key, value in re.findall(
            r'([a-z_]+_ms)=(\d+)', entry + '\n' + clock.stdout))
        start = times.get('login_submit_ms')
        bus = times.get('bus_socket_ready_ms')
        desktop = times.get('desktop_usable_ms')
        if start is None or bus is None or desktop is None:
            result.append((index, 'not run', 'not run'))
        else:
            result.append((index, bus - start, desktop - start))
    path = bench.output / (side + '-timing.tsv')
    path.write_text('sample\tbus_ms\tdesktop_ms\n' + ''.join(
        f'{index}\t{bus}\t{desktop}\n' for index, bus, desktop in result))
    count = sum(bus != 'not run' for _, bus, _ in result)
    return f'{count} of 10 timing samples', path.name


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
        label = bench.active
        bench.stop()
        if label is not None:
            (bench.vm / (label + '.qcow2')).unlink(missing_ok=True)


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
    for case in ('console', 'ssh', 'missing-socket', 'changed-password', 'own-password'):
        result = checked_case(bench, measure_engine, case, legacy_hash)
        record(bench, 'engine ' + case, ('earlier static console', '-'), result, started)
    candidate_hash = publish(args.candidate)
    all_passed = True
    for side, digest in (('published', None), ('candidate', candidate_hash)):
        for case in CASES:
            result = checked_case(bench, ordinary_case, side, digest, case)
            record(bench, side + ' ' + case, ('', '-'), result, started)
            all_passed &= result[0].startswith('credential pass') and result[0].endswith('VLC pass')
    for side, digest in (('published', None), ('candidate', candidate_hash)):
        result = checked_case(bench, timing, side, digest)
        record(bench, side + ' 10 login timings', ('', '-'), result, started)
        all_passed &= result[0] == '10 of 10 timing samples'
    carry = checked_case(bench, carry_from_console, candidate_hash)
    record(bench, 'text item carried to KDE Wallet', ('', '-'), carry, started)
    return 0 if all_passed and carry[0] == 'carried once and reused' else 1


if __name__ == '__main__':
    raise SystemExit(main())
