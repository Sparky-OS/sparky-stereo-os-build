# Created by Daniel Ramos (Capitain Jack) and Paweł "pavroo" Pijanowski 2026/11/29
# Copyright 2026 under the GNU GPL3 License
"""The system's PKCS#11 library, chosen from the hardware (row 498).

Daniel, 2026-11-10, on Debian bug #1152864: "it's our job to set a reasonable default based on harwdare and offer a
config place inside the settings pannels". So the library pkcs11-daemon serves, and the one p11-kit registers, is
decided from the tokens and readers that are connected and the libraries that are installed:

  1. a PKCS11_LIB the person wrote in /etc/default/pkcs11-daemon (any value but the package's own default) wins and is
     shown as set by hand; then the person's choice in System Settings (/etc/sparky-stereo-hardware/pkcs11.conf);
  2. Automatic: the connected token's own library when it is installed (ICP-Brasil tokens first, the table in
     /usr/share/sparky/sparky-stereo-hardware/tokens/tokens.json, matched by answer to reset or USB id); a known token
     whose library is missing is said with the library's name, and nothing else is served in its place; with no
     token, the library Automatic last used for a token, else OpenSC's when a reader is there, else SoftHSM where it
     is installed, else nothing (said when pkcs11-daemon is installed and enabled, since a person installed it).

Nothing fails silently (Daniel, 2026-11-01): each problem is kept by sparky-stereo-problems until it is gone. Every
probe is read-only: readers and answers to reset come from PC/SC's status (SCardGetStatusChange, no connection to the
card), slots and tokens from C_GetSlotList, C_GetSlotInfo and C_GetTokenInfo; no session is opened and no PIN is ever
asked for, sent or kept (the function list read here stops before C_OpenSession and C_Login).

  sparky-stereo-pkcs11 --list [--json]        what is connected, the libraries, the choice and what Automatic picks
  sparky-stereo-pkcs11 --slots PATH [--daemon] [--json]
                                              the slot list through a library (or through pkcs11-daemon, root)
  sparky-stereo-pkcs11 --probe [--json]       --list plus the slot list through every library; writes nothing
  sparky-stereo-pkcs11 --set auto|ID|PATH     root (polkit for the person): keep the choice, apply it, read back
  sparky-stereo-pkcs11 --apply [--wait SECONDS]
                                              root: decide, register with p11-kit, keep or clear problems, restart
                                              pkcs11-daemon when its library changed
  sparky-stereo-pkcs11 --watch                root: apply again when a card goes in or out of a reader (PC/SC events)
  sparky-stereo-pkcs11 --daemon-condition     pkcs11-daemon's ExecCondition=: 0 a library to serve, 1 none (said)
  sparky-stereo-pkcs11 --exec-daemon          pkcs11-daemon's ExecStart=: starts it with the decided library

Environment, for tests: SPARKY_PKCS11_ROOT prefixes every file read or written (not /sys, which umockdev replaces),
SPARKY_PKCS11_SYSFS a folder in place of /sys, SPARKY_PKCS11_TABLE the table, SPARKY_PKCS11_PCSC a JSON list of
readers ({"name", "atr"}) in place of pcscd, SPARKY_PKCS11_NO_ENGINE=1 prints the engine calls instead.
"""
import ctypes
import glob
import hashlib
import json
import os
import re
import subprocess
import sys
import sysconfig
import time

PKG = 'sparky-stereo-hardware'
ROOT = os.environ.get('SPARKY_PKCS11_ROOT', '')
SYSFS = os.environ.get('SPARKY_PKCS11_SYSFS', '/sys')
TABLE = os.environ.get('SPARKY_PKCS11_TABLE', ROOT + '/usr/share/sparky/sparky-stereo-hardware/tokens/tokens.json')
CHOICE = '/etc/sparky-stereo-hardware/pkcs11.conf'
STATE = '/run/sparky-stereo-hardware/pkcs11.json'
LAST = '/var/lib/sparky-stereo-hardware/pkcs11-last'
DEFAULT_FILE = '/etc/default/pkcs11-daemon'
# pkcs11-daemon 0.4.1-5's own /etc/default/pkcs11-daemon names SoftHSM's library; that value is the package's, not a
# choice of the person's (Debian #1152864: "a configuration file that you need to adapt for your installation")
PACKAGED_DEFAULTS = ('/usr/lib/softhsm/libsofthsm2.so',)
P11_DIRS = ('/usr/share/p11-kit/modules', '/etc/pkcs11/modules')
OUR_MODULE = '/etc/pkcs11/modules/sparky-stereo-hardware.module'
OUR_MODULE_SUM = '/var/lib/sparky-stereo-hardware/pkcs11-module.sha256'
DAEMON = '/usr/bin/pkcs11-daemon'
DAEMON_UNIT = 'pkcs11-daemon.service'
MULTIARCH = sysconfig.get_config_var('MULTIARCH') or 'x86_64-linux-gnu'
SELF = '/usr/bin/sparky-stereo-pkcs11'

# messages in problems-lang (the engine's catalogs of sparky-stereo-hardware)
M_TOKEN_LIBRARY, M_CHOSEN_MISSING, M_HAND_MISSING, M_NOTHING, M_REGISTER, M_DAEMON = (
    'LOCAL201', 'LOCAL202', 'LOCAL203', 'LOCAL204', 'LOCAL205', 'LOCAL206')
# the buttons of the places a person is taken to, and what --apply says (row 1024)
M_INSTALL_SOFTWARE, M_OPEN_TOKENS, M_IN_USE, M_NONE_IN_USE = 'LOCAL210', 'LOCAL211', 'LOCAL212', 'LOCAL213'
# Sparky CA's Tokens and Smart Cards page; with "software TOKEN" it opens on the Token software tab with that token's
# row first (the entry sparky-pjeoffice's page uses: KCMLauncher.openSystemSettings, which runs System Settings with
# --args and the arguments joined by spaces)
TOKENS_PAGE = 'kcm_sparky_tokens'


