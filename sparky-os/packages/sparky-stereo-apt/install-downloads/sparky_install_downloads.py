# Created by Daniel Ramos (Capitain Jack) 2026/11/04
# Copyright 2026 under the GNU GPL3 License
"""Install-time downloads: what a package declares, whether the connection is metered, and the words every front end shows.

A package that downloads data while it is installed (its postinst fetches it) says so in its control file, which reaches
the Packages index, so apt-cache show and every front end can read it before anything is fetched:

    Sparky-Install-Download-Size: 1883333376
    Sparky-Install-Download-Source: https://sourceforge.net/projects/flightgear/files/release-2024.1/FlightGear-2024.1.5-data.txz/download

Size is the number of bytes, Source the address (https). There is no name for this in Debian's control fields, apt or
AppStream; the words are apt's own "Download size" and AppStream's <size type="download"> (bytes), after Debian's
"Installed-Size", with "Install-" in front because the download happens when the package is installed, and the edition's
"Sparky-" in front because dpkg's own advice for user-defined fields is a prefix of one's own, so a future official field
cannot collide (deb-src-control(5): "these user-defined fields will be using the global namespace, which might at some
point in the future collide with officially recognized fields"; the edition's Sparky-Lean-Code field does the same). A source
package carries them as XB-Sparky-Install-Download-Size and XB-Sparky-Install-Download-Source.

A third field says what the package does on a metered connection (queue row 748):

    Sparky-Install-Download-Metered: hold

"download" (the default, and what a package without the field does) downloads while it is set up, whatever the connection;
"hold" downloads nothing while NetworkManager says the connection is metered and keeps a problem whose Repair downloads it
(digiKam's model packages). The announcement says which: a package that holds is listed under its own sentence, and when every
listed package holds, the closing sentence says that nothing is downloaded during the installation.

Two front ends read it through this module: apt, in a terminal (the JSON hook of install-downloads), and Stereo APTus. A front end
that builds its own list of downloads from the declarations it read here may leave the field out: assess() takes it from the
declarations this module has read (by package and version), so every front end that reads through this module says the same.
"""
import json
import os
import re
import subprocess

FIELD_SIZE = 'Sparky-Install-Download-Size'
FIELD_SOURCE = 'Sparky-Install-Download-Source'
FIELD_METERED = 'Sparky-Install-Download-Metered'
METERED_BEHAVIOURS = ('download', 'hold')
OPTION = 'Sparky::Install-Downloads::Announce'
MODES = ('metered', 'always', 'never')
# this package's own words; LANGDIR is where a front end keeps its own (Stereo APTus links most of them here, and copies es.json)
OWN_LANGDIR = '/usr/share/sparky/sparky-stereo-apt/install-downloads'
LANGDIR = os.environ.get('SPARKY_INSTALL_DOWNLOADS_LANG', OWN_LANGDIR)
# the declarations read in this process, by (package, version): what a package does on a metered connection, for assess()
READ = {}
# NetworkManager's NMMetered (org.freedesktop.NetworkManager, property Metered)
NM_METERED = {0: 'unknown', 1: 'yes', 2: 'no', 3: 'guess-yes', 4: 'guess-no'}


def declaration(section):
    """The declared download of a package record (anything with .get), or None; ValueError says what is wrong with it.
    The dict has size and source, and metered: hold for a package that holds its download on a metered connection."""
    size = section.get(FIELD_SIZE)
    source = section.get(FIELD_SOURCE)
    behaviour = section.get(FIELD_METERED)
    if size is None and source is None:
        if behaviour is not None:
            raise ValueError('%s needs %s and %s' % (FIELD_METERED, FIELD_SIZE, FIELD_SOURCE))
        return None
    if size is None or source is None:
        raise ValueError('both %s and %s are needed' % (FIELD_SIZE, FIELD_SOURCE))
    size = size.strip()
    source = source.strip()
    if not re.fullmatch(r'[0-9]+', size) or int(size) <= 0:
        raise ValueError('%s is "%s", not a number of bytes' % (FIELD_SIZE, size))
    if not re.fullmatch(r'https://[^\s]+', source):
        raise ValueError('%s is "%s", not an https address' % (FIELD_SOURCE, source))
    behaviour = (behaviour or 'download').strip()
    if behaviour not in METERED_BEHAVIOURS:
        raise ValueError('%s is "%s"; it must be one of %s' % (FIELD_METERED, behaviour, ', '.join(METERED_BEHAVIOURS)))
    found = {'size': int(size), 'source': source}
    if behaviour == 'hold':
        found['metered'] = 'hold'
    name, version = section.get('Package'), section.get('Version')
    if name and version:
        READ[(name.strip(), version.strip())] = behaviour
    return found


