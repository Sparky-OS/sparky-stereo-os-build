#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
"""translations-parity.py [--pool REPO] [--stage DIR ...] [DEB ...] [--tsv FILE] [--faults FILE] [--only PKG,...]

Every binary package, every required language: how many of the edition's strings each language carries, and which
language carries fewer than the others. translations-shipped.py asks whether each catalogue patch of the build tree
reached its package; this asks the packages themselves whether their languages are equal, whatever the tree says.

A string is ours when it is in one of the edition's own packages (a source whose copyright names Daniel Ramos or the
edition, or whose name starts with sparky-stereo-, sparkyos- or stereo-), or when a patch adds it: a patch of the
package's own published source (debian/patches/series) or a catalogue patch in sparky-os/translations (and its
not-built folder). In a rebuilt package (an Original-Maintainer, or +stereo3dN or +sparkyN in the version) only those
added strings count; KDE's and Debian's own strings are their translators'.

What is read, from the installed payload of each .deb:
  mo       gettext catalogues, <root>/locale/<lang>/LC_MESSAGES/<domain>.mo and <dir>/<lang>.mo, by domain
  qm       Qt catalogues, <domain>_<lang>.qm, <lang>.qm and LC_MESSAGES/<domain>.qm (the installer's among them)
  lang     language folders: files named by the language (en, pl, ..., zh_TW), shell assignments, JSON, JS or PO
  desktop  Name[xx], Comment[xx] and the other localized keys of .desktop, .notifyrc, .directory and .actions files
  json     KDE plugin metadata (KPlugin Name[xx]) and JSON tables keyed by language ({"en": ..., "es": ...})
  xml      polkit .policy messages and AppStream metainfo by xml:lang
  lng      sView's numbered .lng files, one folder per language
Named as not read, never passed over: plugin metadata compiled into a .so, Fluent .ftl, compiled resources (.rcc),
package descriptions (the repository publishes no translation index).

A row fails when a required language lacks one of our strings that another required language (English included,
where English is a catalogue of its own) carries: so a language with fewer strings than the fullest always fails, and
so does one with as many but different strings. A carried string also fails when its placeholders (%1, %s, {name},
%(name)s) differ from the English, when its accelerator (&) is lost, or when it is the English itself while every
other language that carries it writes something else. Every failure is a row; nothing is a warning.

  --pool REPO    the published round (dists/SUITE/main/binary-{amd64,all}/Packages, source/Sources, Contents)
  --stage DIR    stage folders; a binary there replaces the pool's when its version is newer
  DEB ...        single .deb files, read as one more stage
  --tree DIR     the catalogue patches folder (default: ../translations beside this file)
  --tsv FILE     one row per package, resource and language set; --faults FILE one row per missing or wrong string
  --languages    comma-separated subset of the ten (default: all ten); --only PKG,... binary packages to read

Exit 0: every language carries every string. Exit 1: some row failed. Exit 2: an input could not be read."""
import argparse
import collections
import concurrent.futures
import fnmatch
import importlib.util
import io
import json
import lzma
import os
import re
import struct
import subprocess
import sys
import tarfile
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location('translations_shipped', HERE / 'translations-shipped.py')
shipped = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(shipped)
compare_versions = shipped.compare_versions
parse_po_flagged = shipped.parse_po_flagged

LANGS = ['en', 'pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW']
ALIASES = {'pt-BR': 'pt_BR', 'zh-CN': 'zh_CN', 'zh-TW': 'zh_TW', 'zh-Hans': 'zh_CN', 'zh-Hant': 'zh_TW',
           'zh_Hans': 'zh_CN', 'zh_Hant': 'zh_TW', 'zh-Hans-CN': 'zh_CN', 'zh-Hant-TW': 'zh_TW', 'pt_br': 'pt_BR',
           'zh_cn': 'zh_CN', 'zh_tw': 'zh_TW'}
CODE = r'(?:en|pl|pt_BR|pt-BR|fr|de|es|ja|ko|zh_CN|zh_TW|zh-CN|zh-TW)'
# sView's language folders (lang/<folder>/*.lng): the folder names its installer uses.
LNG_FOLDERS = {'english': 'en', 'polish': 'pl', 'polski': 'pl', 'portuguesebr': 'pt_BR', 'português (brasil)': 'pt_BR',
               'french': 'fr', 'français': 'fr', 'german': 'de', 'deutsch': 'de', 'spanish': 'es', 'español': 'es',
               'japanese': 'ja', '日本語': 'ja', 'korean': 'ko', '한국어': 'ko', 'chinese': 'zh_CN', 'chinesés': 'zh_CN',
               'chinese (simplified)': 'zh_CN', '简体中文': 'zh_CN', 'chinesetraditional': 'zh_TW',
               'chinese (traditional)': 'zh_TW', '繁體中文': 'zh_TW', 'chineset': 'zh_TW', 'chineses': 'zh_CN'}
TRANSLATABLE_DESKTOP = {'Name', 'GenericName', 'Comment', 'Keywords', 'X-KDE-Keywords', 'Description', 'Text',
                        'X-GNOME-FullName', 'X-KDE-Submenu'}
MAX_MEMBER = 40 * 1024 * 1024

# What is not ours although it sits in an edition package: (binary glob, resource glob, why). Each is printed.
NOT_OURS = [
    ('sparky-aptus-stereo-appcenter', 'lang:usr/share/sparky/sparky-aptus-stereo-appcenter/main/*',
     'Pawel Pijanowski\'s APTus AppCenter strings (2018), in his own languages; the edition adds none to this folder'),
    ('sparky-aptus-stereo-appcenter', 'lang:usr/lib/sparky-aptus-stereo-appcenter/main/lang/*',
     'Pawel Pijanowski\'s APTus AppCenter web strings, in his own languages'),
    ('sparky-stereo-grub-l10n', 'mo:usr/share/sparky-stereo-grub-l10n/*.mo',
     "GNU GRUB 2.14's own translations of its shell scripts' messages, carried as upstream wrote them (the package's README)"),
]
NOT_READ = {'.rcc': 'compiled Qt resources', '.ftl': 'Fluent catalogues'}


def norm_lang(code):
    code = ALIASES.get(code, code)
    return code if code in LANGS else None


# ---------------------------------------------------------------- catalogues

def read_mo(data):
    """{(ctxt or None, msgid): [msgstr, ...]} and {key: msgid_plural} of a compiled gettext catalogue."""
    magic = struct.unpack('<I', data[:4])[0]
    if magic == 0x950412de:
        fmt = '<'
    elif magic == 0xde120495:
        fmt = '>'
    else:
        raise ValueError('bad magic number')
    _ver, count, orig, trans = struct.unpack(fmt + '4I', data[4:20])
    charset = 'utf-8'
    out, plurals = {}, {}
    for i in range(count):
        ml, mo = struct.unpack(fmt + 'II', data[orig + 8 * i:orig + 8 * i + 8])
        tl, to = struct.unpack(fmt + 'II', data[trans + 8 * i:trans + 8 * i + 8])
        msg, tmsg = data[mo:mo + ml], data[to:to + tl]
        if ml == 0:
            m = re.search(rb'charset=([\w-]+)', tmsg)
            if m:
                charset = m.group(1).decode()
            continue
        msg = msg.decode(charset, 'replace')
        forms = tmsg.decode(charset, 'replace').split('\0')
        ctxt = None
        if '\x04' in msg:
            ctxt, msg = msg.split('\x04', 1)
        plural = None
        if '\0' in msg:
            msg, plural = msg.split('\0', 1)
        if any(forms):
            out[(ctxt, msg)] = forms
            if plural is not None:
                plurals[(ctxt, msg)] = plural
    return out, plurals