def p(path):
    return ROOT + path


def read(path, default=''):
    try:
        with open(p(path), encoding='utf-8', errors='replace') as f:
            return f.read()
    except OSError:
        return default


def write(path, text, mode=0o644):
    """Writes PATH whole or not at all (a temporary file renamed over it)."""
    full = p(path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    tmp = '%s.%d.tmp' % (full, os.getpid())
    with open(tmp, 'w', encoding='utf-8') as f:
        f.write(text)
    os.chmod(tmp, mode)
    os.replace(tmp, full)


def say(*args):
    print(*args, file=sys.stderr, flush=True)


# ---------------------------------------------------------------- the table

def load_table():
    with open(TABLE, encoding='utf-8') as f:
        table = json.load(f)
    table['libraries_by_id'] = {lib['id']: lib for lib in table['libraries']}
    return table


def atr_bytes(text):
    return bytes(int(x, 16) for x in re.split(r'[:\s]+', text.strip()) if x)


def atr_matches(atr, entry):
    """OpenSC's _sc_match_atr: the same length, and equal under the mask (all bits when there is none)."""
    value = atr_bytes(entry['value'])
    mask = atr_bytes(entry['mask']) if entry.get('mask') else b'\xff' * len(value)
    if len(atr) != len(value) or len(mask) != len(value):
        return False
    return all((a & m) == (v & m) for a, v, m in zip(atr, value, mask))


def token_for_atr(table, atr):
    for token in table['tokens']:
        if any(atr_matches(atr, e) for e in token.get('atr', [])):
            return token
    return None


def token_for_usb(table, usb_id):
    for token in table['tokens']:
        if usb_id in token.get('usb', []):
            return token
    return None


# ---------------------------------------------------------------- USB (sysfs; umockdev replaces /sys for tests)

def usb_devices():
    out = []
    for d in sorted(glob.glob(os.path.join(SYSFS, 'bus/usb/devices/*'))):
        try:
            with open(os.path.join(d, 'idVendor')) as f:
                vendor = f.read().strip().lower()
            with open(os.path.join(d, 'idProduct')) as f:
                product = f.read().strip().lower()
        except OSError:
            continue
        name = ''
        for attr in ('manufacturer', 'product'):
            try:
                with open(os.path.join(d, attr), errors='replace') as f:
                    name = (name + ' ' + f.read().strip()).strip()
            except OSError:
                pass
        ccid = False
        for intf in glob.glob(d + ':*') + glob.glob(os.path.join(d, os.path.basename(d) + ':*')):
            try:
                with open(os.path.join(intf, 'bInterfaceClass')) as f:
                    ccid = ccid or f.read().strip().lower() == '0b'
            except OSError:
                pass
        out.append({'usb': vendor + ':' + product, 'name': name, 'ccid': ccid, 'path': os.path.basename(d)})
    return out


# ---------------------------------------------------------------- PC/SC, read-only (no SCardConnect)

SCARD_SCOPE_SYSTEM = 2
SCARD_STATE_UNAWARE, SCARD_STATE_CHANGED, SCARD_STATE_EMPTY, SCARD_STATE_PRESENT, SCARD_STATE_MUTE = 0, 2, 0x10, 0x20, 0x200
SCARD_E_TIMEOUT, SCARD_E_NO_SERVICE, SCARD_E_NO_READERS_AVAILABLE = 0x8010000A, 0x8010001D, 0x8010002E
INFINITE = 0xFFFFFFFF
PNP = b'\\\\?PnP?\\Notification'


class ReaderState(ctypes.Structure):
    # pcsc-lite's SCARD_READERSTATE on Linux (not packed; DWORD is unsigned long, MAX_ATR_SIZE 33)
    _fields_ = [('szReader', ctypes.c_char_p), ('pvUserData', ctypes.c_void_p), ('dwCurrentState', ctypes.c_ulong),
                ('dwEventState', ctypes.c_ulong), ('cbAtr', ctypes.c_ulong), ('rgbAtr', ctypes.c_ubyte * 33)]


class PCSC:
    def __init__(self):
        self.lib = ctypes.CDLL('libpcsclite.so.1')
        self.lib.SCardEstablishContext.restype = ctypes.c_long
        self.lib.SCardListReaders.restype = ctypes.c_long
        self.lib.SCardGetStatusChange.restype = ctypes.c_long
        self.lib.SCardReleaseContext.restype = ctypes.c_long
        self.ctx = ctypes.c_long()
        rv = self.lib.SCardEstablishContext(ctypes.c_ulong(SCARD_SCOPE_SYSTEM), None, None, ctypes.byref(self.ctx))
        if rv & 0xFFFFFFFF:
            raise OSError('SCardEstablishContext: 0x%08X' % (rv & 0xFFFFFFFF))

    def close(self):
        self.lib.SCardReleaseContext(self.ctx)

    def names(self):
        size = ctypes.c_ulong(0)
        rv = self.lib.SCardListReaders(self.ctx, None, None, ctypes.byref(size)) & 0xFFFFFFFF
        if rv == SCARD_E_NO_READERS_AVAILABLE:
            return []
        if rv:
            raise OSError('SCardListReaders: 0x%08X' % rv)
        buf = ctypes.create_string_buffer(size.value)
        rv = self.lib.SCardListReaders(self.ctx, None, buf, ctypes.byref(size)) & 0xFFFFFFFF
        if rv == SCARD_E_NO_READERS_AVAILABLE:
            return []
        if rv:
            raise OSError('SCardListReaders: 0x%08X' % rv)
        return [n for n in buf.raw[:size.value].split(b'\0') if n]

    def status(self, names, current=None, timeout=0):
        """Each reader's state and the card's answer to reset, as PC/SC reports them, without connecting."""
        states = (ReaderState * len(names))()
        for i, n in enumerate(names):
            states[i].szReader = n
            states[i].dwCurrentState = (current or {}).get(n, SCARD_STATE_UNAWARE)
        rv = self.lib.SCardGetStatusChange(self.ctx, ctypes.c_ulong(timeout), states, ctypes.c_ulong(len(names))) & 0xFFFFFFFF
        if rv == SCARD_E_TIMEOUT:
            return None
        if rv:
            raise OSError('SCardGetStatusChange: 0x%08X' % rv)
        return [(s.szReader, s.dwEventState, bytes(s.rgbAtr[:s.cbAtr])) for s in states]


def pcsc_readers(expect=0, wait=0):
    """[{name, card, atr}] and an error text (pcscd absent is not an error: no readers). With WAIT, waits for PC/SC's
    plug and play notification until EXPECT readers are listed (a reader that udev just added) or the time is up."""
    fixture = os.environ.get('SPARKY_PKCS11_PCSC')
    if fixture:
        with open(fixture) as f:
            return [{'name': r['name'], 'card': bool(r.get('atr')), 'atr': r.get('atr', '')} for r in json.load(f)], ''
    try:
        pcsc = PCSC()
    except OSError as error:
        return [], str(error)
    try:
        deadline = time.monotonic() + wait
        names = pcsc.names()
        while len(names) < expect and time.monotonic() < deadline:
            left = max(1, int((deadline - time.monotonic()) * 1000))
            st = pcsc.status([PNP], {PNP: len(names) << 16}, timeout=left)
            names = pcsc.names()
            if st is None:
                break
        out = []
        for name, state, atr in (pcsc.status(names) or []) if names else []:
            card = bool(state & SCARD_STATE_PRESENT) and not state & SCARD_STATE_MUTE
            out.append({'name': name.decode(errors='replace'), 'card': card,
                        'atr': ':'.join('%02X' % b for b in atr) if card else ''})
        return out, ''
    except OSError as error:
        return [], str(error)
    finally:
        pcsc.close()


# ---------------------------------------------------------------- libraries

def expand(pattern):
    return pattern.replace('{multiarch}', MULTIARCH)


def installed_libraries(table):
    """{id: path} of the table's libraries that are installed."""
    found = {}
    for lib in table['libraries']:
        for pattern in lib['files']:
            hits = sorted(glob.glob(p(expand(pattern))))
            hits = [h for h in hits if os.path.isfile(h)]
            if hits:
                found[lib['id']] = hits[0][len(ROOT):]
                break
    return found


def same_file(a, b):
    try:
        return os.path.realpath(p(a)) == os.path.realpath(p(b))
    except OSError:
        return False


def p11_modules():
    """Every module p11-kit's configuration registers: [{file, name, module, path, ours, trust}]."""
    out = []
    for d in P11_DIRS:
        for f in sorted(glob.glob(p(d) + '/*.module')):
            conf = {}
            for line in read(f[len(ROOT):]).splitlines():
                if ':' in line and not line.lstrip().startswith('#'):
                    k, v = line.split(':', 1)
                    conf[k.strip()] = v.strip()
            module = conf.get('module', '')
            if not module:
                continue
            path = module if module.startswith('/') else '/usr/lib/%s/pkcs11/%s' % (MULTIARCH, module)
            out.append({'file': f[len(ROOT):], 'name': os.path.basename(f)[:-len('.module')], 'module': module,
                        'path': path, 'ours': f[len(ROOT):] == OUR_MODULE,
                        'trust': conf.get('trust-policy', 'no').lower() == 'yes'})
    return out


def is_library(path):
    try:
        with open(p(path), 'rb') as f:
            return path.startswith('/') and os.path.isfile(p(path)) and f.read(4) == b'\x7fELF'
    except OSError:
        return False


def environment_file(path):
    """The VAR=value lines of a systemd EnvironmentFile (quotes taken off)."""
    values = {}
    for line in read(path).splitlines():
        line = line.strip()
        if '=' in line and not line.startswith('#'):
            k, v = line.split('=', 1)
            values[k.strip()] = v.strip().strip('"').strip("'")
    return values


def read_choice():
    for line in read(CHOICE).splitlines():
        if line.startswith('choice='):
            value = line[len('choice='):].strip()
            if value == 'auto' or value.startswith('library:') or value.startswith('path:'):
                return value
    return 'auto'


# ---------------------------------------------------------------- what is there

def gather(table, wait=0):
    usb = usb_devices()
    ccid = [d for d in usb if d['ccid']]
    readers, pcsc_error = pcsc_readers(expect=len(ccid), wait=wait)
    tokens = []
    unknown_cards = []
    seen_usb = set()
    for r in readers:
        if not r['card']:
            continue
        token = token_for_atr(table, atr_bytes(r['atr']))
        if token:
            tokens.append({'id': token['id'], 'name': token['name'], 'icp': token.get('icp', False),
                           'reader': r['name'], 'atr': r['atr'], 'by': 'atr'})
            seen_usb.update(token.get('usb', []))
        else:
            unknown_cards.append({'reader': r['name'], 'atr': r['atr']})
    # a USB id stands in for the answer to reset only when PC/SC lists no reader (no pcscd, no reader driver): one id
    # can carry tokens of different kinds (0529:0620 is used by Java Card and IDPrime eTokens)
    for d in usb if not readers else []:
        token = token_for_usb(table, d['usb'])
        if token and d['usb'] not in seen_usb and not any(t['id'] == token['id'] for t in tokens):
            tokens.append({'id': token['id'], 'name': token['name'], 'icp': token.get('icp', False),
                           'reader': d['name'], 'usb': d['usb'], 'by': 'usb'})
    tokens.sort(key=lambda t: not t['icp'])
    found = installed_libraries(table)
    modules = p11_modules()
    hand = environment_file(DEFAULT_FILE).get('PKCS11_LIB', '')
    daemon_unit = any(os.path.exists(p(d + '/' + DAEMON_UNIT)) for d in ('/usr/lib/systemd/system', '/lib/systemd/system', '/etc/systemd/system'))
    return {'usb': usb, 'readers': readers, 'pcsc_error': pcsc_error, 'tokens': tokens,
            'unknown_cards': unknown_cards, 'installed': found, 'modules': modules,
            'hand': hand if hand and hand not in PACKAGED_DEFAULTS else '',
            'default_file': os.path.exists(p(DEFAULT_FILE)), 'choice': read_choice(),
            'last': read(LAST).strip(), 'daemon_installed': daemon_unit and os.path.exists(p(DAEMON))}


def decide(table, facts):
    """The library to serve and why: {path, id, source, reason, args, problems: [(key, message, args)]}."""
    libs = table['libraries_by_id']
    found = facts['installed']
    problems = []

    def lib_id(path):
        for i, f in found.items():
            if same_file(f, path):
                return i
        return ''

    def result(path, source, reason, *args):
        return {'path': path, 'id': lib_id(path) if path else '', 'source': source, 'reason': reason,
                'args': list(args), 'problems': problems}

    # a token whose library is missing is said whatever serves the rest, so the person knows what to install
    served = []
    for t in facts['tokens']:
        row = next(r for r in table['tokens'] if r['id'] == t['id'])
        have = [i for i in row['libraries'] if i in found]
        if have:
            served.append((t, have[0]))
        else:
            first = libs[row['libraries'][0]]
            offered = first.get('offered', {})
            problems.append(('pkcs11-token-' + t['id'], M_TOKEN_LIBRARY,
                             [t['name'], first['name'], first['maker'], offered.get('version', '-'),
                              offered.get('by', first['maker']), '%.1f MB' % (offered.get('size', 0) / 1e6)]))

    if facts['hand']:
        if is_library(facts['hand']):
            return result(facts['hand'], 'hand', 'hand', DEFAULT_FILE)
        problems.append(('pkcs11-hand-missing', M_HAND_MISSING, [facts['hand']]))
        return result('', 'hand', 'hand-missing', facts['hand'])
    choice = facts['choice']
    if choice.startswith('path:') or choice.startswith('library:'):
        value = choice.split(':', 1)[1]
        path = found.get(value, '') if choice.startswith('library:') else value
        name = libs[value]['name'] if choice.startswith('library:') and value in libs else value
        if path and is_library(path):
            return result(path, 'choice', 'chosen', name)
        problems.append(('pkcs11-chosen-missing', M_CHOSEN_MISSING, [name]))
        return result('', 'choice', 'chosen-missing', name)
    if served:
        token, i = served[0]
        return result(found[i], 'auto', 'token', token['name'], libs[i]['name'])
    if facts['tokens']:
        # known tokens are connected and none has its library: nothing else is served in their place
        return result('', 'auto', 'token-library-missing', facts['tokens'][0]['name'])
    if facts['unknown_cards'] and 'opensc' in found:
        return result(found['opensc'], 'auto', 'card', facts['unknown_cards'][0]['reader'])
    if facts['last'] and is_library(facts['last']):
        return result(facts['last'], 'auto', 'last')
    readers = facts['readers'] or [d for d in facts['usb'] if d['ccid']]
    if readers and 'opensc' in found:
        return result(found['opensc'], 'auto', 'reader')
    if 'softhsm' in found:
        return result(found['softhsm'], 'auto', 'softhsm')
    return result('', 'auto', 'nothing')


# ---------------------------------------------------------------- the engine

def engine_keep(key, message, args, repair=None, actions=None):
    if os.environ.get('SPARKY_PKCS11_NO_ENGINE'):
        print('engine keep', key, message, json.dumps(args, ensure_ascii=False),
              'repair=' + json.dumps(repair), 'actions=' + json.dumps(actions, ensure_ascii=False))
        return
    try:
        import sparky_stereo_problems as problems
        problems.keep(PKG, key, message, [str(a) for a in args], repair=repair, actions=actions)
    except Exception as error:  # the engine missing or refusing is said, never hidden
        say('sparky-stereo-pkcs11: could not keep the problem %s: %s' % (key, error))


def engine_text(message, args=()):
    """MESSAGE of the package in the person's language (the engine renders its catalogs in gettext's order)."""
    if os.environ.get('SPARKY_PKCS11_NO_ENGINE'):
        return 'engine text %s %s' % (message, json.dumps([str(a) for a in args], ensure_ascii=False))
    try:
        import sparky_stereo_problems as problems
        return problems.render(PKG, message, [str(a) for a in args])['text']
    except Exception as error:  # the engine missing: said, with what could not be rendered
        return 'sparky-stereo-pkcs11: %s %s (%s)' % (message, ' '.join(str(a) for a in args), error)


def remedy(key):
    """What ends each problem, as (repair, actions) (row 1024). A problem keeps a repair only when --apply can end the
    cause it reports: a registration with p11-kit or a start of pkcs11-daemon that failed is tried again. A token whose
    maker's software is missing is finished by the person, who installs it with their own password in Sparky CA's
    Token software tab (Daniel, 2026-11-29: "provide a per token installer tab inside sparky-ca"), so its button takes
    them there, at that token's row; a chosen library that is gone and a token service with nothing to serve are
    settled on the Tokens and Smart Cards page; a PKCS11_LIB the person wrote by hand is their own file, which its
    text names and nothing of ours changes."""
    if key.startswith('pkcs11-token-'):
        token = key[len('pkcs11-token-'):]
        return None, [{'id': 'token-software', 'label': [M_INSTALL_SOFTWARE],
                       'command': ['systemsettings', TOKENS_PAGE, '--args', 'software ' + token]}]
    if key in ('pkcs11-chosen-missing', 'pkcs11-nothing'):
        return None, [{'id': 'tokens-page', 'label': [M_OPEN_TOKENS], 'command': ['systemsettings', TOKENS_PAGE]}]
    if key == 'pkcs11-hand-missing':
        return None, None
    return [[SELF, '--apply']], None


def engine_clear(key):
    if os.environ.get('SPARKY_PKCS11_NO_ENGINE'):
        print('engine clear', key)
        return
    try:
        import sparky_stereo_problems as problems
        problems.clear(PKG, key)
    except Exception as error:
        say('sparky-stereo-pkcs11: could not clear the problem %s: %s' % (key, error))


def kept_keys():
    store = p('/var/lib/sparky-stereo-problems')
    return [os.path.basename(f)[len(PKG) + 1:-5] for f in glob.glob(store + '/%s_pkcs11-*.json' % PKG)]


# ---------------------------------------------------------------- p11-kit

def register(decision):
    """The chosen library reaches p11-kit: our module file when no module file names it yet, none otherwise. A file
    of our name that the person changed is theirs and is left."""
    path = decision['path']
    modules = [m for m in p11_modules() if not m['ours']]
    ours = os.path.exists(p(OUR_MODULE))
    text = read(OUR_MODULE)
    ours_by_hand = ours and hashlib.sha256(text.encode()).hexdigest() != read(OUR_MODULE_SUM).strip()
    if ours_by_hand:
        return 'by-hand'
    wanted = path and not any(same_file(m['path'], path) for m in modules) \
        and not os.path.basename(path).startswith('p11-kit-proxy')
    try:
        if wanted:
            new = ('# Written by sparky-stereo-pkcs11 (sparky-stereo-hardware): the library chosen in System Settings,\n'
                   '# Security Tokens. Edit it and it is yours: it is not written again.\n'
                   'module: %s\n' % path)
            if new != text:
                write(OUR_MODULE, new)
                write(OUR_MODULE_SUM, hashlib.sha256(new.encode()).hexdigest() + '\n')
            engine_clear('pkcs11-register')
            return 'registered'
        if ours:
            os.remove(p(OUR_MODULE))
            try:
                os.remove(p(OUR_MODULE_SUM))
            except OSError:
                pass
        engine_clear('pkcs11-register')
        return 'already' if path else 'none'
    except OSError as error:
        decision['register_error'] = [path, error.strerror or str(error)]
        engine_keep('pkcs11-register', M_REGISTER, decision['register_error'], *remedy('pkcs11-register'))
        return 'failed'


# ---------------------------------------------------------------- pkcs11-daemon

def systemctl(*args):
    try:
        done = subprocess.run(['systemctl'] + list(args), capture_output=True, text=True, timeout=60)
        return done.returncode, (done.stderr or done.stdout).strip()
    except (OSError, subprocess.SubprocessError) as error:
        return 127, str(error)


def daemon_state():
    code, out = systemctl('show', DAEMON_UNIT, '-p', 'ActiveState', '-p', 'UnitFileState', '--value')
    lines = out.splitlines() if code == 0 else []
    return (lines[0] if lines else 'unknown'), (lines[1] if len(lines) > 1 else 'unknown')


def keep_problems(table, facts, decision):
    """Keeps this decision's problems and clears the ones that are gone."""
    wanted = {key: (message, args) for key, message, args in decision['problems']}
    if decision['reason'] == 'nothing' and facts['daemon_installed'] and os.path.isdir(p('/run/systemd/system')):
        active, enabled = daemon_state()
        if enabled in ('enabled', 'enabled-runtime', 'static', 'alias'):
            wanted['pkcs11-nothing'] = (M_NOTHING, [])
    for key, (message, args) in wanted.items():
        engine_keep(key, message, args, *remedy(key))
    for key in kept_keys():
        if key not in wanted and key not in ('pkcs11-register', 'pkcs11-daemon'):
            engine_clear(key)
    return wanted


def state_write(facts, decision, extra=None):
    old = {}
    try:
        old = json.loads(read(STATE) or '{}')
    except ValueError:
        pass
    state = {'time': int(time.time()), 'library': decision['path'], 'id': decision['id'], 'source': decision['source'],
             'reason': decision['reason'], 'args': decision['args'],
             'tokens': facts['tokens'], 'daemon_library': old.get('daemon_library', '')}
    state.update(extra or {})
    write(STATE, json.dumps(state, ensure_ascii=False, indent=1) + '\n')
    return state


def apply(wait=0, quiet=False):
    table = load_table()
    facts = gather(table, wait=wait)
    decision = decide(table, facts)
    if os.geteuid() != 0 and not ROOT:
        say('sparky-stereo-pkcs11 --apply: root is needed (System Settings, Security Tokens, asks through polkit)')
        return 1
    state = state_write(facts, decision)
    if decision['source'] == 'auto' and decision['reason'] == 'token':
        write(LAST, decision['path'] + '\n')
    registration = register(decision)
    kept = keep_problems(table, facts, decision)
    # pkcs11-daemon is started, restarted or stopped only where systemd runs (not in a chroot, an installer or a container)
    if facts['daemon_installed'] and not ROOT and os.path.isdir('/run/systemd/system'):
        active, enabled = daemon_state()
        running = state.get('daemon_library', '')
        if active in ('active', 'activating', 'reloading'):
            if not decision['path']:
                code, out = systemctl('stop', '--no-block', DAEMON_UNIT)
            elif not same_file(running, decision['path']):
                code, out = systemctl('try-restart', '--no-block', DAEMON_UNIT)
            else:
                code, out = 0, ''
        elif decision['path'] and enabled in ('enabled', 'enabled-runtime', 'static', 'alias'):
            code, out = systemctl('start', '--no-block', DAEMON_UNIT)
        else:
            code, out = 0, ''
        if code:
            engine_keep('pkcs11-daemon', M_DAEMON, [decision['path'] or '-', out], *remedy('pkcs11-daemon'))
            kept['pkcs11-daemon'] = (M_DAEMON, [decision['path'] or '-', out])
        else:
            engine_clear('pkcs11-daemon')
    if registration == 'failed':
        kept['pkcs11-register'] = (M_REGISTER, decision['register_error'])
    if not quiet:
        # what a person reads, also on the Problems page when this runs as a repair: sentences in their language that
        # say what is used and, for each problem left, what failed and what to do (row 1024: 0.1.51 printed
        # "no library (auto, token-library-missing) p11-kit: none")
        lib = table['libraries_by_id'].get(decision['id'], {})
        say(engine_text(M_IN_USE, [lib.get('name') or decision['path']]) if decision['path'] else engine_text(M_NONE_IN_USE))
        for key in sorted(kept):
            say(engine_text(*kept[key]))
    return 0


def daemon_condition():
    table = load_table()
    facts = gather(table, wait=5)
    decision = decide(table, facts)
    state_write(facts, decision)
    keep_problems(table, facts, decision)
    if decision['path']:
        return 0
    say('pkcs11-daemon: no library to serve (%s %s): not started; see sparky-stereo-pkcs11 --list'
        % (decision['reason'], ' '.join(decision['args'])))
    return 1


def exec_daemon():
    table = load_table()
    facts = gather(table, wait=5)
    decision = decide(table, facts)
    if not decision['path']:
        say('pkcs11-daemon: no library to serve (%s)' % decision['reason'])
        return 1
    state_write(facts, decision, {'daemon_library': decision['path']})
    say('pkcs11-daemon serves %s (%s: %s %s)' % (decision['path'], decision['source'], decision['reason'],
                                                ' '.join(decision['args'])))
    sys.stdout.flush()
    os.execv(DAEMON, ['pkcs11-daemon', decision['path']])


def watch():
    """Applies again when PC/SC reports a card inserted or removed, or a reader added or removed; ends when no
    reader is left (udev starts it again with the next reader)."""
    try:
        pcsc = PCSC()
    except OSError as error:
        say('sparky-stereo-pkcs11 --watch: %s' % error)
        return 0
    try:
        current = {}
        while True:
            names = pcsc.names()
            if not names:
                return 0
            watched = names + [PNP]
            current.setdefault(PNP, len(names) << 16)
            st = pcsc.status(watched, current, timeout=INFINITE)
            if st is None:
                continue
            changed = False
            for name, state, _ in st:
                if state & SCARD_STATE_CHANGED:
                    changed = True
                current[name] = state & ~SCARD_STATE_CHANGED
            current[PNP] = len(pcsc.names()) << 16
            if changed:
                apply(quiet=False)
    except OSError as error:
        say('sparky-stereo-pkcs11 --watch: %s' % error)
        return 0
    finally:
        pcsc.close()


# ---------------------------------------------------------------- slots, read-only

class Version(ctypes.Structure):
    _fields_ = [('major', ctypes.c_ubyte), ('minor', ctypes.c_ubyte)]


class Info(ctypes.Structure):
    _fields_ = [('cryptokiVersion', Version), ('manufacturerID', ctypes.c_char * 32), ('flags', ctypes.c_ulong),
                ('libraryDescription', ctypes.c_char * 32), ('libraryVersion', Version)]


class SlotInfo(ctypes.Structure):
    _fields_ = [('slotDescription', ctypes.c_char * 64), ('manufacturerID', ctypes.c_char * 32),
                ('flags', ctypes.c_ulong), ('hardwareVersion', Version), ('firmwareVersion', Version)]


class TokenInfo(ctypes.Structure):
    _fields_ = [('label', ctypes.c_char * 32), ('manufacturerID', ctypes.c_char * 32), ('model', ctypes.c_char * 16),
                ('serialNumber', ctypes.c_char * 16), ('flags', ctypes.c_ulong)] + \
               [(n, ctypes.c_ulong) for n in ('ulMaxSessionCount', 'ulSessionCount', 'ulMaxRwSessionCount',
                                             'ulRwSessionCount', 'ulMaxPinLen', 'ulMinPinLen', 'ulTotalPublicMemory',
                                             'ulFreePublicMemory', 'ulTotalPrivateMemory', 'ulFreePrivateMemory')] + \
               [('hardwareVersion', Version), ('firmwareVersion', Version), ('utcTime', ctypes.c_char * 16)]


RV = ctypes.c_ulong
# the head of CK_FUNCTION_LIST (PKCS #11 base 3.0, 5.12, in the order of the specification): only these entries are
# declared, so C_OpenSession, C_Login and every later function are never reached from here
FN_INITIALIZE = ctypes.CFUNCTYPE(RV, ctypes.c_void_p)
FN_FINALIZE = ctypes.CFUNCTYPE(RV, ctypes.c_void_p)
FN_GETINFO = ctypes.CFUNCTYPE(RV, ctypes.POINTER(Info))
FN_GETSLOTLIST = ctypes.CFUNCTYPE(RV, ctypes.c_ubyte, ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_ulong))
FN_GETSLOTINFO = ctypes.CFUNCTYPE(RV, ctypes.c_ulong, ctypes.POINTER(SlotInfo))
FN_GETTOKENINFO = ctypes.CFUNCTYPE(RV, ctypes.c_ulong, ctypes.POINTER(TokenInfo))


