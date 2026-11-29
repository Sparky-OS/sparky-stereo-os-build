#!/usr/bin/env python3
"""Exercise native KDE console handoff and compare the capability policy."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import shlex
from statistics import median
import time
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
TEXT_CASES = ('console-plasma', 'console', 'ssh')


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
                             65, allow_failure=True)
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
date -u +ssh_submit_ms=%s%3N
{route.SSH_COMMAND} 'date -u +ssh_session_open_ms=%s%3N; sleep 160' </dev/null >/run/pim66-ssh-session.log 2>&1 &
""")
        find_session = """ssh_session=''
for tick in $(seq 40); do
    ssh_session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" {print $1; exit}')
    if test -n "$ssh_session" && grep -q '^ssh_session_open_ms=' /run/pim66-ssh-session.log; then break; fi
    sleep .25
done
test -n "$ssh_session"
grep '^ssh_session_open_ms=' /run/pim66-ssh-session.log
"""
    else:
        route.console(bench, label)
        find_session = 'ssh_session=\n'
    handoff = bench.send(label + '-native', find_session +
                         f'bash {TEST}/measure-native-engine.sh handoff "$ssh_session"',
                         65, allow_failure=True)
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
    bench.send(label + '-save-seed', 'sleep 6')
    bench.app(label + '-end-seed', 'relogin')
    set_login_password(bench, initial if private_wallet else alternate)
    route.sign_in(bench, label)
    return alternate if private_wallet else initial


def graphical_request(bench, label, store_limit=19):
    with ThreadPoolExecutor(max_workers=1) as workers:
        pending = workers.submit(route.request, bench, label, False, store_limit)
        for second, delay in ((8, 8), (14, 6), (20, 6)):
            try:
                return pending.result(timeout=delay)
            except TimeoutError:
                name = f'{label}-request-{second}s.png'
                sock = bench.vm / (bench.active + '.qmp.sock')
                route.session.qmp_session(sock, [
                    ('screendump', {'filename': '/bench/' + name, 'format': 'png'}),
                ])
                frame = bench.vm / name
                if frame.is_file():
                    frame.replace(bench.output / name)
        return pending.result()


def wallet_prompt_visible(text):
    words = re.findall(r'[a-z]+', text.lower())
    return 'kde wallet service' in ' '.join(words) and {'kdewallet', 'password'} <= set(words)


def capture_wallet_prompt(bench, label):
    """Keep the exact photographed frame whose text identifies the protected wallet."""
    deadline = time.monotonic() + 30
    name = label + '-native-prompt.png'
    while True:
        frame, result = bench.read_greeter_frame(name)
        text = result.stdout.decode('utf-8', errors='replace')
        if result.returncode == 0 and wallet_prompt_visible(text):
            (bench.output / (label + '-prompt-text.txt')).write_text(text)
            frame.replace(bench.output / name)
            return
        if time.monotonic() >= deadline:
            (bench.output / (label + '-unconfirmed-text.txt')).write_bytes(result.stdout + result.stderr)
            frame.replace(bench.output / (label + '-unconfirmed-frame.png'))
            raise RuntimeError('The protected KDE Wallet prompt was not readable in the captured frame')
        frame.unlink()
        time.sleep(1)