QM_MAGIC = bytes([0x3C, 0xB8, 0x64, 0x18, 0xCA, 0xEF, 0x9C, 0x95, 0xCD, 0x21, 0x1C, 0xBF, 0x60, 0xA1, 0xBD, 0xDD])


def read_qm(data):
    """{(context, source, comment): [translation, ...]} of a Qt catalogue (Qt's QTranslator file layout: magic, then
    tagged sections; the messages section 0x69 holds records of tagged fields ending with tag 1). A catalogue compiled
    without its source texts gives keys with source None."""
    if not data.startswith(QM_MAGIC):
        raise ValueError('bad magic number')
    pos = len(QM_MAGIC)
    messages = None
    while pos + 5 <= len(data):
        tag = data[pos]
        length = struct.unpack('>I', data[pos + 1:pos + 5])[0]
        if tag == 0x69:
            messages = data[pos + 5:pos + 5 + length]
        pos += 5 + length
    out = {}
    if messages is None:
        return out
    p = 0
    rec = {'tr': []}

    def blob():
        nonlocal p
        n = struct.unpack('>I', messages[p:p + 4])[0]
        p += 4
        if n == 0xFFFFFFFF:
            return None
        b = messages[p:p + n]
        p += n
        return b

    while p < len(messages):
        tag = messages[p]
        p += 1
        if tag == 1:
            if any(rec['tr']):
                key = (rec.get('ctx'), rec.get('src'), rec.get('cmt') or '')
                out[key] = rec['tr']
            rec = {'tr': []}
        elif tag == 3:
            b = blob()
            rec['tr'].append(b.decode('utf-16-be', 'replace') if b is not None else '')
        elif tag in (2, 4):
            b = blob()
            rec['src' if tag == 2 else 'ctx'] = b.decode('utf-16-be', 'replace') if b is not None else None
        elif tag == 5:
            p += 4
        elif tag in (6, 7, 8):
            b = blob()
            rec[{6: 'src', 7: 'ctx', 8: 'cmt'}[tag]] = b.decode('utf-8', 'replace') if b is not None else None
        elif tag == 9:
            pass
        else:
            raise ValueError(f'unknown message tag {tag}')
    return out


_SH_ASSIGN = re.compile(r'^\s*(?:export\s+|local\s+|readonly\s+|declare\s+(?:-\w+\s+)?)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$')
_JS_ASSIGN = re.compile(r'''^\s*(?:dict\.entries|\w+)((?:\[['"][^'"]+['"]\])+)\s*=\s*(.*?);?\s*$''')


def read_shell_lang(text):
    """{name: value} of a sourced language file (LOCALn="..."); multi-line quoted values are followed to their end."""
    out = {}
    lines = text.split('\n')
    i = 0
    while i < len(lines):
        m = _SH_ASSIGN.match(lines[i])
        if not m:
            i += 1
            continue
        name, rest = m.group(1), m.group(2)
        value = rest
        if rest[:1] in ('"', "'"):
            q = rest[0]
            body = rest[1:]
            while not _closes(body, q) and i + 1 < len(lines):
                i += 1
                body += '\n' + lines[i]
            value = body.rsplit(q, 1)[0] if q in body else body
        out[name] = value
        i += 1
    return out


def _closes(body, q):
    j = 0
    while j < len(body):
        if body[j] == '\\' and q == '"':
            j += 2
            continue
        if body[j] == q:
            return True
        j += 1
    return False


def read_js_lang(text):
    out = {}
    for line in text.split('\n'):
        m = _JS_ASSIGN.match(line)
        if m and not m.group(2).startswith('{}'):
            v = m.group(2).strip()
            if v[:1] in ('"', "'", '`'):
                v = v[1:-1] if len(v) > 1 and v[-1] == v[0] else v[1:]
            out[m.group(1)] = v
    return out


def flatten_json(obj, prefix=''):
    out = {}
    if isinstance(obj, dict):
        for k, v in obj.items():
            out.update(flatten_json(v, f'{prefix}/{k}' if prefix else str(k)))
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            out.update(flatten_json(v, f'{prefix}[{i}]'))
    elif isinstance(obj, str):
        out[prefix] = obj
    return out


def language_tables(obj, path='', found=None):
    """JSON objects keyed by language: {path: {lang: text}} where at least three keys are required languages."""
    if found is None:
        found = {}
    if isinstance(obj, dict):
        langs = {norm_lang(k): v for k, v in obj.items() if norm_lang(k)}
        if len(langs) >= 3 and all(isinstance(v, (str, list)) for v in langs.values()):
            found[path or '/'] = {k: (v if isinstance(v, str) else ' '.join(map(str, v))) for k, v in langs.items()}
        else:
            for k, v in obj.items():
                language_tables(v, f'{path}/{k}', found)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            language_tables(v, f'{path}[{i}]', found)
    return found


def read_po_text(text):
    out = {}
    for (ctxt, msgid), msgstr in shipped.parse_po(text).items():
        forms = msgstr.split('\0')
        if any(forms):
            out[(ctxt, msgid)] = forms
    return out


_LOC_KEY = re.compile(r'^([A-Za-z0-9-]+)\[([A-Za-z_@.-]+)\]$')


def read_ini_localized(text):
    """{(group, key): {lang or 'en': value}} for keys that have a localized form in a required language, plus their
    base value as English; also keys in TRANSLATABLE_DESKTOP that have none."""
    groups = collections.defaultdict(dict)
    group = ''
    for line in text.split('\n'):
        s = line.strip()
        if not s or s.startswith('#') or s.startswith(';'):
            continue
        if s.startswith('[') and s.endswith(']'):
            group = s[1:-1]
            continue
        if '=' not in s:
            continue
        k, v = s.split('=', 1)
        groups[group][k.strip()] = v.strip()
    out = {}
    for g, kv in groups.items():
        bases = {}
        localized = collections.defaultdict(dict)
        for k, v in kv.items():
            m = _LOC_KEY.match(k)
            if m:
                lang = norm_lang(m.group(2).split('.')[0].split('@')[0])
                localized[m.group(1)]['*'] = True
                if lang:
                    localized[m.group(1)][lang] = v
            else:
                bases[k] = v
        for k, v in bases.items():
            if k in localized or k in TRANSLATABLE_DESKTOP:
                d = {lg: val for lg, val in localized.get(k, {}).items() if lg != '*'}
                d['en'] = v
                out[(g, k)] = d
    return out


