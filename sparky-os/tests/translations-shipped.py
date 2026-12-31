#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/11/04
# Copyright 2026 under the GNU GPL3 License
"""translations-shipped.py [--repo DIR] [--cohort LIST] [--only PATCH,...] [STAGE_DIR ...]

For every catalogue patch in sparky-os/translations (a *.po.patch, and any other *.patch there that changes a gettext .po file)
and each recipe patch listed in RECIPE_CATALOGUES, finds the newest built package of its source and fails on any msgid the patch adds
that the package's catalogues lack, naming the patch, the language and the string. A patch that changes no gettext catalogue
(Qt .ts, sView .lng, a desktop or JSON file) and a Qt catalogue kept as .po under poqm/ (installed as .qm) are named as not
read by this test, never passed over in silence. JSON_CATALOGUES registers recipe-owned JSON
catalogues that are installed as files and compared by key and value.

A patch that no series names never ships (dpkg-source(1), debian/patches/series: "lists all patches that have to be
applied"); this test reads what the built packages carry, so it catches a patch no build applied.

Where it looks, newest version wins and the debs of that exact version found in any of the places are joined:
  1. the stage folders given on the command line,
  2. the cohort list (default /K3D/partners/round-next/cohort.list), one .deb path per line,
  3. the live repository (default: readlink -f /var/tmp/sparky-repo-current), its pool/*/*/<source>/ folders.
A catalogue is read with msgunfmt from <locale root>/<lang>/LC_MESSAGES/<domain>.mo in the amd64 and all debs.
The default locale root is usr/share/locale.
The msgctxt, the msgid and the msgstr must all be those the patch adds.

  translations-shipped.py --gettext PATCH...
instead asks glibc's gettext in the running system, one real locale per language (generate each with
localedef -i de_DE -f UTF-8 de_DE.UTF-8; the C and C.UTF-8 locales translate nothing, whatever LANGUAGE says),
and requires every translation to be there, to be the patch's, and to differ from the English unless the patch itself keeps
the English (a website's name, a bare "%1:"). Run it where the packages are installed.

Exit 0: every added msgid is shipped. Exit 1: some are not. Exit 2: a package or a patch could not be read."""
import argparse
import ctypes
import json
import locale
import os
import re
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

TRANSLATIONS = Path(__file__).resolve().parent.parent / 'translations'

# Catalogue patches applied directly by the matching source package's recipe.
RECIPE_CATALOGUES = {
    'vibe-speech-to-text-pt-br.patch': 'ktextaddons',
    'speech-engines-said-server-at-press-pt-br.patch': 'ktextaddons',
    'speech-to-text-eight-languages.patch': 'ktextaddons',
}

JSON_CATALOGUES = {
    'sparky-stereo-live-captions': 'usr/share/sparky-stereo/live-captions/lang',
}

