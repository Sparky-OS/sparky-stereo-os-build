#!/usr/bin/env python3
"""Run the wallet-only milestone against a prepared isolated QEMU bench."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from guestctl import qmp_session

HERE = Path(__file__).resolve().parent
RUN = os.environ.get('PIM66_REPLAY_ID')
PREP = f'pim66-{RUN}-prep' if RUN else 'pim66-native-prep'
FIXTURE = f'pim66-{RUN}-fixtures' if RUN else 'pim66-native-fixtures'
NET = f'pim66-{RUN}-net' if RUN else 'pim66-net'
GNOME = '/usr/bin/gnome-keyring-daemon'
WALLET = '/usr/bin/ksecretd'
TEST_DIR = '/run/pim66-native-tests'


def command(*args, **more):
    return subprocess.run(args, check=True, text=True, **more)


def now():
    return command('date', '-u', '+%FT%TZ', capture_output=True).stdout.strip()


class Bench:
    def __init__(self, work, output, load_limit=None):
        self.work = work
        self.load_limit = load_limit
        self.vm = work / 'guest'
        self.fixture = work / 'fixture'
        self.output = output
        self.tag = 'r' + now().replace('-', '').replace(':', '').lower()
        if RUN:
            self.tag = f'{self.tag}-{RUN.lower()}'
        self.active = None
        self.results = []

    def check_network(self):
        if command('docker', 'network', 'inspect', '--format', '{{.Internal}}', NET,
                   capture_output=True).stdout.strip() != 'true':
            raise RuntimeError('Fixture network is not internal')
        for name in (PREP, FIXTURE):
            networks = command('docker', 'inspect', '--format',
                               '{{range $key,$val := .NetworkSettings.Networks}}{{$key}} {{end}}', name,
                               capture_output=True).stdout.split()
            if networks != [NET]:
                raise RuntimeError(f'{name} must use only the private network')
            command('docker', 'exec', name, 'sh', '-ec', 'test -z "$(ip -4 route show default)" && test -z "$(ip -6 route show default)"')

    def send(self, name, script, timeout=30, allow_failure=False):
        tool = HERE.parent / 'guestctl.py'
        result = subprocess.run([sys.executable, '-I', str(tool), str(self.vm), self.active,
                                 'shell', '--timeout', str(timeout)], input=script, text=True,
                                capture_output=True)
        if name is not None:
            (self.output / (name + '.txt')).write_text(result.stdout + result.stderr)
        if result.returncode and not allow_failure:
            raise RuntimeError(f'Guest check {name} returned {result.returncode}')
        return result

    def app(self, name, *args, timeout=36):
        if args[0] == 'relogin':
            timeout = 150
        return self.send(name, shlex.join(['bash', f'{TEST_DIR}/session-actions.sh', *args]), timeout)

    def admit(self, action, label):
        while True:
            load = os.getloadavg()
            stamp = now()
            formatted = ' '.join(f'{value:.2f}' for value in load)
            if self.load_limit is None:
                return stamp, formatted
            ready = max(load[:2]) <= self.load_limit
            with (self.output / 'case-admission.tsv').open('a') as receipt:
                print(stamp, action, label, formatted, 'ready' if ready else 'wait', sep='\t', file=receipt)
            if ready:
                return stamp, formatted
            print(f'Waiting before {action} for {label}. Host load {formatted}.', flush=True)
            time.sleep(30)

    def boot(self, suffix):
        self.stop()
        endpoint = command('docker', 'inspect', '--format',
                           '{{(index .NetworkSettings.Networks "' + NET + '").IPAddress}}',
                           FIXTURE, capture_output=True).stdout.strip()
        for attempt in range(1, 4):
            tag = self.tag if attempt == 1 else f'{self.tag}-boot-{attempt}'
            self.active = f'{tag}-{suffix}'
            self.admit('boot', self.active)
            failure = self.try_guest_boot(endpoint)
            if failure is None:
                break
            failed = self.active
            self.discard()
            with (self.output / 'boot-retries.tsv').open('a') as receipt:
                print(now(), suffix, attempt, failure, f'{failed}.boot.log', sep='\t', file=receipt)
                receipt.flush()
                os.fsync(receipt.fileno())
        else:
            raise RuntimeError(f'The guest did not reach the control console on three fresh overlays: {failure}')
        self.send('load-tests-' + suffix, f'''
set -eu
test "$(hostname)" = pim66-guest
mkdir -p {TEST_DIR}
curl --noproxy '*' -fsS --max-time 12 http://pim66-fixture.test:2525/native-tests.tar |
    tar -xf - -C {TEST_DIR}
install -m 0755 {TEST_DIR}/greeter-input.sh /run/pim66-greeter-input.sh
''')
        self.seed_guest_secret(self.vm / 'guest-login', '/run/pim66-guest-login')
        self.seed_guest_secret(self.fixture / 'fixture-auth', '/run/pim66-fixture-auth', 'pimrig:pimrig')

    def try_guest_boot(self, endpoint):
        """Return the startup failure, or None once the real console responds."""
        command('docker', 'exec', '-d', PREP, '/rig/boot-guest.sh', self.active, endpoint,
                os.environ.get('PIM66_BENCH_VCPUS', '2'))
        for _ in range(35):
            if all((self.vm / f'{self.active}.{kind}.sock').is_socket()
                   for kind in ('control', 'qmp')):
                break
            time.sleep(1)
        else:
            raise RuntimeError('QEMU did not create the guest sockets')
        paths = [f'/bench/{self.active}.{suffix}.sock' for suffix in ('control', 'qmp')]
        owner = f'{os.getuid()}:{os.getgid()}'
        command('docker', 'exec', PREP, 'chown', owner, *paths)
        boot_log = self.vm / f'{self.active}.boot.log'
        deadline = time.monotonic() + 150
        while True:
            result = self.send(None, 'hostname', 4, allow_failure=True)
            if result.returncode == 0 and 'pim66-guest' in result.stdout:
                return None
            if boot_log.is_file() and b'Kernel panic - not syncing:' in boot_log.read_bytes():
                return 'kernel panic'
            if time.monotonic() >= deadline:
                break
            time.sleep(1)
        (self.output / f'{self.active}.console-probe.txt').write_text(
            f'probe exit {result.returncode}\n' + result.stdout + result.stderr)
        return 'serial console timeout'

    def seed_guest_secret(self, file, destination, owner=None):
        value = file.read_text().strip()
        if not re.fullmatch(r'[0-9a-f]{24}', value):
            raise RuntimeError('Invalid synthetic fixture value')
        script = f"""umask 077