def read_kplugin_json(obj):
    """{('KPlugin', key): {lang: value}} for the localized keys of KDE plugin metadata."""
    out = {}

    def walk(o, where):
        if isinstance(o, dict):
            bases = {k: v for k, v in o.items() if isinstance(v, str) and not _LOC_KEY.match(k)}
            loc = collections.defaultdict(dict)
            for k, v in o.items():
                m = _LOC_KEY.match(k)
                if m and isinstance(v, str):
                    lang = norm_lang(m.group(2))
                    loc[m.group(1)]['*'] = True
                    if lang:
                        loc[m.group(1)][lang] = v
            for k, v in bases.items():
                if k in loc:
                    d = {lg: val for lg, val in loc[k].items() if lg != '*'}
                    d['en'] = v
                    out[(where, k)] = d
            for k, v in o.items():
                if isinstance(v, (dict, list)):
                    walk(v, f'{where}/{k}' if where else k)
        elif isinstance(o, list):
            for i, v in enumerate(o):
                walk(v, f'{where}[{i}]')

    walk(obj, '')
    return out


XML_LANG = '{http://www.w3.org/XML/1998/namespace}lang'


def read_xml_localized(data):
    """polkit .policy: (action id, message|description); metainfo: (component element path, position)."""
    root = ET.fromstring(data)
    out = collections.defaultdict(dict)
    if root.tag == 'policyconfig':
        for action in root.iter('action'):
            aid = action.get('id', '?')
            for el in action:
                if el.tag in ('message', 'description'):
                    lang = el.get(XML_LANG)
                    key = (aid, el.tag)
                    if lang is None:
                        out[key]['en'] = (el.text or '').strip()
                    elif norm_lang(lang):
                        out[key][norm_lang(lang)] = (el.text or '').strip()
        return dict(out)
    for el in root:
        if el.tag in ('name', 'summary'):
            lang = el.get(XML_LANG)
            key = (el.tag, '')
            target = 'en' if lang is None else norm_lang(lang)
            if target:
                out[key][target] = (el.text or '').strip()
        if el.tag == 'description':
            counters = collections.Counter()
            for p in el:
                lang = p.get(XML_LANG)
                target = 'en' if lang is None else norm_lang(lang)
                counters[lang] += 1
                if target:
                    out[('description', f'{p.tag}{counters[lang]}')][target] = ''.join(p.itertext()).strip()
    return {k: v for k, v in out.items() if len(v) > 1 or 'en' in v}


def read_lng(text):
    out = {}
    for line in text.split('\n'):
        m = re.match(r'^(\d+)=(.*?)\r?$', line)
        if m:
            out[m.group(1)] = m.group(2)
    return out


# ---------------------------------------------------------------- what a .deb holds

_MO = re.compile(r'^(?:\./)?(.*?/locale)/([^/]+)/LC_MESSAGES/([^/]+)\.(mo|qm)$')
_MO_FLAT = re.compile(rf'^(?:\./)?(.+)/({CODE})\.mo$')
_QM = re.compile(rf'^(?:\./)?(.*?)(?:[_.-]|/)({CODE})\.qm$')
# a language folder's file may carry a region where the program wants one (OBS: es-ES.ini, en-US.ini)
CODE_REGION = r'(?:pt[_-]BR|zh[_-](?:CN|TW)|(?:en|pl|fr|de|es|ja|ko)(?:[_-][A-Z]{2})?)'
_LANG_FILE = re.compile(rf'^(?:\./)?(.+)/({CODE_REGION})(\.json|\.js|\.sh|\.po|\.txt|\.lang|\.ini|\.conf)?$')
_LNG = re.compile(r'^(?:\./)?(.+)/lang/([^/]+)/([^/]+)\.lng$')
_SKIP_DIRS = ('usr/share/doc/', 'usr/share/man/', 'usr/share/help/', 'usr/share/info/', '/icons/', '/emoji/',
              '/keymaps/', '/flags/', '/maps/')


def classify(name):
    """(kind, resource name, lang or None) for a member worth reading, else None."""
    n = name[2:] if name.startswith('./') else name
    m = _MO.match(n)
    if m:
        lang = norm_lang(m.group(2))
        return ('mo' if m.group(4) == 'mo' else 'qm', f'{m.group(3)}', lang or ('~' + m.group(2)))
    if re.fullmatch(r'usr/share/doc/[^/]+/copyright', n):
        return ('copyright', n, None)
    if any(s in '/' + n for s in _SKIP_DIRS):
        return None
    m = _MO_FLAT.match(n)
    if m:
        return ('mo', m.group(1) + '/*.mo', norm_lang(m.group(2)))
    if n.endswith('.qm'):
        m = _QM.match(n)
        if m:
            return ('qm', m.group(1) + '*', norm_lang(m.group(2)))
        return ('qm', n, '~')
    m = _LNG.match(n)
    if m:
        return ('lng', f'{m.group(1)}/lang/*/{m.group(3)}', LNG_FOLDERS.get(m.group(2).lower(), '~' + m.group(2)))
    m = _LANG_FILE.match(n)
    if m:
        return ('lang', f'{m.group(1)}/*{m.group(3) or ""}', m.group(2))
    if re.search(r'\.(desktop|notifyrc|directory|actions)$', n):
        return ('desktop', n, None)
    if n.endswith('.policy') or re.search(r'(metainfo|appdata)\.xml$', n):
        return ('xml', n, None)
    if n.endswith('.json'):
        return ('json', n, None)
    for ext, why in NOT_READ.items():
        if n.endswith(ext):
            return ('notread', n, why)
    return None