# patch -> (source package, gettext domain for flat <lang>.po or <domain>_<lang>.po files
# [, installed locale root when it differs from usr/share/locale])
SOURCES = {
    **{name: (source, None) for name, source in RECIPE_CATALOGUES.items()},
    'command-not-found-messages.po.patch': ('command-not-found', 'command-not-found'),
    'digikam-stereo3d.po.patch': ('digikam', None),
    'discover-backend-split.po.patch': ('plasma-discover', None),
    'dragon-3d-video.po.patch': ('dragon', None),
    'grass-3d-view-stereo.po.patch': ('grass', 'grasswxpy', 'usr/lib/grass85/locale'),
    'kalgebra-stereo3d.po.patch': ('kalgebra', None),
    'kdenlive-order61e.po.patch': ('kdenlive', None),
    'kdenlive-order61f.po.patch': ('kdenlive', None),
    'kdenlive-order61g.po.patch': ('kdenlive', None),
    'kdenlive-order61i.po.patch': ('kdenlive', None),
    'kdenlive-order74.po.patch': ('kdenlive', None),
    'kdenlive-order74-timing.po.patch': ('kdenlive', None),
    'krita-order148b-canvas-per-eye.po.patch': ('krita', None),
    'krita-order148b-depth-layers.po.patch': ('krita', None),
    'kscreen-screensavers-link.po.patch': ('kscreen', None),
    'kscreenlocker-screensavers-link.po.patch': ('kscreenlocker', None),
    'plasma-workspace-screensavers-link.po.patch': ('plasma-workspace', None),
    'powerdevil-screensavers-link.po.patch': ('powerdevil', None),
    'kalzium-stereo3d.po.patch': ('kalzium', None),
    'kf6-kfilemetadata-stereo3d.po.patch': ('kf6-kfilemetadata', None),
    'kf6-kfilemetadata-order46b.po.patch': ('kf6-kfilemetadata', None),
    'kf6-kio-gpu-launch.po.patch': ('kf6-kio', None),
    'kf6-kio-order46b.po.patch': ('kf6-kio', None),
    'kicad-3d-viewer-stereo.po.patch': ('kicad', 'kicad'),
    'openscad-3d-view-stereo.po.patch': ('openscad', 'openscad', 'usr/share/openscad/locale'),
    'kinfocenter-stereo3d.po.patch': ('kinfocenter', None),
    'kinfocenter-displaycal.po.patch': ('kinfocenter', None),
    'kscreen-arrangement-view.po.patch': ('kscreen', None),
    'kscreen-2d-replica-eye-selector.po.patch': ('kscreen', None),
    'kscreen-dp-frame-sequential.po.patch': ('kscreen', None),
    'kscreen-spanish-display-settings.po.patch': ('kscreen', None),
    'kscreen-wdisplays-menus.po.patch': ('kscreen', None),
    'kscreenlocker-wallpaper-cost.po.patch': ('kscreenlocker', None),
    'kscreenlocker-edition-l10n.po.patch': ('kscreenlocker', None),
    'kubrick-stereo3d.po.patch': ('kubrick', None),
    'kwin-wallpaper-cost.po.patch': ('kwin', None),
    'kwin-keyboard-tablet-mode-only.po.patch': ('kwin', None),
    'kwin-element-limit.po.patch': ('kwin', None),
    'paraview-stereo.po.patch': ('paraview', 'paraview-stereo'),
    'plasma-desktop-tablet-mode-panels.po.patch': ('plasma-desktop', None),
    'plasma-keyboard-fcitx.po.patch': ('plasma-keyboard', None),
    'plasma-desktop-wallpaper-cost.po.patch': ('plasma-desktop', None),
    'plasma-nm-connectivity-check.po.patch': ('plasma-nm', None),
    'plasma-pa-virtual-streams.po.patch': ('plasma-pa', None),
    'plasma-pa-audio-routes.po.patch': ('plasma-pa', None),
    'plasma-pa-sound-formats.po.patch': ('plasma-pa', None),
    'plasma-pa-speaker-setup.po.patch': ('plasma-pa', None),
    'plasma-workspace-restart-to-firmware.po.patch': ('plasma-workspace', None),
    'plasma-workspace-recovery.po.patch': ('plasma-workspace', None),
    'plasma-workspace-wallpaper-cost.po.patch': ('plasma-workspace', None),
    'powerdevil-graphics-link.po.patch': ('powerdevil', None),
    'vlc-spatial-video.po.patch': ('vlc', 'vlc', 'usr/share/vlc-stereo/locale'),
    # The catalogue rebuilds (catalogue-rebuilds/order46b.md and order46c-receivers.tsv: the source each patch is for)
    'command-not-found-order46b.po.patch': ('command-not-found', 'command-not-found'),
    'digikam-order46c-catalogues.patch': ('digikam', None),
    'dolphin-order46c-catalogues.patch': ('dolphin', None),
    'dragon-order46c-catalogues.patch': ('dragon', None),
    'gwenview-order46c-catalogues.patch': ('gwenview', None),
    'haruna-order46c-catalogues.patch': ('haruna', None),
    'kalgebra-order46c-catalogues.patch': ('kalgebra', None),
    'kalzium-order46c-catalogues.patch': ('kalzium', None),
    'karton-order46c-catalogues.patch': ('karton', None),
    'kdeconnect-order46b.po.patch': ('kdeconnect', None),
    'kdeconnect-order797.po.patch': ('kdeconnect', None),
    'kdenlive-order46c-catalogues.patch': ('kdenlive', None),
    'kf6-kfilemetadata-order46b.po.patch': ('kf6-kfilemetadata', None),
    'kf6-kio-order46b.po.patch': ('kf6-kio', None),
    'koko-order46c-catalogues.patch': ('koko', None),
    'kolourpaint-order46c-catalogues.patch': ('kolourpaint', None),
    'kphotoalbum-order46c-catalogues.patch': ('kphotoalbum', None),
    'krdc-order46b.po.patch': ('krdc', None),
    'krdc-throw-catch-names.patch': ('krdc', None),
    'krdp-order46b.packaging.patch': ('krdp', None),
    'krdp-order46b.patch': ('krdp', None),
    'krdp-packaging-throw-catch-names.patch': ('krdp', None),
    'krdp-throw-catch-names.patch': ('krdp', None),
    'kubrick-order46c-catalogues.patch': ('kubrick', None),
    'kwin-order46b.patch': ('kwin', None),
    'kwin-throw-catch-names.patch': ('kwin', None),
    'lutris-order46c-catalogues.patch': ('lutris', 'lutris'),
    'marble-order46c-catalogues.patch': ('marble', None),
    'partitionmanager-order46c-catalogues.patch': ('partitionmanager', None),
    'plank-player-order46c-catalogues.patch': ('plank-player', None),
    'plasma-desktop-order46b.po.patch': ('plasma-desktop', None),
    'plasma-discover-order46b.po.patch': ('plasma-discover', None),
    'plasma-nm-order46b.po.patch': ('plasma-nm', None),
    'plasma-stereo-wallpaper-order46b.patch': ('plasma-stereo-wallpaper', None),
    'plasma-workspace-order46b.po.patch': ('plasma-workspace', None),
    'powerdevil-order46b.po.patch': ('powerdevil', None),
    'stereo-create-order46c-catalogues.patch': ('stereo-create', None),
    'variety-slideshow-catalogues.patch': ('variety', 'variety'),
    'variety-stereo-wallpapers-catalogues.patch': ('variety', 'variety'),
    'vlc-order46c-catalogues.patch': ('vlc', 'vlc', 'usr/share/vlc-stereo/locale'),
    'wine-sbs-view-order46c-catalogues.patch': ('wine-sbs-view', 'wine-sbs-view'),
    'xscreensaver-order46c-catalogues.patch': ('xscreensaver', 'xscreensaver'),
    # The Spanish of the 46b patches, rebased onto the staged generation each rides on
    'krdp-spanish-on-stereo3d15.po.patch': ('krdp', None),
    'plasma-workspace-spanish-on-stereo3d14.po.patch': ('plasma-workspace', None),
    'powerdevil-spanish-on-stereo3d5.po.patch': ('powerdevil', None),
}