cat > {destination} <<'PIM66_TEST_SECRET'
{value}
PIM66_TEST_SECRET
"""
        if owner is not None:
            script += f'chown {owner} {destination}\n'
        self.send(None, script)

    def stop(self):
        if self.active is None:
            return
        control = self.vm / f'{self.active}.control.sock'
        qmp = self.vm / f'{self.active}.qmp.sock'
        if control.is_socket():
            self.send(None, 'sync; systemctl poweroff', 7, allow_failure=True)
        for _ in range(12):
            if not qmp.is_socket():
                break
            time.sleep(1)
        if qmp.is_socket():
            try:
                qmp_session(qmp, [('quit', {})])
            except (FileNotFoundError, ConnectionRefusedError):
                if qmp.is_socket():
                    raise
        self.active = None

    def discard(self):
        label = self.active
        self.stop()
        if label is not None:
            for suffix in ('.boot.log', '.launch.log'):
                log = self.vm / (label + suffix)
                if log.is_file():
                    shutil.copyfile(log, self.output / log.name)
            (self.vm / (label + '.qcow2')).unlink(missing_ok=True)

    def sign_in(self, label, expected):
        prefix = '''
set -eu
for tick in $(seq 35); do
    if loginctl list-sessions --no-legend | grep -q 'sddm.*seat0'; then break; fi
    sleep 1
done
sleep 5
'''
        for attempt in range(1, 4):
            result = self.send(f'{label}-early-{attempt}', prefix +
                               f'bash {TEST_DIR}/measure-first-native.sh', 130, allow_failure=True)
            if result.returncode == 0 and f'Exe={expected}' in result.stdout:
                break
            if result.returncode == 0 or 'Authentication for user  "pimrig"  successful' in result.stdout:
                raise RuntimeError(f'{label} returned the wrong early Secret Service owner')
        else:
            raise RuntimeError(f'{label} could not enter the disposable SDDM session')
        self.send(label + '-session', f'bash {TEST_DIR}/session-state.sh {expected}', 83)

    def qmp_keys(self, keys):
        requests = [('send-key', {'keys': [{'type': 'qcode', 'data': key} for key in combo.split('+')],
                                   'hold-time': 65}) for combo in keys]
        qmp_session(self.vm / f'{self.active}.qmp.sock', requests)

    def read_greeter_frame(self, name, *options):
        frame = self.vm / name
        qmp_session(self.vm / f'{self.active}.qmp.sock',
                    [('screendump', {'filename': '/bench/' + name, 'format': 'png'})])
        read = subprocess.run(
            ['docker', 'exec', '-i', '-e', 'OMP_THREAD_LIMIT=1', FIXTURE,
             'timeout', '10', 'python3', '-IB', '/rig/wallet-prompt-ocr.py', *options],
            input=frame.read_bytes(), capture_output=True)
        return frame, read

    def switch_console(self, label, stop_sddm=False):
        stop = 'systemctl stop sddm.service' if stop_sddm else ':'
        self.send(label, f"""