def scan_deb(path):
    """(control fields, {(kind, resource): {lang: {key: value}}}, copyright text, notes) of one .deb."""
    control = {}
    out = subprocess.run(['dpkg-deb', '-f', str(path)], capture_output=True, text=True)
    if out.returncode:
        raise RuntimeError(f'{path}: dpkg-deb -f: {out.stderr.strip()}')
    key = None
    for line in out.stdout.split('\n'):
        if line[:1] in (' ', '\t'):
            continue
        if ':' in line:
            key, v = line.split(':', 1)
            control[key] = v.strip()
    res = collections.defaultdict(lambda: collections.defaultdict(dict))
    plurals = {}
    copyright_text = ''
    notes = []
    pending_lang = {}
    proc = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(path)], stdout=subprocess.PIPE)
    try:
        with tarfile.open(fileobj=proc.stdout, mode='r|') as tar:
            for m in tar:
                if not m.isfile():
                    continue
                c = classify(m.name)
                if c is None:
                    continue
                kind, rname, lang = c
                if kind == 'notread':
                    notes.append(f'not read: {m.name.removeprefix("./")} ({lang})')
                    continue
                if m.size > MAX_MEMBER:
                    notes.append(f'not read: {m.name} is {m.size} bytes')
                    continue
                data = tar.extractfile(m).read()
                try:
                    if kind == 'copyright':
                        if not copyright_text:
                            copyright_text = data.decode('utf-8', 'replace')
                        continue
                    if kind == 'mo':
                        if lang is None or lang.startswith('~'):
                            continue
                        cat, pl = read_mo(data)
                        res[('mo', rname)][lang].update(cat)
                        for k, v in pl.items():
                            plurals[('mo', rname, k)] = v
                    elif kind == 'qm':
                        if lang is None or lang.startswith('~'):
                            continue
                        res[('qm', rname)][lang].update(read_qm(data))
                    elif kind == 'lng':
                        if lang.startswith('~'):
                            continue
                        res[('lng', rname)][lang].update(read_lng(data.decode('utf-8', 'replace')))
                    elif kind == 'lang':
                        pending_lang.setdefault(rname, {})[lang] = (m.name, data)
                        continue
                    elif kind == 'lang-chosen':
                        text = data.decode('utf-8', 'replace')
                        if rname.endswith('.json'):
                            res[('lang', rname)][lang].update(flatten_json(json.loads(text)))
                        elif rname.endswith('.js'):
                            res[('lang', rname)][lang].update(read_js_lang(text))
                        elif rname.endswith('.po'):
                            res[('lang', rname)][lang].update(read_po_text(text))
                        else:
                            if b'\0' in data[:4096]:
                                continue
                            res[('lang', rname)][lang].update(read_shell_lang(text))
                            if rname.endswith('*') or rname.endswith('.sh'):
                                chk = subprocess.run(['bash', '-n'], input=data, capture_output=True)
                                if chk.returncode:
                                    notes.append(f'FAIL-SYNTAX {m.name.removeprefix("./")}: bash -n: '
                                                 f'{chk.stderr.decode("utf-8", "replace").strip()[:200]}')
                    elif kind == 'desktop':
                        for k, v in read_ini_localized(data.decode('utf-8', 'replace')).items():
                            for lg, val in v.items():
                                res[('desktop', rname)][lg][k] = val
                    elif kind == 'xml':
                        for k, v in read_xml_localized(data).items():
                            for lg, val in v.items():
                                res[('xml', rname)][lg][k] = val
                    elif kind == 'json':
                        try:
                            obj = json.loads(data.decode('utf-8', 'replace'))
                        except ValueError as e:
                            notes.append(f'not read: {m.name.removeprefix("./")} is not JSON ({e}); not a catalogue')
                            continue
                        for k, v in read_kplugin_json(obj).items():
                            for lg, val in v.items():
                                res[('json', rname)][lg][k] = val
                        for k, v in language_tables(obj).items():
                            for lg, val in v.items():
                                res[('json', rname)][lg][('table', k)] = val
                except (ValueError, struct.error, ET.ParseError, UnicodeError) as e:
                    notes.append(f'FAIL-READ {m.name.removeprefix("./")}: {e}')
    finally:
        proc.stdout.close()
        proc.wait()
    for rname, files in pending_lang.items():
        for lang in LANGS:
            bare = [c for c in files if norm_lang(c) == lang]
            region = [c for c in files if not norm_lang(c) and re.split('[-_]', c)[0] == lang]
            pick = bare[0] if bare else (region[0] if len(region) == 1 else None)
            if pick is None:
                continue
            name, data = files[pick]
            try:
                text = data.decode('utf-8', 'replace')
                if rname.endswith('.json'):
                    res[('lang', rname)][lang].update(flatten_json(json.loads(text)))
                elif rname.endswith('.js'):
                    res[('lang', rname)][lang].update(read_js_lang(text))
                elif rname.endswith('.po'):
                    res[('lang', rname)][lang].update(read_po_text(text))
                elif b'\0' not in data[:4096]:
                    res[('lang', rname)][lang].update(read_shell_lang(text))
                    if rname.endswith('*') or rname.endswith('.sh'):
                        chk = subprocess.run(['bash', '-n'], input=data, capture_output=True)
                        if chk.returncode:
                            notes.append(f'FAIL-SYNTAX {name.removeprefix("./")}: bash -n: '
                                         f'{chk.stderr.decode("utf-8", "replace").strip()[:200]}')
            except ValueError as e:
                notes.append(f'FAIL-READ {name.removeprefix("./")}: {e}')
    cleaned = {k: {lg: dict(v) for lg, v in d.items()} for k, d in res.items() if d}
    return control, cleaned, copyright_text, notes, plurals


# ---------------------------------------------------------------- what a patch adds

_HUNK = re.compile(r'^@@ -\d+(?:,(\d+))? \+\d+(?:,(\d+))? @@')


def patch_sections(text):
    """[(target path, [(line, added)])] for each file a unified diff changes (git, plain or Index form). Each hunk is
    read for the line counts its @@ header declares, as patch(1) applies it: a line past the count is not the hunk's."""
    sections = []
    cur = None
    old = new = 0
    for line in text.split('\n'):
        if old > 0 or new > 0:
            if line.startswith('+'):
                cur[1].append((line[1:], True))
                new -= 1
                continue
            if line.startswith('-'):
                old -= 1
                continue
            if line.startswith(' ') or line == '':
                cur[1].append((line[1:], False))
                old -= 1
                new -= 1
                continue
            if line.startswith('\\'):
                continue
            old = new = 0
        if line.startswith('+++ '):
            target = line[4:].split('\t')[0].strip()
            if target.startswith('b/'):
                target = target[2:]
            cur = (target, [])
            sections.append(cur)
            continue
        m = _HUNK.match(line)
        if m and cur is not None:
            old = int(m.group(1)) if m.group(1) is not None else 1
            new = int(m.group(2)) if m.group(2) is not None else 1
            cur[1].append(('', False))
    return sections


_PO_PATH = re.compile(r'(?:^|/)(po|poqm)/([^/]+)/([^/]+)\.po$')
_PO_FLAT = re.compile(r'(?:^|/)(?:po|locale|translations)/([A-Za-z_@-]+)\.po$')
_PO_NAMED = re.compile(r'(?:^|/)([^/]+?)[_.-]([a-z]{2,3}(?:_[A-Z]{2})?)\.po$')


