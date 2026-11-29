#!/usr/bin/env python3
"""Compare credential requests on published and experimental login routes."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shlex
import time

from importlib.util import module_from_spec, spec_from_file_location

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("wallet_session", HERE / "run-wallet-session.py")
session = module_from_spec(spec)
spec.loader.exec_module(session)
Bench = session.Bench
command = session.command
now = session.now
TEST_DIR = session.TEST_DIR

SDDM_PROBE = """
for tick in $(seq 50); do
    if loginctl list-sessions --no-legend | grep -q 'sddm.*seat0'; then break; fi
    sleep 1
done
sleep 4
"""

SSH_SETUP = """
if ! test -x /usr/sbin/sshd; then
    mkdir -p /run/ssh-inputs
    fetch ssh-inputs.tar /run/ssh-inputs.tar
    tar -xf /run/ssh-inputs.tar -C /run/ssh-inputs
    dpkg -i /run/ssh-inputs/*.deb
fi
systemctl stop ssh.service ssh.socket 2>/dev/null || :
mkdir -p /run/sshd
ssh-keygen -A
cat > /run/pim66-sshd.conf <<'SSH_CONFIG'
ListenAddress 127.0.0.1
Port 2222
HostKey /etc/ssh/ssh_host_ed25519_key
UsePAM yes
PasswordAuthentication yes
KbdInteractiveAuthentication no
PermitRootLogin no
AllowUsers pimrig
SSH_CONFIG
install -d -m 0755 /usr/local/libexec
cat > /usr/local/libexec/pim66-askpass <<'ASKPASS'
#!/bin/sh
exec cat /run/pim66-guest-login
ASKPASS
chmod 700 /usr/local/libexec/pim66-askpass
/usr/local/libexec/pim66-askpass >/dev/null
/usr/sbin/sshd -t -f /run/pim66-sshd.conf
/usr/sbin/sshd -E /run/pim66-sshd.log -f /run/pim66-sshd.conf || {
    cat /run/pim66-sshd.log
    exit 1
}
"""

LOCAL_BUS_WAIT = """
for tick in $(seq 42); do
    test ! -S "$runtime/bus" || break
    sleep .5
done
test -S "$runtime/bus"
"""

LOCAL_ROUTE = LOCAL_BUS_WAIT + """
date -u +bus_available_ms=%s%3N
client bash "$@"
"""

SSH_COMMAND = (
    'env SSH_ASKPASS_REQUIRE=force SSH_ASKPASS=/usr/local/libexec/pim66-askpass '
    'ssh -T -p 2222 -o ConnectTimeout=10 -o NumberOfPasswordPrompts=1 '
    '-o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=accept-new '
    '-o LogLevel=ERROR pimrig@127.0.0.1'
)


def configure(bench, sha, label):
    bench.send(label + '-setup', f'''
set -eu
source {TEST_DIR}/guest-session.sh
checksum={shlex.quote(sha or '-')}
test "$checksum" = '-' || bash {TEST_DIR}/session-actions.sh install "$checksum"
fetch vlc-keystore.py /run/pim66-vlc.py
if ! test -r /usr/local/share/ca-certificates/pim66.crt; then
    install -d -m 0755 /usr/local/share/ca-certificates
    fetch fixture-cert.pem /usr/local/share/ca-certificates/pim66.crt
    if ! command -v update-ca-certificates >/dev/null; then
        fetch ca-certificates.deb /run/ca-certificates.deb
        dpkg -i /run/ca-certificates.deb
    fi
    update-ca-certificates
fi
''', 120)


def request(bench, label, ssh=False, store_limit=19, profile=False):
    load = ' '.join(f'{value:.2f}' for value in os.getloadavg())
    (bench.output / (label + '-request-load.tsv')).write_text(f'{now()}\t{load}\n')
    measure = shlex.join([f'{TEST_DIR}/measure-route.sh', label, str(store_limit)])
    if ssh:
        invocation = f'{SSH_COMMAND} /bin/bash {measure} </dev/null'
    else:
        invocation = 'set -- ' + measure + '\n' + LOCAL_ROUTE
        if profile:
            invocation = invocation.replace('client bash', 'client env PIM66_PROFILE_REQUEST=1 bash')
    script = f"""
status=0
(
set -eu
source {TEST_DIR}/guest-session.sh
{invocation}
) || status=$?
journalctl -b --no-pager _UID="$(id -u pimrig)" | grep -E \
    'Activating service name=.*org.freedesktop.secrets|Sparky Wallet|sparky-wallet-activate.service|KDE Wallet' |
    tail -25 || :
exit "$status"
"""
    return bench.send(label, script, max(75, store_limit + 50), allow_failure=True)


def wait_desktop(bench, label):
    return bench.send(label, f'''
source {TEST_DIR}/guest-session.sh
deadline=$(( $(date -u +%s) + 220 ))
while test "$(date -u +%s)" -lt "$deadline"; do
    if plasma_desktop_ready; then
        date -u +desktop_usable_ms=%s%3N
        exit 0
    fi
    sleep 1
done
loginctl list-sessions --no-legend
journalctl -b --no-pager -n 70 -u sddm.service -u "user@$uid.service"
log=/home/pimrig/.local/share/sddm/wayland-session.log
if test -r "$log"; then tail -40 "$log"; fi
exit 1
''', 275, allow_failure=True)


def sign_in(bench, label):
    command_text = SDDM_PROBE + rf'''
set -u
started=$(date -u '+%F %T.%6N UTC')
date -u +greeter_input_ms=%s%3N
if PIM66_MEASURE_LOGIN_CLOCK=1 bash /run/pim66-greeter-input.sh; then
    deadline=$(( $(date -u +%s) + 125 ))
    while test "$(date -u +%s)" -lt "$deadline"; do
        attempt=$(journalctl -b --no-pager -o cat -u sddm.service --since "$started")
        if printf '%s\n' "$attempt" | grep -E 'Authentication for user +("pimrig") +successful'; then
            exit 0
        fi
        if printf '%s\n' "$attempt" | grep -E 'Authentication error|Authentication for user .* failed'; then
            break
        fi
        sleep .5
    done
fi
journalctl -b --no-pager -u sddm.service --since "$started" -n 25
exit 1
'''
    for attempt in range(1, 4):
        attempt_label = f'{label}-greeter-attempt-{attempt}'
        admission = bench.admit('sign-in', attempt_label)
        result = bench.send(attempt_label, command_text, 365, allow_failure=True)
        submission = re.search(r'^login_submit_ms=\d+$', result.stdout, re.M)
        if submission is None:
            continue
        journal = result.stdout[submission.end():]
        if re.search(r'Authentication for user\s+"pimrig"\s+successful', journal):
            (bench.output / f'{label}-greeter.txt').write_text(result.stdout + result.stderr)
            return admission
        if not re.search(r'Authentication error|Authentication for user .* failed', journal):
            raise RuntimeError('SDDM input was submitted without a confirmed authentication result')
    raise RuntimeError('SDDM did not authenticate the disposable greeter input')


def console(bench, label, keep_desktop=False, password=None):
    bench.switch_console(label + '-terminal', stop_sddm=not keep_desktop)
    if password is None:
        password = bench.vm.joinpath('guest-login').read_text().strip()
    time.sleep(3)
    bench.qmp_keys([*'pimrig', 'ret'])
    time.sleep(3)
    bench.qmp_keys(list(password))
    bench.send(label + '-console-submission', 'date -u +console_submit_ms=%s%3N')
    bench.qmp_keys(['ret'])
    bench.send(label + '-pam', '''
deadline=$(( $(date -u +%s) + 90 ))
while test "$(date -u +%s)" -lt "$deadline"; do
    console=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && /tty3/ {print $1; exit}')
    if test -n "$console"; then
        state=$(loginctl show-session "$console" -p Service -p Type -p TTY)
        if printf '%s\n' "$state" | grep -Fxq 'Service=login' &&
           printf '%s\n' "$state" | grep -Fxq 'TTY=tty3' &&
           pgrep -u pimrig -t tty3 -fx -- '-bash' >/dev/null; then
            date -u +console_login_ready_ms=%s%3N
            printf '%s\n' "$state"
            exit 0
        fi
    fi
    sleep 1
done
loginctl list-sessions --no-legend
journalctl -b --no-pager -n 20 _COMM=login
exit 1
''', 150)


def unlock(bench, label):
    lock = bench.send(label + '-lock', f"""
source {TEST_DIR}/guest-session.sh
client systemctl --user show-environment | grep -Fx 'QT_QUICK_BACKEND=software' || :
plasma=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" {{ print $1; exit }}')
test -n "$plasma"
loginctl lock-session "$plasma"
for tick in $(seq 24); do
    loginctl show-session "$plasma" -p LockedHint | grep -Fx LockedHint=yes && exit
    sleep .5
done
exit 1
""", 30, allow_failure=True)
    if lock.returncode:
        raise RuntimeError('Plasma did not confirm the screen lock')
    password = bench.vm.joinpath('guest-login').read_text().strip()
    socket = bench.vm / f'{bench.active}.qmp.sock'
    wake = [('input-send-event', {'events': [{'type': 'btn', 'data': {'button': 'left', 'down': down}}]})
            for down in (True, False)]
    for attempt in (1, 2):
        name = f'{label}-lock-form-{attempt}.png'
        deadline = time.monotonic() + 180
        while True:
            frame, result = bench.read_greeter_frame(name, 'lock-form')
            text = result.stdout.decode('utf-8', errors='replace')
            if result.returncode == 0 and re.search(r'\bpassword\b', text, re.I):
                frame.replace(bench.output / name)
                (bench.output / f'{label}-lock-form-{attempt}.txt').write_text(text)
                break
            if time.monotonic() >= deadline:
                frame.replace(bench.output / f'{label}-lock-unconfirmed.png')
                (bench.output / f'{label}-lock-unconfirmed.txt').write_bytes(result.stdout + result.stderr)
                bench.send(f'{label}-lock-greeter', """
ps -eo pid,stat,comm | awk '$3 ~ /^kscreenlocker/'
journalctl -b --no-pager -o cat --grep='kscreenlocker|emergency mode|kde:auth' -n 45 || :
""", 25, allow_failure=True)
                raise RuntimeError('The native Plasma unlock form did not become readable')
            frame.unlink()
            # The lock screen's MouseArea reveals the form on a pointer press.
            session.qmp_session(socket, wake)
            time.sleep(2)
        bench.qmp_keys(['ctrl+a', 'backspace', *password, 'ret'])
        result = bench.send(label + f'-unlock-{attempt}', """
plasma=$(loginctl list-sessions --no-legend | awk '$3=="pimrig" && $4=="seat0" { print $1; exit }')
test -n "$plasma"
for tick in $(seq 30); do
    loginctl show-session "$plasma" -p LockedHint | grep -Fx LockedHint=no && exit
    sleep .5
done
loginctl show-session "$plasma" -p LockedHint -p State
journalctl -b --no-pager -o cat --grep='kscreenlocker|emergency mode|kde:auth' -n 45 || :
exit 1
""", 30, allow_failure=True)
        if result.returncode == 0:
            return
    raise RuntimeError('Plasma did not confirm the screen unlock')


def prepare_linger(bench, label):
    bench.send(label + '-linger', f"""
set -eu
source {TEST_DIR}/guest-session.sh
loginctl enable-linger pimrig
test -e /var/lib/systemd/linger/pimrig
systemctl start "user@$uid.service"
loginctl show-user pimrig -p Linger -p Sessions
""", 50)

def prepare_autologin(bench, label):
    bench.admit('autologin', label)
    bench.send(label + '-autologin-configuration', '''
set -eu
cat > /etc/sddm.conf.d/97-pim66-autologin.conf <<'AUTO_LOGIN'
[Autologin]
User=pimrig
Session=plasma
Relogin=false
AUTO_LOGIN
systemctl --no-block restart sddm.service
''')


def applications(bench, label, ssh=False):
    prefix = f"source {TEST_DIR}/guest-session.sh; "
    invocation = SSH_COMMAND + ' ' if ssh else 'client '
    invocation += 'timeout 90s python3 /run/pim66-vlc.py'

    def play(suffix, options=''):
        return bench.send(label + suffix, prefix + f'''
status=0
{invocation}{options} || status=$?
printf 'vlc_exit=%s\\n' "$status"
exit "$status"
''', 120, allow_failure=True)

    seed = play('-vlc-seed', ' --save-test-password /run/pim66-fixture-auth')
    if seed.returncode:
        return seed
    return play('-vlc')

def setup_ssh(bench, label):
    return bench.send(label, f"set -eu; source {TEST_DIR}/guest-session.sh\n" + SSH_SETUP, 110, allow_failure=True)


def text_report(bench, label, result, app):
    if 'request_start_ms=' not in result.stdout:
        return f'not run, credential probe exit {result.returncode}', label + '.txt'
    store = re.search(r'store_exit=(\d+) store_ms=(\d+)', result.stdout)
    lookup = re.search(r'lookup_exit=(\d+) lookup_ms=(\d+) match=(yes|no)', result.stdout)
    owners = re.findall(r'^Exe=(.*)$', result.stdout, re.M)
    owner = owners[-1].rsplit('/', 1)[-1] if owners else 'unowned'
    row = ('credential pass' if result.returncode == 0 else 'credential fail') + f', {owner}'
    if store and lookup:
        row += f', store {store[2]} ms, lookup {lookup[2]} ms'
    row += ', VLC ' + ('pass' if app.returncode == 0 else 'fail')
    return row, label + '.txt, ' + label + '-vlc-seed.txt' + (', ' + label + '-vlc.txt' if app.returncode == 0 else '')


def collect(bench, side, digest, cases):
    results = {}
    for case in cases:
        label = f'{side}-{case}'
        try:
            bench.boot(label)
            configure(bench, digest, label)
            if case in ('console', 'console-plasma'):
                console(bench, label)
                if case == 'console-plasma':
                    bench.qmp_keys([*'startplasma', 'minus', *'wayland', 'ret'])
                    wait_desktop(bench, label + '-desktop')
            elif case == 'ssh':
                bench.send(label + '-stop-sddm', 'systemctl stop sddm.service', 50)
                if setup_ssh(bench, label + '-ssh-start').returncode:
                    raise RuntimeError('OpenSSH fixture could not start')
            elif case == 'linger':
                bench.send(label + '-stop-sddm', 'systemctl stop sddm.service', 50)
                prepare_linger(bench, label)
            elif case == 'autologin':
                prepare_autologin(bench, label)
                wait_desktop(bench, label + '-desktop')
            else:
                if case == 'ssh-over-plasma' and setup_ssh(bench, label + '-ssh-start').returncode:
                    raise RuntimeError('OpenSSH fixture could not start')
                sign_in(bench, label)
                if case != 'sddm' and wait_desktop(bench, label + '-desktop').returncode:
                    raise RuntimeError('Plasma did not register the shell')
                if case == 'second-login':
                    console(bench, label, keep_desktop=True)
                elif case == 'screen-unlock':
                    unlock(bench, label)
            if case == 'sddm':
                # Observe the first real request before waiting for Plasma.
                result = request(bench, label)
                wait_desktop(bench, label + '-desktop')
                bench.send(label + '-clock', 'cat /run/pim66-login-clock')
            elif case in ('ssh', 'ssh-over-plasma'):
                result = request(bench, label, ssh=True)
            else:
                result = request(bench, label)
            app = applications(bench, label, ssh=case in ('ssh', 'ssh-over-plasma'))
            if case == 'console' and side == 'static' and result.returncode:
                offscreen = f'''
source {TEST_DIR}/guest-session.sh
client env QT_QPA_PLATFORM=offscreen /usr/bin/ksecretd >/run/pim66-offscreen.log 2>&1 &
for step in $(seq 25); do
    if client busctl --user status "$public" >/dev/null 2>&1; then break; fi
    sleep .2
done
client bash {TEST_DIR}/measure-route.sh offscreen || status=$?
cat /run/pim66-offscreen.log
exit "${{status:-0}}"
'''
                bench.send('static-console-offscreen', offscreen, 60, allow_failure=True)
            results[case] = text_report(bench, label, result, app)
        except (OSError, RuntimeError) as exc:
            results[case] = (f'not run, {exc}', '-')
        finally:
            bench.stop()
        print(side, case, results[case][0], flush=True)
    return results


def bounded_controls(bench, digest, started):
    for condition in ('present', 'missing', 'not-executable', 'unreadable', 'unsafe', 'timeout'):
        label = 'bounded-console-' + condition
        try:
            bench.boot(label)
            configure(bench, digest, label)
            bench.send(label + '-policy', f'bash {TEST_DIR}/measure-bounded-setup.sh {condition}')
            console(bench, label)
            result = request(bench, label)
            app = applications(bench, label)
            answer, report = text_report(bench, label, result, app)
            bench.send(label + '-status', f'''
source {TEST_DIR}/guest-session.sh
client systemctl --user show pim66-bounded.service -p Result -p ExecMainCode -p ExecMainStatus \
    -p InactiveExitTimestampMonotonic -p ActiveEnterTimestampMonotonic
client systemctl --user show dbus.socket -p ActiveEnterTimestampMonotonic
if test -L "$runtime/dbus-1/services/org.freedesktop.secrets.service"; then
    echo "The runtime descriptor was selected."
fi
journalctl -b _UID="$uid" -u user@"$uid".service --no-pager -n 25
''', 30, allow_failure=True)
        except (OSError, RuntimeError) as exc:
            answer, report = f'not run, {exc}', '-'
        finally:
            bench.stop()
        bench.mark('bounded console ' + condition, 'published console', answer,
                   report + '; ' + label + '-status.txt')
        bench.report(started)
        print('bounded', condition, answer, flush=True)
        if condition == 'present':
            selected_answer = answer
    return selected_answer


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('work', type=Path)
    parser.add_argument('legacy', type=Path)
    parser.add_argument('output', type=Path)
    tools = Path('/var/lib/sparky-lanes/kde-pim-turbo-66/work/native-build')
    parser.add_argument('--candidate', type=Path, default=tools / 'wallet-static-dev.deb')
    parser.add_argument('--cases', nargs='+', default=['console', 'sddm', 'ssh', 'console-plasma', 'autologin',
                                  'ssh-over-plasma', 'second-login', 'screen-unlock', 'linger'])
    args = parser.parse_args()
    args.output.mkdir()
    bench = Bench(args.work, args.output)
    started = now(), os.getloadavg()
    rc = 1
    try:
        bench.check_network()
        session.publish_inputs(bench, args.legacy)
        if (tools / 'pim66-offline-ssh.tar').exists():
            command('docker', 'cp', str(tools / 'pim66-offline-ssh.tar'),
                    session.FIXTURE + ':/run/pim66-public/ssh-inputs.tar')
        legacy_hash = hashlib.sha256(args.legacy.read_bytes()).hexdigest()
        bench.boot('legacy')
        configure(bench, legacy_hash, 'legacy')
        console(bench, 'legacy')
        request(bench, 'legacy-console')
        bench.mark('static activation prerequisites',
                   '0.2.3 lists its pre-bus service', 'see static request and its user service graph',
                   'legacy-console.txt; static-console.txt')
        bench.stop()

        candidate_hash = hashlib.sha256(args.candidate.read_bytes()).hexdigest()
        candidate = {}
        for case in args.cases:
            published = collect(bench, 'published', None, [case])
            command('docker', 'cp', str(args.candidate), session.FIXTURE + ':/run/pim66-public/wallet-session.deb')
            candidate.update(collect(bench, 'static', candidate_hash, [case]))
            red, red_file = published[case]
            green, green_file = candidate[case]
            bench.mark(case, red, green, red_file + '; ' + green_file)
            bench.report(started)
            if (case == 'console' and red.startswith('credential pass')
                    and green.startswith('credential fail')):
                bounded = bounded_controls(bench, candidate_hash, started)
                if bounded.startswith('credential fail'):
                    for skipped in args.cases:
                        if skipped not in candidate:
                            bench.mark(skipped, 'not run', 'stopped at the console regression', '-')
                    break
        if len(candidate) == len(args.cases) and all(
            candidate[case][0].startswith('credential pass, ksecretd') and
            candidate[case][0].endswith('VLC pass') for case in args.cases
        ):
            rc = 0
    finally:
        try:
            bench.stop()
        finally:
            bench.report(started)
    return rc


if __name__ == '__main__':
    raise SystemExit(main())