def answer_native_prompt(bench, label, password):
    bench.send(label + '-watch', f'''
set -euo pipefail
source {TEST}/guest-session.sh
script={TEST}/wallet-window.js
test -s "$script"
client python3 -IB {TEST}/wallet-prompt-watch.py {label} >/run/pim66-native-wallet-mapping 2>&1 </dev/null &
for tick in $(seq 45); do
    if client busctl --user status org.sparkyos.Pim66Prompt >/dev/null 2>&1; then break; fi
    sleep .2
done
client busctl --user status org.sparkyos.Pim66Prompt >/dev/null
id=$(client busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss "$script" pim66-wallet-watch | awk '{{print $2}}')
test "$id" -ge 0
client busctl --user call org.kde.KWin "/Scripting/Script$id" org.kde.kwin.Script run ||
    client busctl --user call org.kde.KWin "/$id" org.kde.kwin.Script run
''', 45)
    marker = f'GET /pim66-prompt-{label} '
    with ThreadPoolExecutor(max_workers=1) as workers:
        pending = workers.submit(route.request, bench, label, False, 90, True)
        while not pending.done():
            transfer = bench.fixture / 'transfer.log'
            if transfer.is_file() and marker in transfer.read_text(errors='replace'):
                # KWin can map the window before the virtual display paints it.
                capture_wallet_prompt(bench, label)
                bench.qmp_keys([*password, 'ret'])
                break
            time.sleep(.12)
        result = pending.result()
    mapping = bench.send(label + '-prompt-mapping', f'''
cat /run/pim66-native-wallet-mapping
source {TEST}/guest-session.sh
client busctl --user call org.kde.KWin /KWin org.kde.KWin supportInformation
''', allow_failure=True)
    prompt = re.search(r'^native_prompt_mapped_ms=(\d+)$', mapping.stdout, re.M)
    start = re.search(r'^store_begin_ms=(\d+)$', result.stdout, re.M)
    if prompt and start and int(prompt[1]) >= int(start[1]):
        mapped_ms = int(prompt[1])
        start_ms = int(start[1])
        (bench.output / (label + '-prompt.txt')).write_text(f'prompt_ms={mapped_ms - start_ms}\n')
        events = {}
        for line in result.stdout.splitlines():
            fields = line.split('\t')
            if len(fields) == 8 and fields[-1] in ('Prompt', 'Completed'):
                events.setdefault(fields[-1], int(float(fields[1]) * 1000))
        duration = re.search(r'^store_exit=0 store_ms=(\d+)$', result.stdout, re.M)
        if duration and {'Prompt', 'Completed'} <= events.keys():
            phases = (events['Prompt'] - start_ms, mapped_ms - events['Prompt'],
                      events['Completed'] - mapped_ms, start_ms + int(duration[1]) - events['Completed'])
            if all(ms >= 0 for ms in phases):
                (bench.output / (label + '-prompt-phases.tsv')).write_text(
                    'store_to_prompt_ms\tprompt_to_map_ms\tmap_to_completed_ms\tcompleted_to_store_exit_ms\n'
                    + '\t'.join(map(str, phases)) + '\n')
    return result


def ordinary_case(bench, side, digest, case):
    label = f'{side}-{case}'
    bench.boot(label)
    if case == 'screen-unlock':
        bench.send(label + '-lock-renderer', '''
# Match the greeter's native software-rendering route on the emulated output.
install -d /etc/environment.d
printf '%s\n' 'QT_QUICK_BACKEND=software' >/etc/environment.d/96-pim66-lock-quick.conf
''')
    route.configure(bench, digest, label)
    password = None
    if case in ('console', 'console-plasma'):
        route.console(bench, label)
        if case == 'console-plasma':
            bench.admit('start-plasma', label)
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
printf '%s boot=live nopersistence\n' "$(cat /proc/cmdline)" >/run/pim66-live-cmdline
mount --bind /run/pim66-live-cmdline /proc/cmdline
grep -qw boot=live /proc/cmdline
mkdir -p /run/live/medium
printf '%s\n' 'Reconstructed live autologin: disposable clean home, Plasma Wayland, no PAM login password.'
''')
        else:
            route.sign_in(bench, label + '-seed')
            if route.wait_desktop(bench, label + '-seed-desktop').returncode:
                raise RuntimeError('The first desktop did not open')
            if route.request(bench, label + '-seed').returncode:
                raise RuntimeError('The automatically logged-in account could not seed a protected store')
            bench.send(label + '-save-seed', 'sleep 6')
            bench.app(label + '-end-seed', 'relogin')
            password = bench.vm.joinpath('guest-login').read_text().strip()
        route.prepare_autologin(bench, label)
        if route.wait_desktop(bench, label + '-desktop').returncode:
            raise RuntimeError('The automatic session did not open')
    else:
        if case == 'ssh-over-plasma' and route.setup_ssh(bench, label + '-ssh-setup').returncode:
            raise RuntimeError('OpenSSH fixture did not start')
        if case in ('changed-password', 'own-password'):
            password = case_with_password(bench, label, private_wallet=case == 'own-password')
        else:
            route.sign_in(bench, label)
        if route.wait_desktop(bench, label + '-desktop').returncode:
            raise RuntimeError('Plasma did not register the shell')
        if case == 'second-login':
            route.console(bench, label, keep_desktop=True)
        elif case == 'screen-unlock':
            route.unlock(bench, label)

    ssh = case in ('ssh', 'ssh-over-plasma')
    if side == 'successor' and password is not None:
        result = answer_native_prompt(bench, label, password)
    elif case in ('autologin', 'live', 'changed-password', 'own-password'):
        store_limit = 30 if side == 'successor' and case == 'live' else 19
        result = graphical_request(bench, label, store_limit)
    else:
        result = route.request(bench, label, ssh=ssh)
    if case == 'sddm':
        bench.send(label + '-clock', 'cat /run/pim66-login-clock')
    if side == 'successor' and case == 'linger':
        bench.send(label + '-problem', f'''