def ours_from_patch(text):
    """{(kind, domain or '*'): set(keys)} the patch adds, read from any language's added lines."""
    ours = collections.defaultdict(set)
    for target, lines in patch_sections(text):
        if not any(a for _, a in lines):
            continue
        base = os.path.basename(target)
        m = _PO_PATH.search(target)
        flat = _PO_FLAT.search(target) or _PO_NAMED.search(target)
        if target.endswith('.po') and (m or flat):
            entries = parse_po_flagged(lines)
            keys = {k for k, (s, touched) in entries.items() if touched and s.replace('\0', '')}
            if m and m.group(1) == 'poqm':
                ours[('qm', '*')] |= {(c.split('|')[0] if c else '*', i) for c, i in keys}
            else:
                ours[('mo', m.group(3) if m else '*')] |= keys
            continue
        if target.endswith('.ts'):
            ctx = '*'
            for line, added in lines:
                n = re.search(r'<name>(.*?)</name>', line)
                if n:
                    ctx = _xml_unescape(n.group(1))
                s = re.search(r'<source>(.*?)</source>', line)
                if s and added:
                    ours[('qm', '*')].add((ctx, _xml_unescape(s.group(1))))
            continue
        if re.search(r'\.(desktop|notifyrc|directory|actions)(\.in|\.cmake)?$', target):
            name = re.sub(r'\.(in|cmake)$', '', base)
            group = '*'
            loc = set()
            plain = set()
            for line, added in lines:
                s = line.strip()
                if s.startswith('[') and s.endswith(']'):
                    group = s[1:-1]
                    continue
                if not added or '=' not in s:
                    continue
                k = s.split('=', 1)[0].strip()
                lm = _LOC_KEY.match(k)
                if lm:
                    loc.add((group, lm.group(1)))
                elif k in TRANSLATABLE_DESKTOP:
                    plain.add((group, k))
            ours[('desktop', name)] |= loc | plain
            continue
        if re.search(r'\.json(\.in)?$', target):
            name = re.sub(r'\.in$', '', base)
            for line, added in lines:
                lm = re.search(r'"([A-Za-z-]+)\[[A-Za-z_@-]+\]"\s*:', line)
                if lm and added:
                    ours[('json', name)].add(lm.group(1))
            continue
        if target.endswith('.lng'):
            for line, added in lines:
                lm = re.match(r'^(\d+)=', line)
                if lm and added:
                    ours[('lng', base)].add(lm.group(1))
            continue
        if re.fullmatch(CODE + r'(\.json|\.js|\.sh)?', base):
            for line, added in lines:
                if not added:
                    continue
                lm = _SH_ASSIGN.match(line) or _JS_ASSIGN.match(line)
                if lm:
                    ours[('lang', '*')].add(lm.group(1))
                jm = re.match(r'^\s*"([^"]+)"\s*:', line)
                if jm:
                    ours[('lang', '*')].add(jm.group(1))
    return ours


def _xml_unescape(s):
    return (s.replace('&lt;', '<').replace('&gt;', '>').replace('&quot;', '"').replace('&apos;', "'")
            .replace('&amp;', '&'))


def tree_patch_written(text):
    """{(kind, domain): {key: set(langs)}}: which languages a tree patch writes for each key."""
    written = collections.defaultdict(lambda: collections.defaultdict(set))
    for target, lines in patch_sections(text):
        if re.search(r'\.(desktop|notifyrc|directory|actions)(\.in|\.cmake)?$', target):
            name = re.sub(r'\.(in|cmake)$', '', os.path.basename(target))
            group = '*'
            for line, added in lines:
                s = line.strip()
                if s.startswith('[') and s.endswith(']'):
                    group = s[1:-1]
                lm = _LOC_KEY.match(s.split('=', 1)[0].strip()) if '=' in s else None
                if lm and added and norm_lang(lm.group(2)):
                    written[('desktop', name)][(group, lm.group(1))].add(norm_lang(lm.group(2)))
                    written[('desktop', name)][('*', lm.group(1))].add(norm_lang(lm.group(2)))
            continue
        m = _PO_PATH.search(target)
        if not (target.endswith('.po') and m):
            flat = _PO_FLAT.search(target)
            if not (target.endswith('.po') and flat):
                continue
            lang, dom = flat.group(1), '*'
        else:
            lang, dom = m.group(2), (m.group(3) if m.group(1) == 'po' else '*')
        lang = norm_lang(lang)
        if not lang:
            continue
        for k, (s, touched) in parse_po_flagged(lines).items():
            if touched and s.replace('\0', ''):
                written[('mo', dom)][k].add(lang)
    return written


# ---------------------------------------------------------------- sources and their patches

def read_index(path):
    stanzas, cur, key = [], {}, None
    opener = lzma.open if str(path).endswith('.xz') else open
    with opener(path, 'rt', encoding='utf-8') as f:
        for line in f:
            line = line.rstrip('\n')
            if not line:
                if cur:
                    stanzas.append(cur)
                cur, key = {}, None
                continue
            if line[0] in ' \t':
                if key:
                    cur[key] += '\n' + line.strip()
                continue
            key, _, v = line.partition(':')
            cur[key] = v.strip()
    if cur:
        stanzas.append(cur)
    return stanzas


def patches_of_source(debian_tar):
    """{patch name: text} of the patches the series names, in order."""
    out = {}
    with tarfile.open(debian_tar) as t:
        names = {m.name: m for m in t.getmembers() if m.isfile()}
        series = names.get('debian/patches/series')
        listed = []
        if series:
            for line in t.extractfile(series).read().decode('utf-8', 'replace').split('\n'):
                line = line.split('#', 1)[0].strip()
                if line:
                    listed.append(line.split()[0])
        for p in listed:
            m = names.get('debian/patches/' + p)
            if m:
                out[p] = t.extractfile(m).read().decode('utf-8', 'replace')
    return out


def origin_of(control, copyright_text, source):
    version = control.get('Version', '')
    if 'Original-Maintainer' in control or re.search(r'\+(stereo3d|sparky)\d', version):
        return 'rebuilt'
    head = copyright_text[:4000]
    m = re.search(r'^Files:\s*\*\s*$\n(?:.*\n)*?^Copyright:(.*(?:\n[ \t].*)*)', copyright_text, re.M)
    holder = m.group(1) if m else ''
    if re.search(r'Daniel (?:Campos )?Ramos', holder) or re.search(r'^(?:Sparky Stereo OS|This package was created by '
                                                                    r'Daniel Ramos)', head.strip()):
        return 'own'
    if re.match(r'(sparky-stereo-|sparkyos-|stereo-)', source):
        return 'own'
    if re.search(r'Upstream[- ]Author\(?s?\)?:\s*\n?\s*Daniel', head):
        return 'own'
    return 'upstream'


# ---------------------------------------------------------------- checks of one carried string

_KDE_ARG = re.compile(r'%(\d+)')
_PRINTF = re.compile(r'%(?:\d+\$)?[-+ #0]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|L|q|j|z|t|I64)?([diouxXeEfFgGaAcsp])')
_NAMED = re.compile(r'%\((\w+)\)[sdifr]')
_BRACE = re.compile(r'(?<!\{)\{([A-Za-z_][A-Za-z0-9_]*|\d+)\}(?!\})')
_SHELL_VAR = re.compile(r'\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?')
_ACCEL = re.compile(r'(?<!&)&(?![&\s]|amp;|lt;|gt;|quot;|apos;|nbsp;|#)\w')


def placeholders(s, kind):
    found = collections.Counter()
    found.update('%' + n for n in _KDE_ARG.findall(s))
    found.update('%(' + n + ')' for n in _NAMED.findall(s))
    found.update('{' + n + '}' for n in _BRACE.findall(s))
    if kind == 'lang':
        found.update('$' + n for n in _SHELL_VAR.findall(s))
    return found


def printf_set(s):
    return collections.Counter(_PRINTF.findall(s.replace('%%', '')))