class FunctionListHead(ctypes.Structure):
    _fields_ = [('version', Version), ('C_Initialize', FN_INITIALIZE), ('C_Finalize', FN_FINALIZE),
                ('C_GetInfo', FN_GETINFO), ('C_GetFunctionList', ctypes.c_void_p), ('C_GetSlotList', FN_GETSLOTLIST),
                ('C_GetSlotInfo', FN_GETSLOTINFO), ('C_GetTokenInfo', FN_GETTOKENINFO)]


CKF_TOKEN_PRESENT = 0x1
TOKEN_FLAGS = {0x4: 'login required', 0x8: 'PIN initialized', 0x100: 'protected authentication path',
               0x400: 'token initialized', 0x10000: 'user PIN count low', 0x20000: 'user PIN final try',
               0x40000: 'user PIN locked'}
CKR_TOKEN_NOT_RECOGNIZED = 0xE1


def text(field):
    return field.decode('utf-8', 'replace').rstrip(' \0')


def slots_child(library):
    """Prints the slot list through LIBRARY as JSON. Runs in a process of its own (a library that crashes takes only
    this process with it)."""
    lib = ctypes.CDLL(library)
    get = lib.C_GetFunctionList
    get.restype = RV
    head = ctypes.POINTER(FunctionListHead)()
    rv = get(ctypes.byref(head))
    if rv:
        print(json.dumps({'error': 'C_GetFunctionList 0x%X' % rv}))
        return 1
    f = head.contents
    rv = f.C_Initialize(None)
    if rv and rv != 0x191:  # CKR_CRYPTOKI_ALREADY_INITIALIZED
        print(json.dumps({'error': 'C_Initialize 0x%X' % rv}))
        return 1
    out = {'library': library, 'slots': []}
    try:
        info = Info()
        if not f.C_GetInfo(ctypes.byref(info)):
            out['manufacturer'] = text(info.manufacturerID)
            out['description'] = text(info.libraryDescription)
            out['version'] = '%d.%d' % (info.libraryVersion.major, info.libraryVersion.minor)
        count = ctypes.c_ulong(0)
        rv = f.C_GetSlotList(0, None, ctypes.byref(count))
        if rv:
            out['error'] = 'C_GetSlotList 0x%X' % rv
            return 1
        ids = (ctypes.c_ulong * max(count.value, 1))()
        rv = f.C_GetSlotList(0, ids, ctypes.byref(count))
        if rv:
            out['error'] = 'C_GetSlotList 0x%X' % rv
            return 1
        for i in range(count.value):
            slot = {'id': ids[i]}
            si = SlotInfo()
            if not f.C_GetSlotInfo(ids[i], ctypes.byref(si)):
                slot['description'] = text(si.slotDescription)
                slot['token_present'] = bool(si.flags & CKF_TOKEN_PRESENT)
            if slot.get('token_present'):
                ti = TokenInfo()
                rv = f.C_GetTokenInfo(ids[i], ctypes.byref(ti))
                if rv == CKR_TOKEN_NOT_RECOGNIZED:
                    slot['token'] = {'recognized': False}
                elif rv:
                    slot['token'] = {'error': 'C_GetTokenInfo 0x%X' % rv}
                else:
                    slot['token'] = {'recognized': True, 'label': text(ti.label), 'manufacturer': text(ti.manufacturerID),
                                     'model': text(ti.model),
                                     'flags': [n for b, n in sorted(TOKEN_FLAGS.items()) if ti.flags & b]}
            out['slots'].append(slot)
        return 0
    finally:
        f.C_Finalize(None)
        print(json.dumps(out, ensure_ascii=False))


