#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) and Paweł "pavroo" Pijanowski 2026/11/29
# Copyright 2026 under the GNU GPL3 License
# The rule of sparky-stereo-pkcs11 on fixtures (row 498): a fake root with libraries as ELF stubs, readers as a PC/SC
# fixture, USB devices as a sysfs fixture, the engine's calls printed instead of made. Each case says what Automatic
# must pick; a red run on the published package has no sparky-stereo-pkcs11 at all.
# Usage: tests/pkcs11-rule.py RECIPE_DIR   (inside a container; no pcscd, no root needed)
import json
import os
import shutil
import subprocess
import sys
import tempfile

RECIPE = os.path.abspath(sys.argv[1])
HELPER = os.path.join(RECIPE, 'lib/pkcs11.py')
TABLE = os.path.join(RECIPE, 'share/tokens/tokens.json')
MA = subprocess.run([sys.executable, '-c', 'import sysconfig;print(sysconfig.get_config_var("MULTIARCH"))'],
                    capture_output=True, text=True).stdout.strip() or 'x86_64-linux-gnu'
ETOKEN_JAVA = '3B:D5:18:00:81:31:FE:7D:80:73:C8:21:10:F4'
ETOKEN_IDPRIME = '3B:FF:96:00:00:81:31:FE:43:80:31:80:65:B0:85:59:56:FB:12:0F:FE:82:90:00:00'
OPENPGP = '3B:DA:18:FF:81:B1:FE:75:1F:03:00:31:F5:73:C0:01:60:00:90:00:1C'
WATCHDATA_SERPRO = '3B:6E:00:00:57:44:36:19:69:86:93:02:33:11:75:42:33:1E'
UNKNOWN = '3B:95:13:81:01:80:73:FF:01:00:0B'
ETOKEN_PRO_CARDOS = '3B:E2:00:FF:C1:10:31:FE:55:C8:02:9C'
OBERTHUR_COSMO_V7 = '3B:DD:18:00:81:31:FE:45:80:F9:A0:00:00:00:77:01:08:00:07:90:00:FE'
LIBS = {'opensc': '/usr/lib/%s/opensc-pkcs11.so' % MA, 'sac': '/usr/lib/libeTPkcs11.so',
        'softhsm': '/usr/lib/%s/softhsm/libsofthsm2.so' % MA, 'watchdata': '/usr/lib/watchdata/ICP/lib/libwdpkcs_icp.so',
        'dxsafe': '/etc/Dexon/DXSafe/libDXSafePKCS11.X64.so'}
failures = 0