def check_string(kind, english, plural_en, forms, lang):
    """Problems of one carried translation against its English."""
    problems = []
    if english is None:
        return problems
    forms = [f for f in forms if f is not None]
    en_ph = placeholders(english, kind)
    en_pf = printf_set(english)
    pl_ph = placeholders(plural_en, kind) if plural_en else None
    for i, f in enumerate(forms):
        ph = placeholders(f, kind)
        if plural_en is None:
            if set(ph) != set(en_ph):
                problems.append(f'placeholders {sorted(ph)} against the English {sorted(en_ph)}')
            if en_pf and printf_set(f) != en_pf:
                problems.append(f'printf conversions {dict(printf_set(f))} against {dict(en_pf)}')
        else:
            allowed = set(en_ph) | set(pl_ph)
            if not set(ph) <= allowed:
                problems.append(f'form {i}: placeholders {sorted(set(ph) - allowed)} the English does not have')
    if kind in ('mo', 'qm', 'desktop') and _ACCEL.search(english) and forms and '&' not in forms[0]:
        problems.append('the accelerator (&) of the English is lost')
    return problems


# ---------------------------------------------------------------- the run

def newest_debs(pool, stages, debs, only):
    """{binary: (version, path)} for amd64 and all: the pool index, replaced by newer staged files."""
    chosen = {}
    if pool:
        suite_dirs = sorted(Path(pool, 'dists').glob('*/main'))
        if not suite_dirs:
            raise SystemExit(f'ERROR {pool}: no dists/*/main')
        for arch in ('amd64', 'all'):
            for idx in suite_dirs[0].glob(f'binary-{arch}/Packages'):
                for st in read_index(idx):
                    name = st['Package']
                    if only and name not in only:
                        continue
                    path = Path(pool, st['Filename'])
                    old = chosen.get(name)
                    if old is None or compare_versions(st['Version'], old[0]) > 0:
                        chosen[name] = (st['Version'], path, st.get('Source', name).split()[0])
    extra = [Path(d) for d in debs]
    for s in stages:
        extra += sorted(Path(s).rglob('*.deb'))
    for p in extra:
        if '-dbgsym_' in p.name or p.name.endswith('-lc-hr_all.deb') or '-lc-hr_' in p.name:
            continue
        m = re.match(r'([^_]+)_([^_]+)_([^_.]+)\.deb$', p.name)
        if not m or m.group(3) not in ('amd64', 'all'):
            continue
        name = m.group(1)
        if only and name not in only:
            continue
        f = subprocess.run(['dpkg-deb', '-f', str(p), 'Version', 'Source'], capture_output=True, text=True)
        if f.returncode:
            raise SystemExit(f'ERROR {p}: {f.stderr.strip()}')
        fields = dict(l.split(': ', 1) for l in f.stdout.strip().split('\n') if ': ' in l)
        ver = fields['Version']
        src = fields.get('Source', name).split()[0]
        old = chosen.get(name)
        if old is None or compare_versions(ver, old[0]) > 0:
            chosen[name] = (ver, p, src)
    return chosen


def source_patches(pool, stages, sources_wanted):
    """{source: (version, {patch: text})} for the newest source of each wanted name in the pool and the stages."""
    found = {}
    if pool:
        for main in Path(pool, 'dists').glob('*/main'):
            for idx in main.glob('source/Sources'):
                for st in read_index(idx):
                    src = st['Package']
                    if src not in sources_wanted:
                        continue
                    files = [l.split()[-1] for l in st.get('Files', '').split('\n') if l.strip()]
                    tars = [f for f in files if f.endswith('.debian.tar.xz')]
                    if tars:
                        p = Path(pool, st['Directory'], tars[0])
                        old = found.get(src)
                        if old is None or compare_versions(st['Version'], old[0]) > 0:
                            found[src] = (st['Version'], p)
    for s in stages:
        for dsc in Path(s).rglob('*.dsc'):
            text = dsc.read_text(encoding='utf-8', errors='replace')
            sm = re.search(r'^Source:\s*(\S+)', text, re.M)
            vm = re.search(r'^Version:\s*(\S+)', text, re.M)
            if not sm or not vm or sm.group(1) not in sources_wanted:
                continue
            tars = re.findall(r'\s(\S+\.debian\.tar\.xz)\s*$', text, re.M)
            if not tars:
                continue
            p = dsc.parent / tars[0]
            old = found.get(sm.group(1))
            if p.is_file() and (old is None or compare_versions(vm.group(1), old[0]) > 0):
                found[sm.group(1)] = (vm.group(1), p)
    out = {}
    for src, (ver, p) in found.items():
        try:
            out[src] = (ver, patches_of_source(p))
        except (tarfile.TarError, OSError) as e:
            out[src] = (ver, {'__error__': str(e)})
    return out


def tree_patches(tree):
    """[(name, text, source guess)] of the catalogue patches of the build tree, the not-built folder included."""
    out = []
    names = shipped.SOURCES
    for p in sorted(list(Path(tree).glob('*.patch')) + list(Path(tree, 'not-built').glob('*.patch'))):
        src = names.get(p.name, (None,))[0]
        out.append((p.name, p.read_text(encoding='utf-8', errors='replace'), src, p.parent.name == 'not-built'))
    return out


def tree_index(root):
    """What the build tree itself writes, by language: gettext keys of its .po files, Qt keys of its finished .ts
    messages, and its language folders ({folder: {lang: {key: value}}}), so a missing string can be told apart:
    written in the tree (a rebuild is all it needs) or written nowhere."""
    po = collections.defaultdict(set)
    ts = collections.defaultdict(set)
    folders = collections.defaultdict(dict)
    desktops = collections.defaultdict(lambda: collections.defaultdict(set))
    out = subprocess.run(['git', '-C', str(root), 'ls-files', '-z'], capture_output=True)
    if out.returncode:
        return po, ts, folders, desktops
    for rel in out.stdout.decode('utf-8', 'replace').split('\0'):
        if not rel:
            continue
        p = Path(root, rel)
        base = os.path.basename(rel)
        try:
            if re.search(r'\.(desktop|notifyrc|directory|actions)(\.in)?$', base):
                name = re.sub(r'\.in$', '', base)
                for (g, k), d in read_ini_localized(p.read_text(encoding='utf-8', errors='replace')).items():
                    for lg in d:
                        desktops[name][(g, k)].add(lg)
            elif rel.endswith('.po'):
                m = _PO_PATH.search(rel)
                f = _PO_FLAT.search(rel) or _PO_NAMED.search(rel)
                lang = norm_lang(m.group(2) if m else (f.group(1) if f and f.re is _PO_FLAT else
                                                       (f.group(2) if f else '')))
                if lang:
                    po[lang] |= set(read_po_text(p.read_text(encoding='utf-8', errors='replace')))
            elif rel.endswith('.ts'):
                root_el = ET.parse(p).getroot()
                attr = (root_el.get('language') or '').replace('-', '_')
                lang = norm_lang(attr) or (attr.split('_')[0] if attr.split('_')[0] in
                                           ('es', 'pl', 'fr', 'de', 'ja', 'ko') else None)
                if not lang:
                    lm = re.search(r'[_.-](' + CODE + r')\.ts$', base)
                    lang = norm_lang(lm.group(1)) if lm else None
                if lang:
                    for ctx in root_el.iter('context'):
                        cname = ctx.findtext('name') or ''
                        for msg in ctx.iter('message'):
                            tr = msg.find('translation')
                            if tr is not None and tr.get('type') not in ('unfinished', 'obsolete', 'vanished') and \
                                    ''.join(tr.itertext()).strip():
                                ts[lang].add((cname, msg.findtext('source') or ''))
            elif re.fullmatch(CODE + r'(\.json|\.js|\.sh)?', base) and '/LC_MESSAGES/' not in rel:
                lang = norm_lang(base.split('.')[0])
                data = p.read_bytes()
                if b'\0' in data[:4096]:
                    continue
                text = data.decode('utf-8', 'replace')
                if base.endswith('.json'):
                    kv = flatten_json(json.loads(text))
                elif base.endswith('.js'):
                    kv = read_js_lang(text)
                else:
                    kv = read_shell_lang(text)
                folders[os.path.dirname(rel) + ('/*' + base[len(base.split('.')[0]):])][lang] = kv
        except (OSError, ValueError, ET.ParseError):
            continue
    return po, ts, folders, desktops