def slots(library, daemon=False, timeout=30):
    env = dict(os.environ)
    target = library
    if daemon:
        conf = environment_file(DEFAULT_FILE)
        # Debian's libpkcs11-proxy0 installs its client in /usr/lib, not in the multiarch folder
        candidates = sorted(glob.glob(p('/usr/lib/libpkcs11-proxy.so.0')) + glob.glob(p('/usr/lib/%s/libpkcs11-proxy.so.0' % MULTIARCH)))
        if not candidates:
            return {'error': 'libpkcs11-proxy0 is not installed', 'library': library}
        target = candidates[0][len(ROOT):]
        env['PKCS11_PROXY_SOCKET'] = conf.get('PKCS11_DAEMON_SOCKET', 'tls://[::1]:2345')
        if conf.get('PKCS11_PROXY_TLS_PSK_FILE'):
            env['PKCS11_PROXY_TLS_PSK_FILE'] = conf['PKCS11_PROXY_TLS_PSK_FILE']
    me = os.path.abspath(__file__)
    try:
        done = subprocess.run([sys.executable, '-I', me, '--slots-child', p(target)], capture_output=True, text=True,
                              timeout=timeout, env=env)
    except subprocess.TimeoutExpired:
        return {'error': 'no answer in %d s' % timeout, 'library': library}
    lines = [line for line in done.stdout.splitlines() if line.startswith('{')]
    if not lines:
        return {'error': 'exit status %d: %s' % (done.returncode, done.stderr.strip()[-300:]), 'library': library}
    result = json.loads(lines[-1])
    result['library'] = library
    result['through'] = 'pkcs11-daemon' if daemon else 'library'
    return result