def case(name, libs=(), readers=(), usb=(), default=None, choice=None, last=None, modules=None, expect=None,
         problems=(), command=('--list', '--json'), check=None):
    global failures
    root = tempfile.mkdtemp(prefix='pkcs11-rule-')
    try:
        for lib in libs:
            path = root + LIBS.get(lib, lib)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, 'wb') as f:
                f.write(b'\x7fELF' + b'\0' * 60)
            if lib == 'opensc':
                # as opensc-pkcs11 ships it: p11-kit resolves "module: opensc-pkcs11.so" in this folder
                os.makedirs(root + '/usr/lib/%s/pkcs11' % MA, exist_ok=True)
                os.symlink('../opensc-pkcs11.so', root + '/usr/lib/%s/pkcs11/opensc-pkcs11.so' % MA)
        os.makedirs(root + '/usr/share/p11-kit/modules', exist_ok=True)
        for fname, text in (modules or {}).items():
            with open(root + '/usr/share/p11-kit/modules/' + fname, 'w') as f:
                f.write(text)
        if default is not None:
            os.makedirs(root + '/etc/default', exist_ok=True)
            with open(root + '/etc/default/pkcs11-daemon', 'w') as f:
                f.write(default)
        if choice:
            os.makedirs(root + '/etc/sparky-stereo-hardware', exist_ok=True)
            with open(root + '/etc/sparky-stereo-hardware/pkcs11.conf', 'w') as f:
                f.write('choice=%s\n' % choice)
        if last:
            os.makedirs(root + '/var/lib/sparky-stereo-hardware', exist_ok=True)
            with open(root + '/var/lib/sparky-stereo-hardware/pkcs11-last', 'w') as f:
                f.write(last + '\n')
        sysfs = root + '/sysfs'
        os.makedirs(sysfs + '/bus/usb/devices', exist_ok=True)
        for i, (vid_pid, ccid) in enumerate(usb):
            d = sysfs + '/bus/usb/devices/1-%d' % (i + 1)
            os.makedirs(d)
            vid, pid = vid_pid.split(':')
            open(d + '/idVendor', 'w').write(vid + '\n')
            open(d + '/idProduct', 'w').write(pid + '\n')
            open(d + '/product', 'w').write('fixture %s\n' % vid_pid)
            os.makedirs(d + ':1.0')
            open(d + ':1.0/bInterfaceClass', 'w').write(('0b' if ccid else '03') + '\n')
        pcsc = root + '/pcsc.json'
        with open(pcsc, 'w') as f:
            json.dump([{'name': 'Fixture Reader %02d 00' % i, 'atr': a} for i, a in enumerate(readers)], f)
        env = dict(os.environ, SPARKY_PKCS11_ROOT=root, SPARKY_PKCS11_SYSFS=sysfs, SPARKY_PKCS11_TABLE=TABLE,
                   SPARKY_PKCS11_PCSC=pcsc, SPARKY_PKCS11_NO_ENGINE='1')
        done = subprocess.run([sys.executable, '-I', HELPER] + list(command), capture_output=True, text=True, env=env)
        ok = done.returncode == 0
        detail = ''
        if command[:2] == ('--list', '--json'):
            out = json.loads(done.stdout)
            d = out['decision']
            want_path = LIBS.get(expect[0], expect[0]) if expect and expect[0] else ''
            ok = ok and d['path'] == want_path and d['reason'] == expect[1]
            got = sorted(pr['key'] for pr in out['problems'])
            ok = ok and got == sorted(problems)
            detail = 'path %s reason %s problems %s' % (d['path'] or '-', d['reason'], got)
        if check:
            good, why = check(root, done)
            ok = ok and good
            detail += ' ' + why
        print('%s %s: %s' % ('PASS' if ok else 'FAIL', name, detail.strip()))
        if not ok:
            failures += 1
            print(done.stdout[-2000:], done.stderr[-2000:])
    finally:
        shutil.rmtree(root)


OPENSC_MODULE = {'opensc-pkcs11.module': 'module: opensc-pkcs11.so\n'}
case('nothing connected, nothing installed: no library', expect=('', 'nothing'))
case('a reader with no card and OpenSC: OpenSC', libs=['opensc'], usb=[('08e6:3437', True)], readers=[''],
     expect=('opensc', 'reader'))
case('no reader, SoftHSM installed: SoftHSM', libs=['softhsm', 'opensc'], expect=('softhsm', 'softhsm'))
case('no reader, no SoftHSM, OpenSC installed: no library', libs=['opensc'], expect=('', 'nothing'))
case('eToken Java, SafeNet client missing: said by name, nothing else served', libs=['opensc', 'softhsm'],
     readers=[ETOKEN_JAVA], expect=('', 'token-library-missing'), problems=['pkcs11-token-etoken-java'])
case('eToken Java with the SafeNet client: the client', libs=['opensc', 'sac'], readers=[ETOKEN_JAVA],
     expect=('sac', 'token'))
case('eToken 5110 SC (IDPrime) with OpenSC only: OpenSC', libs=['opensc'], readers=[ETOKEN_IDPRIME],
     expect=('opensc', 'token'))