def human(count):
    if count >= 1 << 30:
        return '%.2f GiB' % (count / (1 << 30))
    if count >= 1 << 20:
        return '%.1f MiB' % (count / (1 << 20))
    return '%.1f KiB' % (count / 1024)


def announce_mode(value):
    """The setting Sparky::Install-Downloads::Announce; (mode, problem or None)."""
    value = (value or 'metered').strip()
    if value in MODES:
        return value, None
    return 'metered', '%s is "%s"; it must be one of %s' % (OPTION, value, ', '.join(MODES))


def metered():
    """NetworkManager's answer: (state, detail). state is yes, no or unknown; the detail says what was read."""
    cmd = ['busctl', '--system', 'get-property', 'org.freedesktop.NetworkManager', '/org/freedesktop/NetworkManager',
           'org.freedesktop.NetworkManager', 'Metered']
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
    except FileNotFoundError:
        return 'unknown', 'busctl is not installed'
    except subprocess.TimeoutExpired:
        return 'unknown', 'NetworkManager did not answer within 5 seconds'
    if out.returncode:
        why = (out.stderr.strip().splitlines() or ['busctl failed'])[0]
        return 'unknown', 'NetworkManager did not answer: ' + why
    m = re.fullmatch(r'u (\d+)', out.stdout.strip())
    if not m or int(m.group(1)) not in NM_METERED:
        return 'unknown', 'NetworkManager answered "%s"' % out.stdout.strip()
    word = NM_METERED[int(m.group(1))]
    if word in ('yes', 'guess-yes'):
        return 'yes', word
    if word in ('no', 'guess-no'):
        return 'no', word
    return 'unknown', 'NetworkManager does not know (unknown)'


def language():
    values = os.environ.get('LANGUAGE', '').split(':')
    values += [os.environ.get('LC_ALL') or os.environ.get('LC_MESSAGES') or os.environ.get('LANG', 'C')]
    for value in values:
        value = value.split('.')[0].split('@')[0]
        if value.startswith('pt'):
            value = 'pt_BR'
        elif value in ('zh_TW', 'zh_HK', 'zh_MO'):
            value = 'zh_TW'
        elif value.startswith('zh'):
            value = 'zh_CN'
        for candidate in (value, value.split('_')[0]):
            if re.fullmatch(r'[A-Za-z]{2,3}(_[A-Za-z]+)?', candidate) and os.path.isfile(os.path.join(LANGDIR, candidate + '.json')):
                return candidate
    return 'en'


def messages():
    """The words in the person's language: English, then the language, each from this package's own files and then from a front end's
    own (LANGDIR), so a front end that keeps a copy made before a sentence existed (Stereo APTus' es.json) still says it in that language."""
    code = language()
    text = {}
    for name in ('en',) if code == 'en' else ('en', code):
        for folder in dict.fromkeys((OWN_LANGDIR, LANGDIR)):
            path = os.path.join(folder, name + '.json')
            if os.path.isfile(path):
                with open(path, encoding='utf-8') as stream:
                    text.update(json.load(stream))
    if not text:
        raise FileNotFoundError(os.path.join(LANGDIR, 'en.json'))
    return text


def holds(download):
    """Whether a listed download is held on a metered connection: its own metered key, else the declaration read for its package
    and version."""
    if 'metered' in download:
        return download['metered'] == 'hold'
    return READ.get((download.get('package'), download.get('version'))) == 'hold'