set -eu
test "$(hostname)" = pim66-guest
{stop}
systemctl start getty@tty3.service
python3 - <<'GUEST_VT'
import fcntl
with open('/dev/tty0', 'rb') as console:
    fcntl.ioctl(console, 0x5606, 3)  # VT_ACTIVATE
GUEST_VT
for tick in $(seq 10); do
    if grep -Fx tty3 /sys/class/tty/tty0/active; then exit; fi
    sleep 1
done
exit 1
""", 110)

    def unlock_original_with_second_login(self):
        self.switch_console('second-login-start')
        time.sleep(3)
        self.qmp_keys([*'pimrig', 'ret'])
        time.sleep(3)
        self.qmp_keys([*self.vm.joinpath('guest-login').read_text().strip(), 'ret'])
        time.sleep(5)
        self.send('second-login', f'''
source {TEST_DIR}/guest-session.sh
second=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $7=="tty3" {{print $1; exit}}')
if [ -z "$second" ]; then
    second=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && /tty3/ {{print $1; exit}}')
fi
test -n "$second"
loginctl show-session "$second" -p Service -p Type -p TTY -p State
locked "$public" login false
owner "$public" {GNOME}
test "$(cat /run/pim66-before-second-owner)" = "$(client busctl --user status "$public" | grep '^PID=')"
loginctl terminate-session "$second"
plasma=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" {{print $1; exit}}')
loginctl activate "$plasma"
''')

    def wait_for_pinentry(self):
        name = f'{self.active}-pinentry.ppm'
        path = self.vm / name
        qmp = self.vm / f'{self.active}.qmp.sock'
        # These points are inside the GTK dialog in the bench's 1280x800 output.
        points = [(482, 308), (490, 460), (798, 306), (789, 441), (660, 317), (610, 365)]
        for _ in range(24):
            qmp_session(qmp, [('screendump', {'filename': f'/bench/{name}', 'format': 'ppm'})])
            frame = path.read_bytes()
            fields = frame.split(b'\n', 3)
            if len(fields) == 4 and fields[:3] == [b'P6', b'1280 800', b'255']:
                pixels = fields[3]
                indexes = [3 * (1280 * y + x) for x, y in points]
                if all(pixels[index:index + 3] == bytes((38, 36, 35)) for index in indexes):
                    return
            time.sleep(2)
        raise RuntimeError('The native Pinentry dialog did not appear in the guest')

    def screen_unlock(self):
        prefix = f"""