# diff -u writes a tab and the file's time after the name, git does not
_PO_TARGET = re.compile(r'^\+\+\+ b/(\S+\.po)(?:\t.*)?\s*$')
_LANGUAGE = r'[a-z]{2,3}(?:_[A-Z]{2})?'


def gettext_files(patch):
    """The .po files a patch changes (the paths of its +++ lines)."""
    return [m.group(1) for line in patch.read_text(encoding='utf-8').splitlines()
            if (m := _PO_TARGET.fullmatch(line))]


def catalogue_patches():
    """(patches to read, [(patch, why it is not read)]): registered recipe catalogues and patches in TRANSLATIONS.
    A patch whose catalogues are Qt's (poqm/, installed as .qm) or that changes no .po file is named with the reason."""
    read, skipped = [], []
    for patch in sorted(TRANSLATIONS.glob('*.patch')):
        files = gettext_files(patch)
        if patch.name.endswith('.po.patch'):
            read.append(patch)
        elif not files:
            skipped.append((patch, 'changes no gettext catalogue (Qt .ts, sView .lng, desktop, JSON or template files)'))
        elif all(f.startswith('poqm/') for f in files):
            skipped.append((patch, 'its catalogues are Qt translations (poqm/, installed as .qm), which this test does not read'))
        else:
            read.append(patch)
    read.extend(TRANSLATIONS.parent / 'packages' / source / name
                for name, source in RECIPE_CATALOGUES.items())
    return read, skipped