source {TEST}/guest-session.sh
journalctl -b -o cat --no-pager | grep -F 'Sparky Wallet activate failed: no-login-session'
client python3 -IB - <<'PIM66_PROBLEM'
from sparky_stereo_problems import list
matches = [problem for problem in list('sparky-stereo-wallet-session') if problem['message'] == 'LOCAL7']
assert len(matches) == 1
print('The Problems engine stored the no-login-session reason.')
PIM66_PROBLEM
''', 25, allow_failure=True)
    app = route.applications(bench, label, ssh=ssh)
    return route.text_report(bench, label, result, app)


def carry_from_console(bench, digest):
    bench.boot('carry-after-console')
    route.configure(bench, digest, 'carry-after-console')
    route.sign_in(bench, 'wallet-before-console')
    route.wait_desktop(bench, 'wallet-before-console-desktop')
    bench.send('wallet-seed-start', 'date -u +%s%N > /run/pim66-wallet-seed-start')
    first = route.request(bench, 'wallet-before-console')
    if first.returncode or 'Exe=/usr/bin/ksecretd' not in first.stdout:
        return 'first KDE Wallet write failed', 'wallet-before-console.txt'
    bench.send('wallet-seed-saved', '''
python3 -IB - <<'PIM66_SAVE'
from pathlib import Path
import time

wallet = Path('/home/pimrig/.local/share/kwalletd/kdewallet.kwl')
started = int(Path('/run/pim66-wallet-seed-start').read_text())
# The native daemon debounces its file sync for five seconds.
earliest = time.monotonic() + 6
deadline = earliest + 20
while time.monotonic() < deadline:
    if time.monotonic() >= earliest and wallet.is_file() and wallet.stat().st_ctime_ns >= started:
        print('The native wallet file was saved after the seed started.')
        break
    time.sleep(0.2)
else:
    raise SystemExit('The native wallet save was not observed.')
PIM66_SAVE
''', 35)
    bench.app('leave-seeded-wallet', 'relogin')
    route.sign_in(bench, 'reopen-wallet-seed')
    route.wait_desktop(bench, 'reopen-wallet-seed-desktop')
    bench.send('wallet-seed-after-reopen', f'''