case('eToken 5110 SC (IDPrime) with both: the maker\'s client first', libs=['opensc', 'sac'], readers=[ETOKEN_IDPRIME],
     expect=('sac', 'token'))
case('Watchdata (Serpro) by its ATR under the mask, library missing', libs=['opensc'], readers=[WATCHDATA_SERPRO],
     expect=('', 'token-library-missing'), problems=['pkcs11-token-watchdata-usb'])
case('ICP-Brasil first: OpenPGP card and eToken Java with the client', libs=['opensc', 'sac'],
     readers=[OPENPGP, ETOKEN_JAVA], expect=('sac', 'token'))
case('ICP-Brasil token missing its library, OpenPGP card served by OpenSC: both said', libs=['opensc'],
     readers=[OPENPGP, ETOKEN_JAVA], expect=('opensc', 'token'), problems=['pkcs11-token-etoken-java'])
case('DX-Token by its USB id (no PC/SC reader), DXSafe missing: said by name', libs=['opensc'], usb=[('0483:a389', True)],
     expect=('', 'token-library-missing'), problems=['pkcs11-token-dx-token'])
case('DX-Token by its USB id with DXSafe installed: DXSafe', libs=['opensc', 'dxsafe'], usb=[('0483:a389', True)],
     expect=('dxsafe', 'token'))
case('Certisign\'s Oberthur Cosmo v7 card: OpenSC by the table', libs=['opensc'], readers=[OBERTHUR_COSMO_V7],
     expect=('opensc', 'token'))
case('eToken PRO (CardOS) with SafeNet Authentication Client 10.9 installed: OpenSC (10.9 dropped CardOS)', libs=['opensc', 'sac'],
     readers=[ETOKEN_PRO_CARDOS], expect=('opensc', 'token'))
case('a card the table does not know: OpenSC tries it', libs=['opensc'], readers=[UNKNOWN], expect=('opensc', 'card'))
case('no PC/SC reader, the eToken by its USB id: said by name', libs=['opensc'], usb=[('0529:0620', True)],
     expect=('', 'token-library-missing'), problems=['pkcs11-token-etoken-java'])
case('the package\'s own default in /etc/default is not a choice', libs=['softhsm'],
     default='PKCS11_DAEMON_SOCKET="tls://[::1]:2345"\nPKCS11_LIB=/usr/lib/softhsm/libsofthsm2.so\n',
     readers=[ETOKEN_JAVA], expect=('', 'token-library-missing'), problems=['pkcs11-token-etoken-java'])
case('a PKCS11_LIB written by hand wins', libs=['opensc', 'softhsm'], default='PKCS11_LIB=%s\n' % LIBS['opensc'],
     expect=('opensc', 'hand'))
case('a PKCS11_LIB written by hand that is gone: said, nothing else', libs=['opensc', 'softhsm'],
     default='PKCS11_LIB=/usr/lib/libnot-there.so\n', expect=('', 'hand-missing'), problems=['pkcs11-hand-missing'])
case('the person\'s choice wins over the token', libs=['opensc', 'sac', 'softhsm'], choice='library:softhsm',
     readers=[ETOKEN_JAVA], expect=('softhsm', 'chosen'))
case('the person\'s chosen path removed: said, not replaced', libs=['opensc', 'softhsm'],
     choice='path:/usr/lib/libgone.so', expect=('', 'chosen-missing'), problems=['pkcs11-chosen-missing'])
case('token unplugged: the library Automatic last used', libs=['opensc', 'sac', 'softhsm'], last=LIBS['sac'],
     expect=('sac', 'last'))
case('the last library removed since: the next step of the rule', libs=['opensc', 'softhsm'], last=LIBS['sac'],
     expect=('softhsm', 'softhsm'))


def registered(root, done):
    path = root + '/etc/pkcs11/modules/sparky-stereo-hardware.module'
    text = open(path).read() if os.path.exists(path) else ''
    return 'module: /usr/lib/libeTPkcs11.so' in text, 'module file: %s' % ('written' if text else 'none')