def assess(downloads, mode='metered', question='asked', state=None):
    """What a front end shows. downloads: [{package, version, size, source, metered (optional)}]. Returns a dict:
    announce (bool), state (yes, no, unknown), detail, downloads (with size_text, and held: true for a package that downloads nothing
    on this metered connection) and text (the lines, in the person's language).
    question: asked (apt will ask "Do you want to continue?"), not-asked (only the named packages are installed, apt asks nothing)
    or unattended (-y). The last line is always the closing sentence (Stereo APTus leaves it out)."""
    result = {'announce': False, 'state': 'no', 'detail': '', 'mode': mode, 'downloads': [], 'text': []}
    if not downloads or mode == 'never':
        return result
    if state is None:
        state = metered() if mode == 'metered' else ('no', 'not asked')
    result['state'], result['detail'] = state
    if mode == 'metered' and state[0] == 'no':
        return result
    msg = messages()
    result['announce'] = True
    # a package that holds downloads nothing only while the connection is metered (its postinst asks the same metered())
    result['downloads'] = [dict(d, size_text=human(d['size']), held=state[0] == 'yes' and holds(d)) for d in downloads]
    lines = []
    if state[0] == 'yes':
        lines.append(msg['metered'].format(detail=state[1]))
    elif state[0] == 'unknown':
        lines.append(msg['unknown'].format(why=state[1]))
    loading = [d for d in result['downloads'] if not d['held']]
    held = [d for d in result['downloads'] if d['held']]
    if loading:
        lines.append(msg['intro'])
        for d in loading:
            lines.append(msg['line'].format(package=d['package'], size=d['size_text'], source=d['source']))
    if held:
        lines.append(msg['intro_held'])
        for d in held:
            lines.append(msg['line'].format(package=d['package'], size=d['size_text'], source=d['source']))
    if loading:
        lines.append({'asked': msg['ask'], 'not-asked': msg['noquestion'], 'unattended': msg['unattended']}[question])
    else:
        lines.append(msg['held_only'])
    result['text'] = lines
    return result


def declaring(cache=None):
    """{package name: declaration, or the ValueError that says what is wrong with it} for the candidate version of every package in apt's
    cache that declares an install-time download: one pass over the records, the text tested before it is parsed. Returns it with the cache."""
    import apt_pkg
    apt_pkg.init()
    cache = cache or apt_pkg.Cache(None)
    policy = apt_pkg.Policy(cache)
    records = apt_pkg.PackageRecords(cache)
    found = {}
    for package in cache.packages:
        version = policy.get_candidate_ver(package)
        if version is None or not version.file_list:
            continue
        records.lookup(version.file_list[0])
        text = records.record
        if FIELD_SIZE not in text and FIELD_SOURCE not in text:
            continue
        try:
            wanted = declaration(apt_pkg.TagSection(text))
        except ValueError as error:
            found[package.name] = error
            continue
        if wanted:
            wanted['version'] = version.ver_str
            found[package.name] = wanted
    return found, cache


def installed_declaration(cache, name):
    """The declaration of the version of NAME that is installed now, or None (not installed, or it declares nothing)."""
    import apt_pkg
    try:
        package = cache[name]
    except KeyError:
        return None
    version = package.current_ver
    if version is None or not version.file_list:
        return None
    records = apt_pkg.PackageRecords(cache)
    for entry in version.file_list:
        records.lookup(entry)
        try:
            found = declaration(apt_pkg.TagSection(records.record))
        except ValueError:
            return None
        if found:
            return found
    return None


def dependants(cache, names):
    """The names of every package that depends, through Depends, Pre-Depends or Recommends (and through what a package Provides), on one of
    NAMES: the packages whose installation can bring one of them in. A superset of what apt would choose; the exact answer is apt's own."""
    import apt_pkg
    kinds = {'Depends', 'PreDepends', 'Recommends'}
    seen = set()
    queue = list(names)
    while queue:
        name = queue.pop()
        if name in seen:
            continue
        seen.add(name)
        try:
            package = cache[name]
        except KeyError:
            continue
        called = {name}
        for version in package.version_list:
            called.update(provided[0] for provided in version.provides_list)
        for each in called:
            try:
                target = cache[each]
            except KeyError:
                continue
            for dependency in target.rev_depends_list:
                if dependency.dep_type in kinds:
                    queue.append(dependency.parent_pkg.name)
    return seen