source {TEST}/guest-session.sh
value=$(client timeout 12s secret-tool lookup sparky-test-suite wallet-login sparky-test-case wallet-before-console)
test "$value" = pim66-ephemeral-credential-wallet-before-console
owner "$public" /usr/bin/ksecretd
echo 'The original KDE-only item survived a new graphical login.'
''', 25)

    records = []
    digests = lambda text: sorted(re.findall(r'[0-9a-f]{64}  [^\n]+', text))
    for index in (1, 2):
        bench.app(f'leave-wallet-{index}', 'relogin')
        route.console(bench, f'console-after-wallet-{index}')
        bench.send(f'wallet-only-from-console-{index}', f"""
source {TEST}/guest-session.sh
{route.LOCAL_BUS_WAIT}
code=0
client timeout 12s secret-tool lookup sparky-test-suite wallet-login sparky-test-case wallet-before-console \
    >/run/pim66-wallet-only 2>/run/pim66-wallet-only-error || code=$?
printf 'wallet-only lookup exit=%s\n' "$code"
cat /run/pim66-wallet-only-error
test "$code" -eq 1
test ! -s /run/pim66-wallet-only
test ! -s /run/pim66-wallet-only-error
owner "$public" /usr/bin/gnome-keyring-daemon
printf '%s\n' 'wallet-only lookup exit 1 and no secret'
""", 45)
        stored = route.request(bench, f'text-item-{index}')
        if stored.returncode or 'Exe=/usr/bin/gnome-keyring-daemon' not in stored.stdout:
            return 'console write failed', f'text-item-{index}.txt'
        source_digests = f"source {TEST}/guest-session.sh; original_digests"
        before = bench.send(f'text-keyring-before-carry-{index}', source_digests)
        bench.app(f'leave-text-session-{index}', 'relogin')
        route.sign_in(bench, f'graphical-carry-of-text-item-{index}')
        route.wait_desktop(bench, f'graphical-carry-of-text-item-{index}-desktop')
        carried = bench.send(f'text-item-carry-record-{index}', f"""
set -eu
for tick in $(seq 60); do
    count=$(journalctl -b -o cat --no-pager | grep -Fc 'Sparky Wallet carry verified 1 new items.' || :)
    if test "$count" -eq {index}; then break; fi
    sleep 1
done
test "$count" -eq {index}
grep -Ex '[0-9a-f]{{64}}' /home/pimrig/.local/state/sparky-stereo-wallet-session/carried
""", 75, allow_failure=True)
        after = bench.send(f'text-keyring-after-carry-{index}', source_digests)
        fingerprint = re.findall(r'^([0-9a-f]{64})$', carried.stdout, re.M)
        if (carried.returncode or len(fingerprint) != 1 or not digests(before.stdout)
                or digests(before.stdout) != digests(after.stdout)
                or fingerprint[0] in records):
            return 'carry or fingerprint control failed', f'text-item-carry-record-{index}.txt'
        records.append(fingerprint[0])

    bench.app('leave-last-graphical-carry', 'relogin')
    route.sign_in(bench, 'reopen-after-text-carry')
    route.wait_desktop(bench, 'reopen-after-text-carry-desktop')
    reuse = bench.send('reuse-text-items-from-kde', f"""
source {TEST}/guest-session.sh
owner "$public" /usr/bin/ksecretd
sha256sum {TEST}/measure-route.sh
lookup_failed=0
for item in wallet-before-console text-item-1 text-item-2; do
    code=0
    value=$(client timeout 12s secret-tool lookup sparky-test-suite wallet-login sparky-test-case "$item") || code=$?
    match=no
    if test "$code" -eq 0 && test "$value" = "pim66-ephemeral-credential-$item"; then
        match=yes
    else
        lookup_failed=1
    fi
    printf 'case=%s lookup_exit=%s match=%s\n' "$item" "$code" "$match"
done
count=$(journalctl -b -o cat --no-pager | grep -Fc 'Sparky Wallet carry verified 1 new items.' || :)
printf 'new_item_carry_count=%s\n' "$count"
client python3 -IB - <<'PIM66_UNIQUE'
import dbus
bus = dbus.SessionBus()
for name in ('wallet-before-console', 'text-item-1', 'text-item-2'):
    attributes = dict(zip(('sparky-test-suite', 'sparky-test-case'), ('wallet-login', name)))
    unlocked, locked = bus.call_blocking(
        'org.freedesktop.secrets', '/org/freedesktop/secrets',
        'org.freedesktop.Secret.Service', 'SearchItems', 'a{{ss}}', (attributes,), timeout=6)
    print(f'case={{name}} unlocked_matches={{len(unlocked)}} locked_matches={{len(locked)}}')
    assert len(unlocked) == 1 and not locked
PIM66_UNIQUE
test "$lookup_failed" -eq 0
test "$count" -eq 2
printf '%s\n' 'three distinct items match their saved values, each occurs once'
""", 65, allow_failure=True)
    return ('carried once and reused' if reuse.returncode == 0 else 'reuse failed',
            'wallet-seed-after-reopen.txt; wallet-only-from-console-2.txt; text-item-carry-record-1.txt; '
            'text-item-carry-record-2.txt; reuse-text-items-from-kde.txt')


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
        if start is None or bus is None or desktop is None or not start <= bus <= desktop:
            result.append((index, 'not run', 'not run'))
        else:
            result.append((index, bus - start, desktop - start))
    path = bench.output / (side + '-timing.tsv')
    path.write_text('sample\tbus_ms\tdesktop_ms\n' + ''.join(
        f'{index}\t{bus}\t{desktop}\n' for index, bus, desktop in result))
    count = sum(bus != 'not run' for _, bus, _ in result)
    return f'{count} of 10 timing samples', path.name


def timing_sample(bench, label, digest):
    bench.boot(label)
    route.configure(bench, digest, label)
    stamp, load = route.sign_in(bench, label)
    desktop = route.wait_desktop(bench, label + '-desktop')
    clock = bench.send(label + '-clock', 'cat /run/pim66-login-clock', allow_failure=True)
    greeter = (bench.output / (label + '-greeter.txt')).read_text()
    clocks = dict((key, int(value)) for key, value in re.findall(
        r'([a-z_]+_ms)=(\d+)', greeter + '\n' + desktop.stdout + '\n' + clock.stdout))
    start = clocks.get('login_submit_ms')
    bus = clocks.get('bus_socket_ready_ms')
    ready = clocks.get('desktop_usable_ms')
    if desktop.returncode or start is None or bus is None or ready is None or not start <= bus <= ready:
        return stamp, load, 'not run', 'not run', 'not run'
    credential = route.request(bench, label + '-first-request')
    first_store = re.search(r'^store_exit=0 store_ms=(\d+)$', credential.stdout, re.M)
    bench.send(label + '-wallet-startup', f'''