source {TEST_DIR}/guest-session.sh
session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" {{print $1; exit}}')
test -n "$session"
"""
        result = self.send('screen-lock', prefix + """
client busctl --user status "$public" | grep '^PID=' > /run/pim66-before-lock-owner
loginctl lock-session "$session"
for tick in $(seq 15); do
    if loginctl show-session "$session" -p LockedHint | grep -Fx LockedHint=yes; then exit; fi
    sleep 1
done
exit 1
""", allow_failure=True)
        if result.returncode:
            self.mark('4 Plasma screen unlock', 'native Plasma lock', 'not proven', 'screen-lock.txt')
            return
        time.sleep(4)
        password = self.vm.joinpath('guest-login').read_text().strip()
        for attempt in (1, 2):
            self.qmp_keys(['spc'])
            time.sleep(3)
            self.qmp_keys(['ctrl+a', 'backspace', *password, 'ret'])
            result = self.send(f'screen-unlock-{attempt}', prefix + f"""
for tick in $(seq 15); do
    if loginctl show-session "$session" -p LockedHint | grep -Fx LockedHint=no; then break; fi
    sleep 1
done
loginctl show-session "$session" -p LockedHint | grep -Fx LockedHint=no
owner "$public" {WALLET}
locked "$public" kdewallet false
test "$(cat /run/pim66-before-lock-owner)" = "$(client busctl --user status "$public" | grep '^PID=')"
test "$(journalctl -b -o cat --no-pager | grep -c '^Sparky Wallet carry verified')" -eq 1
""", 35, allow_failure=True)
            if result.returncode == 0:
                break
        status = 'same KDE owner and copy count' if result.returncode == 0 else 'not proven'
        self.mark('4 Plasma screen unlock', 'native Plasma lock', status, f'screen-unlock-{attempt}.txt')

    def console_then_plasma(self, digest):
        self.boot('console')
        self.app('console-package', 'install', digest)
        self.switch_console('console-before', stop_sddm=True)
        time.sleep(4)
        self.qmp_keys([*'pimrig', 'ret'])
        time.sleep(3)
        self.qmp_keys([*self.vm.joinpath('guest-login').read_text().strip(), 'ret'])
        time.sleep(5)
        result = self.send('console-login', f"""
source {TEST_DIR}/guest-session.sh
session=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && /tty3/ {{print $1; exit}}')
test -n "$session"
loginctl show-session "$session" -p Service -p Type -p TTY
if [ -S "$runtime/kwallet5.socket" ]; then
    echo 'Native KDE PAM socket present'
else
    echo 'Native KDE PAM socket absent'
fi
client busctl --user status "$public" | grep '^Exe=' || echo 'Public name unowned before Plasma'
journalctl -b -o cat --no-pager | grep 'not a graphical session, skipping' || :
""", allow_failure=True)
        if result.returncode:
            self.mark('4 Console then Plasma', 'stock console PAM', 'not proven', 'console-login.txt')
            return
        self.qmp_keys([*'startplasma', 'minus', *'wayland', 'ret'])
        result = self.send('console-plasma', f"""
source {TEST_DIR}/guest-session.sh
for tick in $(seq 48); do
    if client busctl --user status org.kde.plasmashell >/dev/null 2>&1; then break; fi
    sleep 1
done
client busctl --user status org.kde.plasmashell | grep '^Exe=' || echo 'Plasma shell did not register'
client busctl --user status "$public" | grep '^Exe=' || echo 'Public Secret Service name unowned'
client systemctl --user show -p ActiveState -p Result plasma-kwallet-pam.service || :
for name in "$public" "$compat"; do
    if client busctl --user status "$name" >/dev/null 2>&1; then
        locked "$name" kdewallet false || echo 'No PAM-unlocked default wallet through this name'
    fi