# ---------------------------------------------------------------- the report

def report(probe=False):
    table = load_table()
    facts = gather(table, wait=0)
    decision = decide(table, facts)
    libs = []
    for lib in table['libraries']:
        path = facts['installed'].get(lib['id'], '')
        libs.append({'id': lib['id'], 'name': lib['name'], 'maker': lib['maker'], 'kind': lib['kind'],
                     'package': lib.get('package', ''), 'path': path, 'installed': bool(path),
                     'proxy': lib.get('proxy', False), 'software': lib.get('software', False),
                     'offered': lib.get('offered', {}), 'installer': lib.get('installer', ''), 'terms': lib.get('terms', ''),
                     'registered': bool(path) and any(same_file(m['path'], path) for m in facts['modules'])})
    known = {l['path'] for l in libs if l['path']}
    other = [m for m in facts['modules'] if not m['trust'] and not any(same_file(m['path'], k) for k in known)
             and os.path.exists(p(m['path']))]
    out = {'readers': facts['readers'], 'pcsc_error': facts['pcsc_error'], 'tokens': facts['tokens'],
           'unknown_cards': facts['unknown_cards'], 'libraries': libs,
           'other_modules': [{'name': m['name'], 'path': m['path'], 'file': m['file']} for m in other],
           'choice': facts['choice'], 'hand': facts['hand'], 'decision': {k: v for k, v in decision.items() if k != 'problems'},
           'problems': [{'key': k, 'message': m, 'args': a} for k, m, a in decision['problems']],
           'module_file': {'path': OUR_MODULE, 'exists': os.path.exists(p(OUR_MODULE)),
                           'by_hand': os.path.exists(p(OUR_MODULE)) and hashlib.sha256(read(OUR_MODULE).encode()).hexdigest() != read(OUR_MODULE_SUM).strip()},
           'daemon': {'installed': facts['daemon_installed']}}
    if facts['daemon_installed'] and not ROOT and os.path.isdir('/run/systemd/system'):
        active, enabled = daemon_state()
        try:
            state = json.loads(read(STATE) or '{}')
        except ValueError:
            state = {}
        out['daemon'].update({'active': active, 'enabled': enabled, 'library': state.get('daemon_library', '')})
    if probe:
        out['slots'] = [slots(l['path']) for l in libs if l['path'] and not l['software']] + \
                       [slots(m['path']) for m in other]
    return out