source {TEST}/guest-session.sh
client systemctl --user show dbus.socket sparky-wallet-carry.service sparky-wallet-activate.service \
    -p Id -p Wants -p ActiveEnterTimestampMonotonic -p ExecMainStartTimestampMonotonic -p ExecMainExitTimestampMonotonic || :
journalctl -b _UID="$uid" -o short-unix --no-pager --grep='Sparky Wallet|sparky-wallet-(carry|activate)'
''', 35, allow_failure=True)
    store_ms = int(first_store[1]) if not credential.returncode and first_store else 'not run'
    return stamp, load, bus - start, ready - start, store_ms


def paired_timing(bench, candidate, started):
    path = bench.output / 'timing-pairs.tsv'
    path.write_text('pair\tside\tstart_utc\thost_load\tbus_ms\tdesktop_ms\tfirst_store_ms\n')
    passed = True
    differences = []
    for index in range(1, 11):
        results = {}
        for side, digest in (('published', None), ('successor', candidate)):
            label = f'pair-{index:02d}-{side}'
            try:
                sample = timing_sample(bench, label, digest)
            except (OSError, RuntimeError) as error:
                (bench.output / (label + '-error.txt')).write_text(str(error) + '\n')
                sample = (route.now(), '-', 'not run', 'not run', 'not run')
            finally:
                bench.discard()
            with path.open('a') as stream:
                print(index, side, *sample, sep='\t', file=stream)
                stream.flush()
                os.fsync(stream.fileno())
            results[side] = sample[2:]
        red, green = results['published'], results['successor']
        valid = all(isinstance(sample, int) for sample in (*red, *green))
        passed &= valid
        if valid:
            differences.append((index, *(new - old for old, new in zip(red, green))))
        record(bench, f'paired login {index:02d}',
               (f'bus {red[0]} ms, desktop {red[1]} ms, first store {red[2]} ms', path.name),
               (f'bus {green[0]} ms, desktop {green[1]} ms, first store {green[2]} ms', path.name), started)
    with (bench.output / 'timing-differences.tsv').open('w') as stream:
        print('pair\tbus_delta_ms\tdesktop_delta_ms\tfirst_store_delta_ms', file=stream)
        for sample in differences:
            print(*sample, sep='\t', file=stream)
    if differences:
        _, bus, desktop, first_store = zip(*differences)
        with (bench.output / 'timing-spread.tsv').open('w') as stream:
            print('measure\tpairs\tmedian_ms\tmin_ms\tmax_ms', file=stream)
            for name, values in [('bus', bus), ('desktop', desktop), ('first_store', first_store)]:
                print(name, len(values), median(values), min(values), max(values), sep='\t', file=stream)
    return passed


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
        bench.discard()


def expect_login(bench, side, case, result):
    summary, _ = result
    if side != 'successor':
        if case in ('autologin', 'live', 'changed-password', 'own-password', 'linger'):
            return summary.startswith('credential fail,')
        # The earlier text route can miss the entire request budget. That
        # observed regression is red only when the real store reached GNOME.
        if (side == 'predecessor' and case in TEXT_CASES
                and summary.startswith('credential fail, gnome-keyring-daemon,')):
            receipt = bench.output / f'{side}-{case}.txt'
            if not receipt.is_file():
                return False
            text = receipt.read_text()
            return (re.search(r'^store_exit=124 store_ms=\d+$', text, re.M) is not None and
                    re.search(r'^lookup_exit=[1-9]\d* lookup_ms=\d+ match=no$', text, re.M) is not None)
        return summary.startswith('credential pass,') and summary.endswith('VLC pass')
    label = f'{side}-{case}'
    if case == 'linger':
        receipt = bench.output / (label + '-problem.txt')
        store = re.search(r'store (\d+) ms', summary)
        return (summary.startswith('credential fail, unowned,') and store is not None and int(store[1]) < 2000
                and receipt.is_file() and 'The Problems engine stored the no-login-session reason.' in receipt.read_text())
    if case in ('autologin', 'changed-password', 'own-password'):
        receipt = bench.output / (label + '-prompt.txt')
        text = bench.output / (label + '-prompt-text.txt')
        frame = bench.output / (label + '-native-prompt.png')
        phases = bench.output / (label + '-prompt-phases.tsv')
        if not all(path.is_file() for path in (receipt, text, frame, phases)):
            return False
        observed = re.search(r'prompt_ms=(\d+)', receipt.read_text())
        # The native compositor test gates the absolute duration. This receipt
        # records the guest wall time and requires the real login's painted UI.
        if observed is None or not wallet_prompt_visible(text.read_text()):
            return False
    owner = 'gnome-keyring-daemon' if case in TEXT_CASES else 'ksecretd'
    return summary.startswith(f'credential pass, {owner},') and summary.endswith('VLC pass')


def compare_successor(bench, predecessor, candidate, started):
    passed = True
    smoke = os.environ.get('PIM66_SMOKE') == '1'
    cases = ('linger', 'live', 'autologin', 'own-password', 'console') if smoke else CASES
    if smoke and os.environ.get('PIM66_SMOKE_CASES'):
        cases = tuple(os.environ['PIM66_SMOKE_CASES'].split(','))
        if set(cases) - set(CASES):
            raise ValueError('Unknown exploratory login case')
    sides = (('published', None), ('predecessor', predecessor), ('successor', candidate))
    if smoke:
        requested = os.environ.get('PIM66_SMOKE_SIDE', 'successor')
        if requested != 'all':
            sides = tuple((side, archive) for side, archive in sides if side == requested)
        if not sides:
            raise ValueError('Unknown exploratory login input')
    for side, archive in sides:
        digest = publish(archive) if archive else None
        for case in cases:
            result = checked_case(bench, ordinary_case, side, digest, case)
            record(bench, side + ' ' + case, ('', '-'), result, started)
            passed &= expect_login(bench, side, case, result)
    if smoke:
        return passed
    digest = publish(candidate)
    passed &= paired_timing(bench, digest, started)
    carry = checked_case(bench, carry_from_console, digest)
    record(bench, 'text item carried to KDE Wallet', ('', '-'), carry, started)
    return passed and carry[0] == 'carried once and reused'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('work', type=Path)
    parser.add_argument('legacy', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--candidate', type=Path, required=True)
    parser.add_argument('--predecessor', type=Path)
    args = parser.parse_args()
    args.output.mkdir()
    whole_replay = args.predecessor is not None and os.environ.get('PIM66_SMOKE') != '1'
    bench = route.Bench(args.work, args.output, load_limit=30 if whole_replay else None)
    started = route.now(), os.getloadavg()
    bench.check_network()
    route.session.publish_inputs(bench, args.legacy)
    if args.predecessor is not None:
        native = args.output.parent / 'native-prompt' / 'result.tsv'
        if native.is_file():
            summary = native.read_text().strip()
            record(bench, 'native protected wallet prompt', ('locked with no application input', '-'),
                   (summary, '../native-prompt/result.tsv; ../native-prompt/window-protocol.txt'), started)
    if args.predecessor is not None and os.environ.get('PIM66_SMOKE') == '1':
        return 0 if compare_successor(bench, args.predecessor, args.candidate, started) else 1
    legacy_hash = publish(args.legacy)
    all_passed = True
    for case in ('console', 'ssh', 'missing-socket', 'changed-password', 'own-password'):
        result = checked_case(bench, measure_engine, case, legacy_hash)
        if case in ('console', 'ssh'):
            expected = 'KDE Wallet saves and VLC reuses the secret'
            matches = (result[0].startswith('credential pass, ksecretd,') and
                       result[0].endswith('VLC pass, native handoff exit 0'))
        elif case == 'missing-socket':
            expected = 'No PAM socket, handoff exit 3, no store or VLC playback'
            matches = (result[0].startswith('credential fail, unowned,') and
                       result[0].endswith('VLC fail, native handoff exit 3'))
        else:
            expected = 'PAM handoff exits 0, wallet stays locked, no store or VLC playback'
            matches = (result[0].startswith('credential fail, ksecretd,') and
                       result[0].endswith('VLC fail, native handoff exit 0'))
        record(bench, 'engine ' + case, (expected, '-'), result, started)
        all_passed &= matches
    if args.predecessor is not None:
        successor_passed = compare_successor(bench, args.predecessor, args.candidate, started)
        return 0 if all_passed and successor_passed else 1
    candidate_hash = publish(args.candidate)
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