def not_registered(root, done):
    path = root + '/etc/pkcs11/modules/sparky-stereo-hardware.module'
    return not os.path.exists(path), 'module file: %s' % ('written' if os.path.exists(path) else 'none')


case('apply: the client is registered with p11-kit (no module file names it)', libs=['opensc', 'sac'],
     readers=[ETOKEN_JAVA], modules=OPENSC_MODULE, command=('--apply',), check=registered)
case('apply: OpenSC is registered by its own package: no file of ours', libs=['opensc'], readers=[ETOKEN_IDPRIME],
     modules=OPENSC_MODULE, command=('--apply',), check=not_registered)


# row 1024: each problem's remedy is one the person can finish, and --apply says what it did in sentences
def kept_calls(done):
    calls = {}
    for line in done.stdout.splitlines():
        if line.startswith('engine keep '):
            key = line.split()[2]
            if ' repair=' not in line or ' actions=' not in line:
                calls[key] = ('not given', 'not given')       # a helper older than row 1024 prints no remedy
                continue
            repair = json.loads(line.split(' repair=', 1)[1].split(' actions=', 1)[0])
            actions = json.loads(line.split(' actions=', 1)[1])
            calls[key] = (repair, actions)
    return calls


def remedy_is(key, repair, actions):
    def check(root, done):
        got = kept_calls(done).get(key)
        return got == (repair, actions), '%s: repair %s actions %s' % (key, *(json.dumps(x) for x in (got or (None, None))))
    return check


def said(*wanted, refused=('token-library-missing', 'p11-kit:', '(auto,')):
    def check(root, done):
        lines = done.stderr.splitlines()
        good = all(any(l.startswith(w) for l in lines) for w in wanted) and not any(r in done.stderr for r in refused)
        return good, 'said: %s' % ' | '.join(lines)[:300]
    return check


TOKEN_SOFTWARE = [{'id': 'token-software', 'label': ['LOCAL210'],
                   'command': ['systemsettings', 'kcm_sparky_tokens', '--args', 'software etoken-java']}]
TOKENS_PAGE = [{'id': 'tokens-page', 'label': ['LOCAL211'], 'command': ['systemsettings', 'kcm_sparky_tokens']}]
case('apply: a token\'s missing software is finished in Sparky CA\'s Token software tab at its row, not by --apply',
     libs=['opensc', 'softhsm'], readers=[ETOKEN_JAVA], command=('--apply',),
     check=remedy_is('pkcs11-token-etoken-java', None, TOKEN_SOFTWARE))
case('apply: says in sentences that nothing is used and why, without its internal words', libs=['opensc', 'softhsm'],
     readers=[ETOKEN_JAVA], command=('--apply',), check=said('engine text LOCAL213 []', 'engine text LOCAL201 ['))
case('apply: says the token software in use', libs=['opensc', 'sac'], readers=[ETOKEN_JAVA], command=('--apply',),
     check=said('engine text LOCAL212 ['))
case('apply: a chosen library that is gone is settled on the Tokens and Smart Cards page', libs=['opensc', 'softhsm'],
     choice='path:/usr/lib/libgone.so', command=('--apply',), check=remedy_is('pkcs11-chosen-missing', None, TOKENS_PAGE))
case('apply: a PKCS11_LIB written by hand is the person\'s file: no button, its text says the line', libs=['opensc'],
     default='PKCS11_LIB=/usr/lib/libnot-there.so\n', command=('--apply',),
     check=remedy_is('pkcs11-hand-missing', None, None))


def by_hand(root, done):
    path = root + '/etc/pkcs11/modules/sparky-stereo-hardware.module'
    return open(path).read() == 'module: /opt/mine.so\n', 'kept as the person wrote it'