def print_report(out):
    print('Readers (PC/SC):' + ('' if out['readers'] else ' none' + (' (%s)' % out['pcsc_error'] if out['pcsc_error'] else '')))
    for r in out['readers']:
        print('  %s: %s' % (r['name'], ('card, answer to reset ' + r['atr']) if r['card'] else 'no card'))
    print('Known tokens:' + ('' if out['tokens'] else ' none'))
    for t in out['tokens']:
        print('  %s%s (%s %s)' % (t['name'], ', ICP-Brasil' if t['icp'] else '', 'by', t['by']))
    for c in out['unknown_cards']:
        print('  a card not in the table in %s (%s)' % (c['reader'], c['atr']))
    print('Libraries:')
    for l in out['libraries']:
        print('  %-30s %-28s %s%s' % (l['name'], l['maker'], l['path'] or 'not installed',
                                      ', registered in p11-kit' if l['registered'] else ''))
    for m in out['other_modules']:
        print('  %-30s %-28s %s (p11-kit: %s)' % (m['name'], '', m['path'], m['file']))
    d = out['decision']
    print('Choice: %s%s' % (out['choice'], (', set by hand in %s: %s' % (DEFAULT_FILE, out['hand'])) if out['hand'] else ''))
    print('Decided: %s (%s: %s %s)' % (d['path'] or 'no library', d['source'], d['reason'], ' '.join(d['args'])))
    for pr in out['problems']:
        print('Problem %s: %s %s' % (pr['key'], pr['message'], ' | '.join(pr['args'])))
    for s in out.get('slots', []):
        print('Slots through %s:%s' % (s.get('library'), (' ' + s['error']) if s.get('error') else ''))
        for slot in s.get('slots', []):
            tok = slot.get('token')
            if not slot.get('token_present'):
                what = 'no token'
            elif tok and tok.get('recognized'):
                what = 'token "%s" by %s, model %s (%s)' % (tok['label'], tok['manufacturer'], tok['model'], ', '.join(tok['flags']))
            elif tok and tok.get('recognized') is False:
                what = 'token not recognized'
            else:
                what = (tok or {}).get('error', '?')
            print('  slot %s %s: %s' % (slot['id'], slot.get('description', ''), what))