LOCALES = {'pl': 'pl_PL', 'pt_BR': 'pt_BR', 'fr': 'fr_FR', 'de': 'de_DE', 'es': 'es_ES', 'ja': 'ja_JP', 'ko': 'ko_KR',
           'zh_CN': 'zh_CN', 'zh_TW': 'zh_TW'}

_UNESCAPE = re.compile(r'\\(["\\nt])')


def unquote(s):
    return _UNESCAPE.sub(lambda m: {'n': '\n', 't': '\t'}.get(m.group(1), m.group(1)), s)


def parse_po_flagged(lines):
    """lines: [(text, added)]. Entries as {(msgctxt or None, msgid): (msgstr, touched)}; plural entries keep msgstr[0..] joined
    by NUL; the header is left out. touched: some line of the entry is one the patch adds."""
    entries = {}
    cur = {}
    field = None
    touched = False

    def flush():
        nonlocal cur, touched
        if 'msgid' in cur and cur['msgid'] != '' and 'msgstr' in cur:
            entries[(cur.get('msgctxt'), cur['msgid'])] = (cur['msgstr'], touched)
        cur = {}
        touched = False

    for line, added in lines:
        if line.startswith('#~'):
            continue
        if line.startswith('#') or not line.strip():
            if not line.strip() or (cur.get('msgstr') is not None):
                flush()
            continue
        m = re.match(r'^(msgctxt|msgid_plural|msgid|msgstr(?:\[\d+\])?)\s+"(.*)"\s*$', line)
        if m:
            key, val = m.group(1), unquote(m.group(2))
            if key == 'msgctxt' and 'msgid' in cur:
                flush()
            if key == 'msgid' and 'msgstr' in cur:
                flush()
            touched = touched or added
            if key.startswith('msgstr['):
                cur['msgstr'] = cur.get('msgstr', '') + ('\0' if cur.get('msgstr') is not None else '') + val
                field = 'msgstr'
            else:
                cur[key] = val
                field = key
            continue
        m = re.match(r'^"(.*)"\s*$', line)
        if m and field:
            touched = touched or added
            cur[field] = cur[field] + unquote(m.group(1))
    flush()
    return entries


def parse_po(text):
    """{(msgctxt or None, msgid): msgstr} of a whole catalogue."""
    return {k: v[0] for k, v in parse_po_flagged([(l, False) for l in text.split('\n')]).items()}


def added_entries(patch):
    """{(lang, domain): {(msgctxt, msgid): msgstr}} for the entries the patch adds or fills in: the post-image of each hunk
    (context and added lines), keeping the entries with at least one added line."""
    flat_domain = (SOURCES.get(patch.name) or (None, None))[1]
    lines = {}
    cur = None
    in_hunk = False
    for line in patch.read_text(encoding='utf-8').split('\n'):
        target = _PO_TARGET.fullmatch(line)
        if target:
            cur = catalogue_identity(patch.name, target[1], flat_domain)
            if cur is not None:
                lines.setdefault(cur, [])
            in_hunk = False
            continue
        if line.startswith('diff '):
            cur = None
            in_hunk = False
            continue
        if cur is None:
            continue
        if line.startswith('@@'):
            in_hunk = True
            lines[cur].append(('', False))
            continue
        if not in_hunk:
            continue
        if line.startswith('+'):
            lines[cur].append((line[1:], True))
        elif line.startswith(' '):
            lines[cur].append((line[1:], False))
        elif line == '':
            lines[cur].append(('', False))
    added = {}
    for key, ls in lines.items():
        entries = parse_po_flagged(ls)
        added[key] = {k: v[0] for k, v in entries.items() if v[1] and v[0].replace('\0', '') != ''}
    return added