def written_in_tree(kind, key, lang, installed_en, tree, rname='', names=()):
    """True when the build tree writes this language for this key. A language folder is the tree's folder of the same
    package (its path names the binary or source package) whose English shares the most values with the installed one;
    a desktop file is matched by its file name."""
    po, ts, folders, desktops = tree
    if kind == 'mo' or (kind == 'lang' and isinstance(key, tuple)):
        return key in po.get(lang, ())
    if kind == 'qm':
        return (key[0], key[1]) in ts.get(lang, ()) or (key[0] + '|', key[1]) in po.get(lang, ())
    if kind == 'desktop':
        d = desktops.get(os.path.basename(rname), {})
        return lang in d.get(key, ()) or lang in d.get(('*', key[1]), ())
    if kind == 'lang' and installed_en is not None:
        best, score = None, -1
        for folder, by_lang in folders.items():
            en = by_lang.get('en')
            if not en:
                continue
            named = any(f'/{n}/' in '/' + folder for n in names)
            same = sum(1 for k, v in installed_en.items() if en.get(k) == v)
            rank = (named, same)
            if best is None or rank > score:
                best, score = folder, rank
        if best is not None and (score[0] or score[1] * 2 >= len(installed_en)):
            return bool(folders[best].get(lang, {}).get(key))
    return False


def guess_source(patch_name, known):
    best = None
    for s in known:
        if patch_name.startswith(s + '-') and (best is None or len(s) > len(best)):
            best = s
    aliases = {'discover': 'plasma-discover', 'kdeconnect-kde': 'kdeconnect', 'kde-spectacle': 'kde-spectacle'}
    for a, s in aliases.items():
        if patch_name.startswith(a + '-') and s in known:
            return s
    return best


def english_of(kind, key, en_cat):
    """The English of a key: the msgid itself for catalogues, the English file's value for language files."""
    if kind == 'mo':
        return key[1]
    if kind == 'qm':
        return key[1]
    if en_cat is not None:
        return en_cat.get(key)
    return None