# ---------------------------------------------------------------- the choice

def set_choice(value):
    if os.geteuid() != 0 and not ROOT:
        say('sparky-stereo-pkcs11 --set: root is needed (pkexec sparky-stereo-pkcs11 --set ...)')
        return 1
    table = load_table()
    if not value or any(ord(c) < 0x20 or ord(c) == 0x7f for c in value):
        say('sparky-stereo-pkcs11 --set: the value holds a control character or is empty')
        return 2
    if value == 'auto':
        choice = 'auto'
    elif value in table['libraries_by_id']:
        if value not in installed_libraries(table):
            say('sparky-stereo-pkcs11 --set: %s is not installed' % table['libraries_by_id'][value]['name'])
            return 2
        choice = 'library:' + value
    elif value.startswith('/') and is_library(value):
        choice = 'path:' + os.path.normpath(value)
    else:
        say('sparky-stereo-pkcs11 --set: %s is neither auto, a library of the table nor an existing library file' % value)
        return 2
    write(CHOICE, '# Written by sparky-stereo-pkcs11: the PKCS#11 library chosen in System Settings, Security Tokens\nchoice=%s\n' % choice)
    apply(quiet=True)
    out = report()
    path = out['decision']['path']
    if path:
        through_daemon = False
        if out['daemon'].get('installed') and not ROOT and os.path.isdir('/run/systemd/system'):
            for _ in range(20):
                active, _enabled = daemon_state()
                try:
                    state = json.loads(read(STATE) or '{}')
                except ValueError:
                    state = {}
                if active == 'active' and same_file(state.get('daemon_library', ''), path):
                    through_daemon = True
                    break
                time.sleep(0.5)
        out['read_back'] = slots(path, daemon=through_daemon)
    print(json.dumps(out, ensure_ascii=False))
    return 0