done
journalctl -b -o cat --no-pager | grep -E 'kwallet.*(socket|login)|not a graphical session|kwin_wayland.*failed' | tail -12 || :
""", 72, allow_failure=True)
        status = 'recorded' if result.returncode == 0 else 'desktop receipt incomplete'
        self.mark('4 Console then Plasma', 'stock console PAM', status, 'console-login.txt; console-plasma.txt')

    def mark(self, test, red, green, evidence):
        self.results.append((test, red, green, evidence))

    def report(self, start):
        pending = self.output / 'results.tsv.pending'
        with pending.open('w') as stream:
            stream.write('claim\tred\tgreen\tevidence\n')
            for row in self.results:
                stream.write('\t'.join(row) + '\n')
            stream.flush()
            os.fsync(stream.fileno())
        pending.replace(self.output / 'results.tsv')
        end = now(), os.getloadavg()
        with (self.output / 'load.tsv').open('w') as stream:
            for phase, (stamp, load) in [('start', start), ('end', end)]:
                stream.write(f'{phase}\t{stamp}\t' + ' '.join(f'{n:.2f}' for n in load) + '\n')


def package_guest_tests(tar):
    with tarfile.open(tar, 'w') as archive:
        for path in sorted(HERE.iterdir()):
            if path.suffix in ('.sh', '.py', '.js') and path.name != Path(__file__).name:
                archive.add(path, arcname=path.name)
    with tarfile.open(tar) as archive:
        required = {'guest-session.sh', 'wallet-prompt-watch.py', 'wallet-window.js'}
        missing = required - set(archive.getnames())
        if missing:
            raise RuntimeError('The guest test archive is missing ' + ', '.join(sorted(missing)))


def publish_inputs(bench, archive):
    docroot = FIXTURE + ':/run/pim66-public/'
    files = {
        archive: 'wallet-session.deb',
        bench.fixture / 'fixture-cert.pem': 'fixture-cert.pem',
        bench.work / 'native-build' / 'measure-wallet-apis': 'measure-wallet-apis',
        bench.work / 'native-build' / 'measure-signon-token': 'measure-signon-token',
        HERE.parent / 'verify-signon-password.py': 'verify-signon-password.py',
        HERE.parent / 'gvfs-mount.py': 'gvfs-mount.py',
        HERE.parent / 'measure-gvfs.sh': 'measure-gvfs.sh',
        HERE.parent / 'vlc-keystore.py': 'vlc-keystore.py',
        HERE.parent / 'pinentry-cache.py': 'pinentry-cache.py',
    }
    certs, = (bench.work / 'native-build').glob('ca-certificates_*_all.deb')
    files[certs] = 'ca-certificates.deb'
    for source, dest in files.items():
        command('docker', 'cp', str(source), docroot + dest)
    tar = bench.output / 'native-tests.tar'
    package_guest_tests(tar)
    command('docker', 'cp', str(tar), docroot + 'native-tests.tar')


def run_rows(bench, digest):
    bench.boot('new')
    bench.send('fresh-keyring-absent', 'test ! -d /home/pimrig/.local/share/keyrings')
    bench.app('package-install', 'install', digest)
    bench.sign_in('new-account', WALLET)
    bench.send('new-wallet-clients', f'bash {TEST_DIR}/measure-apis.sh', 60)
    bench.app('package-removal', 'remove')
    bench.mark('B1 First login and storage APIs', 'published login uses GNOME', 'pass', 'new-account-session.txt; new-wallet-clients.txt')
    bench.mark('7 Package ownership', 'original package files match', 'pass', 'package-install.txt; package-removal.txt')

    bench.boot('existing')
    bench.sign_in('published', GNOME)
    bench.app('installed-application-writes', 'seed', timeout=80)
    bench.app('pinentry-start', 'pinentry', timeout=42)
    bench.wait_for_pinentry()
    credential = bench.fixture.joinpath('fixture-auth').read_text().strip()
    bench.qmp_keys([*credential, 'tab', 'spc', 'tab', 'tab', 'ret'])
    bench.send('original-pinentry-save', '''
for tick in $(seq 24); do
    test ! -s /run/pim66-pinentry.out || break
    sleep 1
done
grep -Fx 'Pinentry returned_fixture=True cached=False mode=seed' /run/pim66-pinentry.out
''')
    bench.app('published-application-reuse', 'credential-reuse', timeout=75)

    bench.app('pre-upgrade-setting', 'select', 'false')
    bench.app('upgrade-install', 'install', digest)
    bench.app('end-published-login', 'relogin')
    bench.sign_in('preference-kept', GNOME)
    bench.send('assert-native-preference', f'''
source {TEST_DIR}/guest-session.sh
client kreadconfig6 --file kwalletrc --group org.freedesktop.secrets --key apiEnabled | grep -Fx false
test ! -e /home/pimrig/.local/state/sparky-stereo-wallet-session/carried
''')
    bench.app('re-enable-wallet', 'select', 'true')

    for fault, message in (('mismatch', 'LOCAL3'), ('refusal', 'LOCAL4'), ('lock', 'LOCAL2')):
        bench.app('fail-' + fault, 'fault', fault, message, timeout=65)
        if fault != 'lock':
            bench.app('clear-' + fault, 'clear-fault')
        bench.mark('B3 ' + fault, 'deliberate fault', 'GNOME kept, original verified, retry offered', 'fail-' + fault + '.txt')
    bench.send('capture-owner-before-second-session', f'''
source {TEST_DIR}/guest-session.sh
client busctl --user status "$public" | grep '^PID=' > /run/pim66-before-second-owner
''')
    bench.unlock_original_with_second_login()
    bench.app('retry-in-same-plasma-session', 'recover', timeout=65)
    bench.mark('4 Second simultaneous login', 'same account already in Plasma', 'same public owner', 'second-login.txt')

    for index in (1, 2, 3):
        bench.app(f'end-login-{index}', 'relogin')
        bench.sign_in(f'wallet-login-{index}', WALLET)
        bench.app(f'carried-login-{index}', 'already-carried', timeout=75)
    bench.screen_unlock()
    bench.mark('B2 Three consumer credentials', 'all reused under GNOME', 'all reused under KDE Wallet', 'published-application-reuse.txt; carried-login-1.txt')
    bench.mark('B5 Two additional logins', 'one carry in journal', 'no new carry', 'carried-login-2.txt; carried-login-3.txt')
    bench.app('after-upgrade-setting', 'select', 'false')
    bench.app('end-wallet-login', 'relogin')
    bench.sign_in('preference-restored', GNOME)
    bench.app('original-store-remains-usable', 'credential-reuse', timeout=75)
    bench.mark('B4 Native provider choice', 'false before packaging', 'GNOME after upgrade and later choice', 'preference-kept-session.txt; preference-restored-session.txt')
    bench.console_then_plasma(digest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('work', type=Path, help='Prepared scratch containing guest, fixture and build inputs')
    parser.add_argument('package', type=Path, help='The staged wallet session binary package')
    parser.add_argument('output', type=Path, help='New directory for real guest receipts')
    parser.add_argument('--console-only', action='store_true', help='Measure the console and Plasma route only')
    opts = parser.parse_args()
    opts.output.mkdir(parents=True, exist_ok=False)
    start = now(), os.getloadavg()
    bench = Bench(opts.work, opts.output)
    try:
        bench.check_network()
        publish_inputs(bench, opts.package)
        with opts.package.open('rb') as source:
            digest = hashlib.file_digest(source, 'sha256').hexdigest()
        if opts.console_only:
            bench.console_then_plasma(digest)
        else:
            run_rows(bench, digest)
    except (RuntimeError, OSError, subprocess.SubprocessError) as error:
        bench.mark('incomplete', 'live run', 'fail', str(error))
        print(error, file=sys.stderr)
        return 1
    finally:
        try:
            bench.stop()
        finally:
            bench.report(start)
    return 0


if __name__ == '__main__':
    sys.exit(main())