def key_text(key):
    if isinstance(key, tuple):
        return ' | '.join('' if k is None else str(k) for k in key)
    return str(key)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('debs', nargs='*')
    ap.add_argument('--pool')
    ap.add_argument('--stage', action='append', default=[])
    ap.add_argument('--tree', default=str(HERE.parent / 'translations'))
    ap.add_argument('--recipes', default=str(HERE.parent.parent),
                    help='the build tree whose .po, .ts and language folders count as written (default: this one)')
    ap.add_argument('--tsv')
    ap.add_argument('--faults')
    ap.add_argument('--languages', default=','.join(LANGS))
    ap.add_argument('--only')
    ap.add_argument('--jobs', type=int, default=4)
    a = ap.parse_args()
    langs = [l for l in a.languages.split(',') if l]
    for l in langs:
        if l not in LANGS:
            raise SystemExit(f'ERROR --languages: {l} is not one of {",".join(LANGS)}')
    if not a.pool and not a.stage and not a.debs:
        raise SystemExit('ERROR give --pool, --stage or .deb files')
    only = set(a.only.split(',')) if a.only else None
    chosen = newest_debs(a.pool, a.stage, a.debs, only)
    unreadable = 0

    scanned = {}
    import multiprocessing
    with concurrent.futures.ProcessPoolExecutor(max_workers=a.jobs,
                                                mp_context=multiprocessing.get_context('fork')) as ex:
        futs = {ex.submit(scan_deb, path): name for name, (ver, path, src) in chosen.items()}
        for fut in concurrent.futures.as_completed(futs):
            name = futs[fut]
            try:
                scanned[name] = fut.result()
            except Exception as e:  # a deb that cannot be read is an input error, said by name
                print(f'ERROR {name}: {e}')
                unreadable += 1

    origins = {}
    for name, (control, res, cr, notes, plurals) in scanned.items():
        src = chosen[name][2]
        origins[name] = origin_of(control, cr, src)
    src_origin = collections.defaultdict(set)
    for name, o in origins.items():
        src_origin[chosen[name][2]].add(o)

    wanted = {chosen[n][2] for n, (c, res, cr, notes, pl) in scanned.items() if res}
    patches = source_patches(a.pool, a.stage, wanted)
    trees = tree_patches(a.tree)
    known = set(src_origin)
    ours_src = collections.defaultdict(lambda: collections.defaultdict(set))
    written = collections.defaultdict(lambda: collections.defaultdict(lambda: collections.defaultdict(set)))
    for src, (ver, pts) in patches.items():
        if '__error__' in pts:
            print(f'ERROR source {src} {ver}: {pts["__error__"]}')
            unreadable += 1
            continue
        for pname, text in pts.items():
            for k, keys in ours_from_patch(text).items():
                ours_src[src][k] |= keys
    for pname, text, src, notbuilt in trees:
        src = src or guess_source(pname, known)
        if not src:
            continue
        for k, keys in ours_from_patch(text).items():
            ours_src[src][k] |= keys
        for k, d in tree_patch_written(text).items():
            for key, ls in d.items():
                written[src][k][key] |= ls

    tree = tree_index(a.recipes)

    def in_tree(src, kind, rname, key, lang, en_cat, binary=''):
        w = written[src].get((kind, rname), {}).get(key, set()) | written[src].get((kind, '*'), {}).get(key, set())
        if kind == 'desktop':
            base = os.path.basename(rname)
            w |= written[src].get((kind, base), {}).get(key, set())
            w |= written[src].get((kind, base), {}).get(('*', key[1]), set())
        return lang in w or written_in_tree(kind, key, lang, en_cat, tree, rname, (src, binary))

    rows, faults = [], []
    failed = 0
    for name in sorted(scanned):
        control, res, cr, notes, plurals = scanned[name]
        ver, path, src = chosen[name]
        origin = origins[name]
        for n in notes:
            if n.startswith('FAIL'):
                rows.append(('FAIL', name, ver, src, origin, 'file', n, '', {}, n, str(path)))
                failed += 1
        for (kind, rname), cats in sorted(res.items()):
            if origin == 'upstream' and not ours_src.get(src):
                continue
            skip = [why for (bg, rg, why) in NOT_OURS
                    if fnmatch.fnmatch(name, bg) and fnmatch.fnmatch(f'{kind}:{rname}', rg)]
            if skip:
                rows.append(('not-ours', name, ver, src, origin, kind, rname, '', {}, skip[0], str(path)))
                continue
            en_cat = cats.get('en')
            if origin == 'own':
                keys = set()
                for lg, cat in cats.items():
                    if lg in LANGS:
                        keys |= set(cat)
            else:
                patch_keys = set()
                for (k2, dom), ks in ours_src.get(src, {}).items():
                    if k2 != kind:
                        continue
                    if kind == 'mo' and dom not in (rname, '*'):
                        continue
                    if kind == 'desktop' and dom != os.path.basename(rname):
                        continue
                    if kind == 'json' and dom != os.path.basename(rname):
                        continue
                    if kind == 'lng' and dom != os.path.basename(rname):
                        continue
                    patch_keys |= ks
                if not patch_keys:
                    continue
                keys = set()
                for lg, cat in cats.items():
                    if lg not in LANGS:
                        continue
                    for k in cat:
                        if kind in ('mo',) and k in patch_keys:
                            keys.add(k)
                        elif kind == 'qm' and ((k[0], k[1]) in patch_keys or ('*', k[1]) in patch_keys):
                            keys.add(k)
                        elif kind == 'desktop' and (k in patch_keys or ('*', k[1]) in patch_keys):
                            keys.add(k)
                        elif kind == 'json' and isinstance(k, tuple) and k[1] in patch_keys:
                            keys.add(k)
                        elif kind in ('lang', 'lng') and k in patch_keys:
                            keys.add(k)
                if not keys:
                    continue
            if not keys:
                continue
            per = {}
            for lg in langs:
                cat = cats.get(lg, {})
                per[lg] = {k for k in keys if k in cat and (any(cat[k]) if isinstance(cat[k], list) else cat[k] != '')}
            present_langs = [lg for lg in langs if per[lg]]
            if kind in ('mo', 'qm') and 'en' in langs:
                per.pop('en')
            union = set()
            for lg, s in per.items():
                union |= s
            lacking = {lg: union - s for lg, s in per.items() if union - s}
            # quality of each carried string
            quality = []
            for lg, s in per.items():
                cat = cats.get(lg, {})
                for k in s:
                    if lg == 'en':
                        continue
                    english = english_of(kind, k, en_cat)
                    forms = cat[k] if isinstance(cat[k], list) else [cat[k]]
                    plural_en = plurals.get((kind, rname, k))
                    for prob in check_string(kind, english, plural_en, forms, lg):
                        quality.append((lg, k, english, forms[0], prob))
                    if english and forms[0] == english and len(re.findall(r'[A-Za-z]{2,}', english)) >= 3:
                        others = [o for o in per if o not in (lg, 'en') and k in per[o]]
                        if others and all((cats[o][k][0] if isinstance(cats[o][k], list) else cats[o][k]) != english
                                          for o in others):
                            quality.append((lg, k, english, forms[0], 'a sentence left in English, while every '
                                            'other language that carries it writes something else'))
            status = 'FAIL' if lacking or quality else 'ok'
            if status == 'FAIL':
                failed += 1
            note = '; '.join(f'{lg} lacks {len(m)}' for lg, m in sorted(lacking.items()))
            if quality:
                note += ('; ' if note else '') + f'{len(quality)} carried strings wrong'
            others = [lg for lg in per if lg not in ('en', 'es')]
            es_missing = lacking.get('es', set())
            if es_missing:
                full = sum(1 for k in es_missing if all(k in per[o] for o in others))
                some = sum(1 for k in es_missing if any(k in per[o] for o in others)) - full
                tree_es = sum(1 for k in es_missing if in_tree(src, kind, rname, k, 'es', en_cat, name))
                note += (f'; es: {full} carried by all eight others, {some} by some, {len(es_missing) - full - some}'
                         f' by English only; {tree_es} written in the tree')
            rows.append((status, name, ver, src, origin, kind, rname, len(union),
                         {lg: len(s) for lg, s in per.items()}, note, str(path)))
            for lg, missing in sorted(lacking.items()):
                for k in sorted(missing, key=key_text):
                    english = english_of(kind, k, en_cat)
                    carried = ','.join(o for o in per if o != lg and k in per[o])
                    faults.append((lg, name, ver, kind, rname, 'missing', key_text(k), english or '',
                                   'written in the tree' if in_tree(src, kind, rname, k, lg, en_cat, name) else '',
                                   carried))
            for lg, k, english, got, prob in quality:
                faults.append((lg, name, ver, kind, rname, 'wrong', key_text(k), english or '', f'{prob}: {got}', ''))

    # print
    print(f'# translations-parity.py: {len(chosen)} binary packages, {len(scanned)} read, languages {",".join(langs)}')
    byp = collections.defaultdict(list)
    for r in rows:
        byp[r[1]].append(r)
    for name in sorted(byp):
        rs = byp[name]
        st = 'FAIL' if any(r[0] == 'FAIL' for r in rs) else ('ok  ' if any(r[0] == 'ok' for r in rs) else 'n/a ')
        ver, src, origin = rs[0][2], rs[0][3], rs[0][4]
        print(f'{st} {name} {ver} ({origin}, source {src}): {len(rs)} resources')
        for r in rs:
            if r[0] != 'ok':
                counts = ' '.join(f'{lg}={n}' for lg, n in r[8].items())
                print(f'     {r[0]} {r[5]}:{r[6]} of {r[7]}: {counts} {r[9]}')
    if a.tsv:
        with open(a.tsv, 'w', encoding='utf-8') as f:
            f.write('\t'.join(['status', 'binary', 'version', 'source', 'origin', 'kind', 'resource', 'ours'] + langs
                              + ['note', 'from']) + '\n')
            for r in rows:
                f.write('\t'.join([r[0], r[1], r[2], r[3], r[4], r[5], r[6], str(r[7])]
                                  + [str(r[8].get(lg, '')) for lg in langs] + [r[9], r[10]]) + '\n')
    if a.faults:
        with open(a.faults, 'w', encoding='utf-8') as f:
            f.write('lang\tbinary\tversion\tkind\tresource\tfault\tkey\tenglish\tnote\tcarried by\n')
            for r in faults:
                f.write('\t'.join(str(x).replace('\t', ' ').replace('\n', '\\n') for x in r) + '\n')
    failing = sorted({r[1] for r in rows if r[0] == 'FAIL'})
    print(f'# {len(failing)} binary packages fail, {sum(1 for r in rows if r[0] == "FAIL")} rows; '
          f'{sum(1 for f in faults if f[0] == "es" and f[5] == "missing")} Spanish strings missing')
    if unreadable:
        return 2
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