def main(argv):
    as_json = '--json' in argv
    argv = [a for a in argv if a != '--json']
    if argv[:1] == ['--slots-child'] and len(argv) == 2:
        return slots_child(argv[1])
    if argv[:1] in (['--list'], ['--probe']):
        out = report(probe=argv[0] == '--probe')
        if as_json:
            print(json.dumps(out, ensure_ascii=False, indent=1))
        else:
            print_report(out)
        return 0
    if argv[:1] == ['--slots'] and len(argv) in (2, 3):
        result = slots(argv[1], daemon='--daemon' in argv)
        if as_json:
            print(json.dumps(result, ensure_ascii=False, indent=1))
        else:
            print_report({'readers': [], 'pcsc_error': '', 'tokens': [], 'unknown_cards': [], 'libraries': [],
                          'other_modules': [], 'choice': '', 'hand': '', 'problems': [],
                          'decision': {'path': '', 'source': '', 'reason': '', 'args': []}, 'slots': [result]})
        return 0 if not result.get('error') else 1
    if argv[:1] == ['--set'] and len(argv) == 2:
        return set_choice(argv[1])
    if argv[:1] == ['--apply']:
        wait = int(argv[argv.index('--wait') + 1]) if '--wait' in argv else 0
        return apply(wait=wait)
    if argv == ['--watch']:
        return watch()
    if argv == ['--daemon-condition']:
        return daemon_condition()
    if argv == ['--exec-daemon']:
        return exec_daemon()
    say(__doc__)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