# the person's edit: a file of our name written by hand first, then apply
root = tempfile.mkdtemp(prefix='pkcs11-rule-')
try:
    os.makedirs(root + '/etc/pkcs11/modules')
    open(root + '/etc/pkcs11/modules/sparky-stereo-hardware.module', 'w').write('module: /opt/mine.so\n')
    os.makedirs(root + '/usr/lib')
    open(root + '/usr/lib/libeTPkcs11.so', 'wb').write(b'\x7fELF' + b'\0' * 60)
    pcsc = root + '/pcsc.json'
    json.dump([{'name': 'Fixture Reader 00 00', 'atr': ETOKEN_JAVA}], open(pcsc, 'w'))
    env = dict(os.environ, SPARKY_PKCS11_ROOT=root, SPARKY_PKCS11_SYSFS=root + '/nosys', SPARKY_PKCS11_TABLE=TABLE,
               SPARKY_PKCS11_PCSC=pcsc, SPARKY_PKCS11_NO_ENGINE='1')
    subprocess.run([sys.executable, '-I', HELPER, '--apply'], capture_output=True, text=True, env=env)
    ok, why = by_hand(root, None)
    print('%s apply: our module file edited by the person is not written again: %s' % ('PASS' if ok else 'FAIL', why))
    failures += 0 if ok else 1
finally:
    shutil.rmtree(root)
# row 1024: a registration with p11-kit that fails keeps --apply as its repair (it tries the write again), said in a sentence
root = tempfile.mkdtemp(prefix='pkcs11-rule-')
try:
    os.makedirs(root + '/etc')
    open(root + '/etc/pkcs11', 'w').write('not a folder\n')
    os.makedirs(root + '/usr/lib')
    open(root + '/usr/lib/libeTPkcs11.so', 'wb').write(b'\x7fELF' + b'\0' * 60)
    pcsc = root + '/pcsc.json'
    json.dump([{'name': 'Fixture Reader 00 00', 'atr': ETOKEN_JAVA}], open(pcsc, 'w'))
    env = dict(os.environ, SPARKY_PKCS11_ROOT=root, SPARKY_PKCS11_SYSFS=root + '/nosys', SPARKY_PKCS11_TABLE=TABLE,
               SPARKY_PKCS11_PCSC=pcsc, SPARKY_PKCS11_NO_ENGINE='1')
    done = subprocess.run([sys.executable, '-I', HELPER, '--apply'], capture_output=True, text=True, env=env)
    got = kept_calls(done).get('pkcs11-register')
    ok = got is not None and got[0] == [['/usr/bin/sparky-stereo-pkcs11', '--apply']] and got[1] is None \
        and 'engine text LOCAL205 [' in done.stderr
    print('%s apply: a failed registration keeps --apply as its repair, and says it: %s' % ('PASS' if ok else 'FAIL', got))
    failures += 0 if ok else 1
finally:
    shutil.rmtree(root)
# --set refuses a value with a control character (it would become a second line of the choice file)
root = tempfile.mkdtemp(prefix='pkcs11-rule-')
try:
    env = dict(os.environ, SPARKY_PKCS11_ROOT=root, SPARKY_PKCS11_SYSFS=root + '/nosys', SPARKY_PKCS11_TABLE=TABLE,
               SPARKY_PKCS11_PCSC=root + '/none.json', SPARKY_PKCS11_NO_ENGINE='1')
    json.dump([], open(root + '/none.json', 'w'))
    done = subprocess.run([sys.executable, '-I', HELPER, '--set', '/usr/lib/x.so\nchoice=auto'], capture_output=True, text=True, env=env)
    ok = done.returncode == 2 and not os.path.exists(root + '/etc/sparky-stereo-hardware/pkcs11.conf')
    print('%s --set refuses a value with a newline: exit %d' % ('PASS' if ok else 'FAIL', done.returncode))
    failures += 0 if ok else 1
finally:
    shutil.rmtree(root)
print('%d failing' % failures)
sys.exit(1 if failures else 0)