def catalogue_identity(patch, filename, flat_domain):
    """Match the recipe's PO file to the installed language and gettext domain."""
    if filename.startswith('poqm/'):
        return None
    path = Path(filename)
    # A top-level po/<lang>.po is flat even though "po" looks like a language code.
    if path.parent == Path('po'):
        if flat_domain:
            return path.stem, flat_domain
        raise SystemExit(f'{patch}: cannot map flat PO {filename} to a locale and domain in SOURCES')
    if path.parent.parent == Path('po'):
        return path.parent.name, path.stem
    if flat_domain:
        lang = path.stem.removeprefix(flat_domain + '_')
        if re.fullmatch(_LANGUAGE, lang):
            return lang, flat_domain
    if path.parent.name != 'po' and re.fullmatch(_LANGUAGE, path.parent.name):
        return path.parent.name, path.stem
    raise SystemExit(f'{patch}: cannot map PO {filename} to a locale and domain')


def _split_version(v):
    epoch = 0
    if ':' in v:
        e, v = v.split(':', 1)
        epoch = int(e)
    rev = ''
    if '-' in v:
        v, rev = v.rsplit('-', 1)
    return epoch, v, rev


def _cmp_part(a, b):
    def order(c):
        if c == '~':
            return -1
        if c.isdigit():
            return 0
        if c.isalpha():
            return ord(c)
        return ord(c) + 256

    while a or b:
        da = re.match(r'\D*', a).group(0)
        db = re.match(r'\D*', b).group(0)
        i = 0
        while i < max(len(da), len(db)):
            ca = order(da[i]) if i < len(da) else 0
            cb = order(db[i]) if i < len(db) else 0
            if ca != cb:
                return -1 if ca < cb else 1
            i += 1
        a, b = a[len(da):], b[len(db):]
        na = re.match(r'\d*', a).group(0)
        nb = re.match(r'\d*', b).group(0)
        a, b = a[len(na):], b[len(nb):]
        if int(na or 0) != int(nb or 0):
            return -1 if int(na or 0) < int(nb or 0) else 1
    return 0


def compare_versions(x, y):
    ex, vx, rx = _split_version(x)
    ey, vy, ry = _split_version(y)
    if ex != ey:
        return -1 if ex < ey else 1
    return _cmp_part(vx, vy) or _cmp_part(rx, ry)


class Version(str):
    def __lt__(self, other):
        return compare_versions(self, other) < 0

    def __gt__(self, other):
        return compare_versions(self, other) > 0


_FIELDS = {}


def deb_fields(deb):
    if deb in _FIELDS:
        return _FIELDS[deb]
    _FIELDS[deb] = _deb_fields(deb)
    return _FIELDS[deb]


def _deb_fields(deb):
    out = subprocess.run(['dpkg-deb', '-f', str(deb), 'Package', 'Source', 'Version', 'Architecture'],
                         capture_output=True, text=True)
    if out.returncode:
        raise SystemExit(f'{deb}: dpkg-deb -f failed: {out.stderr.strip()}')
    f = dict(l.split(': ', 1) for l in out.stdout.strip().split('\n') if ': ' in l)
    source = f.get('Source', f['Package']).split(' ')[0]
    return source, f['Version'], f['Architecture'], f['Package']


def candidates(source, stages, cohort_debs, repo):
    """{version: [deb paths]} of the amd64 and all debs of the source, across the three places."""
    found = {}
    paths = []
    for s in stages:
        paths += sorted(Path(s).glob('*.deb'))
    paths += [p for p in cohort_debs if p.is_file()]
    if repo:
        for d in Path(repo).glob(f'pool/*/*/{source}'):
            paths += sorted(d.glob('*.deb'))
    seen = set()
    for p in paths:
        if p.name in seen or '-dbgsym_' in p.name or '-lc-hr_' in p.name:
            continue
        # the file name is binary_version_arch.deb; read the control only for plausible files
        seen.add(p.name)
        src, ver, arch, pkg = deb_fields(p)
        if src != source or arch not in ('amd64', 'all'):
            continue
        found.setdefault(Version(ver), []).append(p)
    return found


def newest(found):
    return max(found, key=lambda v: _Key(v))


class _Key:
    def __init__(self, v):
        self.v = v

    def __lt__(self, o):
        return compare_versions(self.v, o.v) < 0


def catalogue(debs, wanted_domains, root_dir='usr/share/locale'):
    """{(lang, domain): {(msgctxt, msgid): msgstr}} read with msgunfmt from the debs' .mo files."""
    got = {}
    with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR')) as t:
        for i, deb in enumerate(debs):
            root = Path(t) / str(i)
            root.mkdir()
            tar = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(deb)], stdout=subprocess.PIPE)
            subprocess.run(['tar', '-x', '-C', str(root), '--wildcards', '*/LC_MESSAGES/*.mo'],
                           stdin=tar.stdout, stderr=subprocess.DEVNULL)
            tar.stdout.close()
            tar.wait()
            for mo in root.glob(root_dir + '/*/LC_MESSAGES/*.mo'):
                lang, dom = mo.parts[-3], mo.stem
                if dom not in wanted_domains:
                    continue
                po = subprocess.run(['msgunfmt', '--no-wrap', str(mo)], capture_output=True, text=True)
                if po.returncode:
                    raise SystemExit(f'{deb.name}: msgunfmt {lang}/{dom}.mo failed: {po.stderr.strip()}')
                got[(lang, dom)] = parse_po(po.stdout)
    return got


def locale_root(patch):
    spec = SOURCES.get(patch.name, ())
    return spec[2] if len(spec) > 2 else 'usr/share/locale'


def check_json_catalogue(source, locale_dir, version, debs):
    """Compare each recipe JSON value with the corresponding packaged value."""
    folder = TRANSLATIONS.parent / 'packages' / source / 'lang'
    expected = {path.name: json.loads(path.read_text(encoding='utf-8'))
                for path in sorted(folder.glob('*.json'))}
    installed_paths = {f'{locale_dir}/{name}': name for name in expected}
    if not expected:
        raise SystemExit(f'ERROR {source}: no JSON catalogues under {folder}')
    installed = {}
    for deb in debs:
        with subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(deb)], stdout=subprocess.PIPE) as payload:
            with tarfile.open(fileobj=payload.stdout, mode='r|') as archive:
                for member in archive:
                    name = installed_paths.get(member.name.removeprefix('./'))
                    if name and member.isfile():
                        with archive.extractfile(member) as contents:
                            installed[name] = json.load(contents)
            if payload.wait():
                raise SystemExit(f'ERROR {source}: cannot read {deb.name}')
    total = sum(map(len, expected.values()))
    bad = 0
    for name, values in expected.items():
        if name not in installed:
            print(f'FAIL {source} {name}: catalogue missing from {version}')
            bad += len(values)
            continue
        for key, value in values.items():
            if installed[name].get(key) != value:
                print(f'FAIL {source} {name}: missing or different value for {key} in {version}')
                bad += 1
    print(f'{"FAIL" if bad else "ok  "} {source}: {total - bad}/{total} JSON strings in {source} {version}')
    return bad


def short(ctxt, msgid):
    s = msgid.replace('\n', '\\n')
    s = s if len(s) <= 70 else s[:67] + '...'
    return (f'[{ctxt}] ' if ctxt else '') + s


def check_packages(args):
    cohort_debs = []
    if args.cohort and Path(args.cohort).is_file():
        cohort_debs = [Path(l.strip()) for l in Path(args.cohort).read_text().split('\n')
                       if l.strip() and not l.startswith('#')]
    repo = args.repo or os.path.realpath('/var/tmp/sparky-repo-current')
    failed = 0
    unreadable = 0
    only = set(args.only.split(',')) if args.only else None
    patches, skipped = catalogue_patches()
    for patch, why in skipped:
        if only is None or patch.name in only:
            print(f'skip {patch.name}: {why}')
    for patch in patches:
        if only is not None and patch.name not in only:
            continue
        if patch.name not in SOURCES:
            print(f'ERROR {patch.name}: not in SOURCES, so no package to look in')
            unreadable += 1
            continue
        source = SOURCES[patch.name][0]
        added = added_entries(patch)
        found = candidates(source, args.stages, cohort_debs, repo)
        if not found:
            print(f'ERROR {patch.name}: no built package of source {source}')
            unreadable += 1
            continue
        version = newest(found)
        debs = found[version]
        have = catalogue(debs, {d for (_, d) in added}, locale_root(patch))
        total = sum(len(v) for v in added.values())
        bad = 0
        for (lang, dom), entries in sorted(added.items()):
            cat = have.get((lang, dom))
            for (ctxt, msgid), msgstr in entries.items():
                if cat is None:
                    reason = f'{lang}/{dom}.mo is in no deb of {source} {version}'
                elif (ctxt, msgid) not in cat:
                    reason = f'msgid missing from {lang}/{dom}.mo of {source} {version}'
                elif cat[(ctxt, msgid)] != msgstr:
                    reason = f'msgstr differs in {lang}/{dom}.mo of {source} {version}'
                else:
                    continue
                print(f'FAIL {patch.name} {lang} {dom}: {short(ctxt, msgid)}: {reason}')
                bad += 1
        failed += bad
        print(f'{"FAIL" if bad else "ok  "} {patch.name}: {total - bad}/{total} added strings in {source} {version}')
    for source, locale_dir in JSON_CATALOGUES.items():
        if only is not None and source not in only:
            continue
        found = candidates(source, args.stages, cohort_debs, repo)
        if not found:
            print(f'ERROR {source}: no built package of source {source}')
            unreadable += 1
            continue
        version = newest(found)
        failed += check_json_catalogue(source, locale_dir, version, found[version])
    if unreadable:
        return 2
    return 1 if failed else 0


def check_gettext(args):
    libc = ctypes.CDLL(None, use_errno=True)
    libc.dgettext.restype = ctypes.c_char_p
    libc.dgettext.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    libc.bindtextdomain.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    libc.bind_textdomain_codeset.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    failed = 0
    for name in args.patches:
        patch = Path(name)
        added = added_entries(patch)
        total = bad = 0
        for (lang, dom), entries in sorted(added.items()):
            loc = LOCALES.get(lang, lang) + '.UTF-8'
            try:
                locale.setlocale(locale.LC_ALL, loc)
            except locale.Error:
                print(f'ERROR locale {loc} is not generated (localedef -i {LOCALES.get(lang, lang)} -f UTF-8 {loc})')
                return 2
            libc.bindtextdomain(dom.encode(), ('/' + locale_root(patch)).encode())
            libc.bind_textdomain_codeset(dom.encode(), b'UTF-8')
            for (ctxt, msgid), msgstr in entries.items():
                total += 1
                key = (ctxt + '\x04' + msgid) if ctxt else msgid
                got = libc.dgettext(dom.encode(), key.encode()).decode()
                if got == key:
                    print(f'FAIL {patch.name} {lang} {dom} under {loc}: {short(ctxt, msgid)}: not translated')
                    bad += 1
                elif got != msgstr.split('\0')[0]:
                    print(f'FAIL {patch.name} {lang} {dom} under {loc}: {short(ctxt, msgid)}: the translation is not the patch\'s')
                    bad += 1
                elif got == msgid and msgstr.split('\0')[0] != msgid:
                    print(f'FAIL {patch.name} {lang} {dom} under {loc}: {short(ctxt, msgid)}: translation equals the English')
                    bad += 1
        failed += bad
        print(f'{"FAIL" if bad else "ok  "} {patch.name}: {total - bad}/{total} found through gettext')
    return 1 if failed else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('stages', nargs='*', help='stage folders holding built .deb files')
    ap.add_argument('--cohort', default='/K3D/partners/round-next/cohort.list')
    ap.add_argument('--repo', help='the live repository (default: /var/tmp/sparky-repo-current)')
    ap.add_argument('--only', help='comma-separated patch names or JSON source packages')
    ap.add_argument('--gettext', action='store_true', help='the arguments are patch files; ask glibc gettext')
    args = ap.parse_args()
    if args.gettext:
        args.patches = args.stages
        return check_gettext(args)
    return check_packages(args)


if __name__ == '__main__':
    sys.exit(main())
