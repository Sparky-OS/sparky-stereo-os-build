# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: MIT
"""Signed archive inputs for the link gate, without installing packages.

APT solves the exact supplied .debs against an empty status database. Its early
APT_CONFIG bootstrap excludes workstation configuration, hooks and credentials.
Only the signed indexes, hash-verified archive bytes and explicit local inputs
can contribute files to the execution root. No maintainer scripts are run.
"""

from __future__ import annotations

import copy
import fnmatch
import hashlib
import io
import itertools
from functools import lru_cache
from http.client import IncompleteRead
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import signal
import time
import subprocess
import tarfile
import tempfile
from urllib.parse import unquote, urlsplit
from urllib.request import urlopen

from . import package, parallel

# The control fields a downloaded archive must share with its signed index record.
RELATIONSHIPS = ('Depends', 'Pre-Depends', 'Provides', 'Conflicts', 'Breaks', 'Multi-Arch')
# One apt-cache show call asks for at most this many identities and argument bytes,
# far below the kernel's argument limit.
SHOW_ARGUMENTS = 1024
SHOW_BYTES = 128 << 10
# The APT preferences a supplied package ships: its files in this folder, at most this many bytes each.
PREFERENCES_PARTS = PurePosixPath('/etc/apt/preferences.d')
PREFERENCES_MAX = 1 << 20


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def fields(text):
    result = {}
    key = None
    for line in text.splitlines():
        if line.startswith((' ', '\t')) and key:
            result[key] += '\n' + line
        elif ':' in line:
            key, value = line.split(':', 1)
            result[key] = value.strip()
    return result


def control(deb):
    run = subprocess.run(['dpkg-deb', '-f', str(deb)], capture_output=True, text=True)
    if run.returncode:
        raise package.Invalid(f'{deb}: invalid Debian archive: {run.stderr.strip()}')
    obj = fields(run.stdout)
    for key in ('Package', 'Version', 'Architecture'):
        if not obj.get(key):
            raise package.Invalid(f'{deb}: missing {key}')
    return obj


def shipped_paths(deb):
    """The files a package ships, as its control members name them, without reading its data.

    Its conffiles (deb-conffiles(5); a remove-on-upgrade entry is not shipped) and the files of its
    md5sums (deb-md5sums(5), which lists the others): Debian Policy 10.7.3 makes every file shipped in
    /etc a conffile, and a package that does not (sparky-stereo-apt before 20261031.1) still lists the
    file in its md5sums. Only a package without md5sums has its data listed.
    """
    run = subprocess.run(['dpkg-deb', '--ctrl-tarfile', str(deb)], capture_output=True)
    if run.returncode:
        raise package.Invalid(f'{deb}: invalid Debian archive: {run.stderr.decode(errors="replace").strip()}')
    paths, md5sums = [], False
    with tarfile.open(fileobj=io.BytesIO(run.stdout)) as tar:
        for member in tar:
            name = os.path.normpath(member.name)
            if name not in ('conffiles', 'md5sums') or not member.isfile():
                continue
            for line in tar.extractfile(member).read().decode(errors='replace').splitlines():
                words = line.split()
                if name == 'conffiles' and words and 'remove-on-upgrade' not in words[:-1]:
                    paths.append(words[-1])
                elif name == 'md5sums' and len(words) > 1:
                    paths.append('/' + line.split(None, 1)[1].lstrip('/'))
            md5sums = md5sums or name == 'md5sums'
    if not md5sums:
        paths += data_paths(deb)
    return paths


def data_paths(deb):
    """Every non-directory path of a package's data, read as a stream (the data can be large)."""
    proc = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(deb)], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        with tarfile.open(fileobj=proc.stdout, mode='r|*') as tar:
            paths = ['/' + os.path.normpath(m.name).lstrip('/') for m in tar if not m.isdir()]
        while proc.stdout.read(1 << 20):
            pass
    except BaseException:
        proc.kill()
        raise
    finally:
        proc.stdout.close()
        err = proc.stderr.read()
        proc.stderr.close()
        proc.wait()
    if proc.returncode:
        raise package.Invalid(f'{deb}: invalid Debian archive: {err.decode(errors="replace").strip()}')
    return paths


def preference_names(paths):
    """Names of the files a package ships directly in /etc/apt/preferences.d, the folder APT reads."""
    names = set()
    for path in map(PurePosixPath, paths):
        if path.parent == PREFERENCES_PARTS and path.name not in ('', '.', '..') and '\n' not in path.name:
            names.add(path.name)
    return sorted(names)


def policy_relations(value):
    """Binary Conflicts/Provides entries; dependency choices remain entirely APT's job."""
    for entry in value.split(','):
        if not entry.strip():
            continue
        match = re.fullmatch(r'\s*([a-z0-9][a-z0-9+.-]*)(?::([a-z0-9-]+))?'
                             r'(?:\s*\((<<|<=|=|>=|>>)\s*([^\s()]+)\))?\s*', entry)
        if not match:
            raise package.Invalid(f'unsupported binary policy relationship: {entry!r}')
        yield match.groups()


@lru_cache(maxsize=4096)
def version_matches(version, operator, wanted):
    result = subprocess.run(['dpkg', '--compare-versions', version, operator, wanted])
    if result.returncode not in (0, 1):
        raise package.Invalid(f'invalid policy version comparison: {version} {operator} {wanted}')
    return result.returncode == 0


def conditional_policies(inputs, arch):
    """Policy owners in a real Conflicts edge in this supplied universe, in either direction.

    Match concrete and versioned virtual names, including one-sided conflicts. A self-conflict
    through Provides does not exclude the providing package (Debian Policy 7.5).
    The final APT solve still validates the complete selected closure, including archive packages.
    """
    providers = {}
    for item in inputs:
        obj = item['control']
        aliases = [(obj['Package'], None, '=', obj['Version'])] + list(policy_relations(obj.get('Provides', '')))
        for name, qualifier, operator, version in aliases:
            if qualifier not in (None, 'any', 'native', arch):
                continue
            providers.setdefault(name, []).append((item, version))
    conditional = set()
    for item in inputs:
        for name, qualifier, operator, wanted in policy_relations(item['control'].get('Conflicts', '')):
            if qualifier not in (None, 'any', 'native', arch):
                continue
            for other, version in providers.get(name, ()):
                if item is other:
                    continue
                if operator and (version is None or not version_matches(version, operator, wanted)):
                    continue
                for owner in (item, other):
                    if owner['preferences']:
                        conditional.add(owner['sha256'])
    return conditional


class PolicySolveFailure(package.Invalid):
    """APT refused this policy selection; another coinstallable selection may resolve it."""


def conflict_edge(first, second, arch):
    """True when `first` declares a Conflicts entry that `second` (its name or a Provides) satisfies."""
    aliases = [(second['Package'], None, '=', second['Version'])] + list(policy_relations(second.get('Provides', '')))
    for name, qualifier, operator, wanted in policy_relations(first.get('Conflicts', '')):
        if qualifier not in (None, 'any', 'native', arch):
            continue
        for alias, alias_qualifier, alias_operator, version in aliases:
            if alias != name or alias_qualifier not in (None, 'any', 'native', arch):
                continue
            if operator and (version is None or not version_matches(version, operator, wanted)):
                continue
            return True
    return False


def policy_selectors(data):
    """The Package tokens of the records of an APT preferences file (apt_preferences(5), "Package" field)."""
    tokens = []
    for line in data.decode(errors='replace').splitlines():
        if line.startswith('Package:'):
            tokens.extend(line.split(':', 1)[1].split())
    return tokens


def selector_matches(token, obj, arch):
    """Whether one Package token of a preferences record names this binary package.

    apt_preferences(5): a binary name, "src:" and a source name, a glob(7) expression or a /regular expression/,
    with an architecture qualifier (":any", ":native" or an architecture) after a name.
    """
    source = token.startswith('src:')
    if source:
        token = token[4:]
    regex = len(token) > 2 and token.startswith('/') and token.endswith('/')
    if not regex and ':' in token:
        token, qualifier = token.rsplit(':', 1)
        if qualifier not in ('any', 'native', obj['Architecture']) and not (obj['Architecture'] == 'all' and qualifier == arch):
            return False
    name = obj.get('Source', obj['Package']).split()[0] if source else obj['Package']
    if regex:
        return re.search(token[1:-1], name) is not None
    return fnmatch.fnmatchcase(name, token)


def policy_priority(data, obj, arch):
    """The priority an APT preferences file gives this package version, by its version records: the first record whose
    Package tokens name it and whose "Pin: version GLOB" matches its version (apt_preferences(5): "The first specific-form
    record matching an available package version determines the priority of the package version"); None when no such
    record names it. Records pinned by release or origin do not say anything about one supplied version here."""
    for paragraph in data.decode(errors='replace').split('\n\n'):
        fields = {}
        for line in paragraph.splitlines():
            if ':' in line and not line.startswith('#'):
                key, value = line.split(':', 1)
                fields[key.strip()] = value.strip()
        tokens = fields.get('Package', '').split()
        pin = fields.get('Pin', '')
        if not tokens or not pin.startswith('version ') or 'Pin-Priority' not in fields:
            continue
        if fnmatch.fnmatchcase(obj['Version'], pin[len('version '):].strip()) and \
                any(selector_matches(token, obj, arch) for token in tokens):
            try:
                return int(fields['Pin-Priority'])
            except ValueError:
                return None
    return None


def hard_dependencies(obj):
    """Names a package needs in every plan: a Depends or Pre-Depends group with one alternative."""
    names = set()
    for field in ('Depends', 'Pre-Depends'):
        for group in obj.get(field, '').split(','):
            if group.strip() and '|' not in group:
                names.add(re.split(r'[\s(:]', group.strip(), maxsplit=1)[0])
    return names


def identity(obj):
    return tuple(obj[k] for k in ('Package', 'Version', 'Architecture'))


def show_batches(identities):
    """Exact NAME:ARCH=VERSION arguments for apt-cache show, in bounded calls."""
    batch, size = [], 0
    for name, version, arch in identities:
        argument = f'{name}:{arch}={version}'
        if batch and (len(batch) == SHOW_ARGUMENTS or size + len(argument) + 1 > SHOW_BYTES):
            yield batch
            batch, size = [], 0
        batch.append(argument)
        size += len(argument) + 1
    if batch:
        yield batch


def rooted(root, name, follow=True):
    """Resolve archive symlinks as the future root sees them, never on the host."""
    pending = list(PurePosixPath(name).parts)
    parts = []
    links = 0
    while pending:
        item = pending.pop(0)
        if item == '//':
            raise package.Invalid(f'ambiguous double-slash archive anchor: {name}')
        if item in ('/', '.', ''):
            continue
        if item == '..':
            if not parts:
                raise package.Invalid(f'archive path escapes root: {name}')
            parts.pop()
            continue
        path = root.joinpath(*parts, item)
        if not path.is_relative_to(root):
            raise package.Invalid(f'archive path escapes root: {name}')
        if path.is_symlink() and (pending or follow):
            links += 1
            if links > 40:
                raise package.Invalid(f'archive symlink cycle: {name}')
            target = os.readlink(path)
            if target.startswith('/'):
                parts = []
            pending = list(PurePosixPath(target).parts) + pending
        else:
            parts.append(item)
    return root.joinpath(*parts)


class UnmodeledDiversion(package.Invalid):
    """A preinst outside the bounded grammar cannot authorize a redirect."""


def preinst_script(deb):
    """Read the canonical executable preinst from a Debian control archive."""
    proc = subprocess.Popen(['dpkg-deb', '--ctrl-tarfile', str(deb)], stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE)
    script = None
    try:
        with tarfile.open(fileobj=proc.stdout, mode='r|') as tar:
            for member in tar:
                name = PurePosixPath(member.name)
                if name.is_absolute() or '..' in name.parts:
                    raise package.Invalid(f'{deb}: unsafe control member {member.name}')
                if name != PurePosixPath('preinst'):
                    continue
                if (member.name not in ('preinst', './preinst') or script is not None or not member.isreg()
                        or not member.mode & 0o111 or member.size > 65536):
                    raise package.Invalid(f'{deb}: unsupported preinst control member')
                script = tar.extractfile(member).read().decode('utf-8')
        error = proc.stderr.read().decode(errors='replace')
        if proc.wait():
            raise package.Invalid(f'{deb}: cannot read control archive: {error}')
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.communicate()
    return script


def static_diversions(deb, obj, *, script=None):
    """Read a bounded, complete preinst grammar, never execute shell code.

    Only literal install/upgrade diversions are understood. Debian Policy's
    package diversion exempts the declaring package.
    """
    if script is None:
        script = preinst_script(deb)
    if script is None:
        return []
    # Only LF delimits shell lines. Full-line comments may contain UTF-8, but
    # executable tokens remain ASCII. Reject controls even within comments.
    # Never let removing a comment join an escaped newline to later code.
    physical = script.split('\n')
    invalid = any((ord(c) < 32 and c not in '\t\n') or ord(c) == 127 for c in script)
    lines = []
    continued = False
    for line in physical:
        stripped = line.strip(' \t')
        comment = line.lstrip(' \t').startswith('#')
        if continued and (not stripped or comment or not line.startswith((' ', '\t'))):
            invalid = True
        if comment:
            # Conservative: no escaped-line spelling even in a comment.
            invalid |= line.endswith('\\')
        elif stripped:
            invalid |= any(ord(c) > 126 for c in line)
            if continued:
                lines[-1] = lines[-1][:-1] + stripped
            else:
                lines.append(stripped)
        continued = not comment and line.endswith('\\')
        if continued and (not stripped.endswith(' \\') or not lines[-1].startswith('dpkg-divert ')):
            invalid = True
    invalid |= continued
    if invalid:
        if 'dpkg-divert' in script:
            raise UnmodeledDiversion(f'{deb}: unsupported non-ASCII or non-LF token/control or continuation in diversion preinst')
        return []
    text = '\n'.join(lines)
    if 'dpkg-divert' not in text:
        return []
    literal = r'/[A-Za-z0-9_./+-]+'
    loop = re.fullmatch(
        r'set -e\nif \[ "\$1" = "install" \] \|\| \[ "\$1" = "upgrade" \]; then\n'
        r'for (?P<var>[a-z][a-z0-9_]*) in (?P<paths>' + literal + r'(?: ' + literal + r')*); do\n'
        r'dpkg-divert (?:--quiet )?--package (?P<owner>[a-z0-9][a-z0-9+.-]*) --add --rename '
        r'--divert "\$(?P=var)(?P<suffix>\.[A-Za-z0-9_.+-]+)" "\$(?P=var)"\n'
        r'done\nfi\nexit 0', text)
    direct = re.fullmatch(
        r'set -e\nif \[ "\$1" = (?:install|"install") \] \|\| '
        r'\[ "\$1" = (?:upgrade|"upgrade") \]; then\n'
        r'(?P<commands>(?:(?:dpkg-divert [^\n]+|mkdir -p ' + literal + r')\n)+)fi\nexit 0', text)
    pending = re.fullmatch(
        r'set -e\nif \[ "\$1" = install \] \|\| \[ "\$1" = upgrade \]; then\n'
        r'(?P<var>(?!before=)[a-z][a-z0-9_]*)=(?P<path>' + literal + r')\n'
        r'before=\$\(dpkg-divert --listpackage "\$(?P=var)"\)\n'
        r'dpkg-divert --package (?P<owner>[a-z0-9][a-z0-9+.-]*) --add --rename '
        r'--divert "\$(?P=var)(?P<suffix>\.[A-Za-z0-9_.+-]+)" "\$(?P=var)" >/dev/null\n'
        r'if \[ -z "\$before" \] && \[ -e "\$(?P=var)\.dpkg-new" \] && '
        r'\[ ! -e "\$(?P=var)(?P=suffix)\.dpkg-new" \]; then\n'
        r'mv "\$(?P=var)\.dpkg-new" "\$(?P=var)(?P=suffix)\.dpkg-new"\n'
        r'fi\nfi\nexit 0', text)
    declarations = []
    if loop:
        declarations = [(loop['owner'], source, source + loop['suffix'])
                        for source in loop['paths'].split(' ')]
    elif direct:
        directories, used_parents = set(), set()
        for command in direct['commands'].splitlines():
            if command.startswith('mkdir -p '):
                directory = command[len('mkdir -p '):]
                if (directory.startswith('//') or str(PurePosixPath(directory)) != directory
                        or '..' in PurePosixPath(directory).parts or directory in used_parents):
                    raise UnmodeledDiversion(f'{deb}: unsafe or late diversion parent directory')
                directories.add(directory)
                continue
            match = re.fullmatch(
                r'dpkg-divert (?:--quiet )?--package (?P<owner>[a-z0-9][a-z0-9+.-]*) '
                r'--add --rename --divert (?P<target>' + literal + r') (?P<source>' + literal + r')'
                r'(?: >/dev/null)?', command)
            if not match:
                raise UnmodeledDiversion(f'{deb}: unsupported direct diversion command')
            declarations.append((match['owner'], match['source'], match['target']))
            used_parents.add(str(PurePosixPath(match['target']).parent))
        if directories - used_parents:
            raise UnmodeledDiversion(f'{deb}: directory is not a literal diversion destination parent')
    elif pending:
        # The guarded move changes nothing in a data-only root, which has
        # no pending .dpkg-new files.
        source = pending['path']
        declarations = [(pending['owner'], source, source + pending['suffix'])]
    if not declarations or not script.startswith('#!/bin/sh\n'):
        raise UnmodeledDiversion(f'{deb}: unsupported dynamic or unrecognized diversion preinst')
    result = []
    for owner, source, target in declarations:
        if owner != obj['Package']:
            raise package.Invalid(f'{deb}: diversion owner differs from package identity')
        if any(path.startswith('//') or str(PurePosixPath(path)) != path or '..' in PurePosixPath(path).parts
               for path in (source, target)):
            raise package.Invalid(f'{deb}: unsafe diversion path {source}')
        result.append({'source': source, 'target': target, 'owner': obj['Package'],
                       'archive_sha256': digest(deb),
                       'preinst_sha256': hashlib.sha256(script.encode()).hexdigest()})
    return result


def diversion_map(archives, root, unmodeled=None):
    """Bind static declarations to the selected archives before merging data."""
    result, targets = {}, set()
    for deb, obj in archives:
        try:
            declarations = static_diversions(deb, obj)
        except UnmodeledDiversion as exc:
            if unmodeled is None:
                raise
            # As before, arbitrary scripts are not part of a data-only root.
            # This grants no collision exception or filesystem operation.
            unmodeled.append({'identity': identity(obj), 'archive_sha256': digest(deb), 'reason': str(exc)})
            continue
        for row in declarations:
            source = rooted(root, row['source'], follow=False)
            target = rooted(root, row['target'], follow=False)
            if source in result or source in targets or target in result or target in targets:
                raise package.Invalid(f'{deb}: conflicting or chained diversion at {row["source"]}')
            row['resolved_target'] = str(target.relative_to(root))
            result[source] = row
            targets.add(target)
    return result


def unpack(deb, root, check_space=None, diversions=None, package_name=None):
    """Merge data only; reject conflicting paths, traversal and special files."""
    check_space = check_space or (lambda required: space(root, required))
    proc = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(deb)], stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE)
    try:
        with tarfile.open(fileobj=proc.stdout, mode='r|') as tar:
            for member in tar:
                if '..' in PurePosixPath(member.name).parts or member.name.startswith('/'):
                    raise package.Invalid(f'{deb}: unsafe archive path: {member.name}')
                check_space((member.size if member.isreg() else 0) + 16384)
                path = rooted(root, member.name, follow=False)
                if diversions:
                    # A declared path must not acquire a different meaning as
                    # other packages introduce symlinks during extraction.
                    for original, row in diversions.items():
                        if (rooted(root, row['source'], follow=False) != original or
                                rooted(root, row['target'], follow=False) != root / row['resolved_target']):
                            raise package.Invalid(f'{deb}: diversion crosses an archive symlink')
                    targets = {rooted(root, row['target'], follow=False) for row in diversions.values()}
                    if path in targets:
                        raise package.Invalid(f'{deb}: diversion destination already supplied: {member.name}')
                    if path in diversions:
                        row = diversions[path]
                        # dpkg installs the declaring package's own file at the original path, whatever
                        # its type: a symbolic link there is how a package displaces a conffile
                        # (Debian Policy: "Do not attempt to divert a conffile"). Every other
                        # package's file goes to the diverted path and must be a regular file.
                        owner = package_name == row['owner']
                        if not member.isreg() and not (owner and member.issym()):
                            raise package.Invalid(f'{deb}: diversion requires a regular file: {member.name}')
                        if not owner:
                            path = rooted(root, row['target'], follow=False)
                path.parent.mkdir(parents=True, exist_ok=True)
                exists = path.exists() or path.is_symlink()
                if member.isdir():
                    if exists and not rooted(root, member.name).is_dir():
                        raise package.Invalid(f'{deb}: directory conflicts at {member.name}')
                    if not exists:
                        path.mkdir(mode=member.mode & 0o777)
                elif member.issym():
                    if diversions and any(path in source.parents or path in (root / row['resolved_target']).parents
                                          for source, row in diversions.items()):
                        raise package.Invalid(f'{deb}: diversion crosses an archive symlink')
                    # Validate even dangling targets; retain their in-root spelling.
                    rooted(root, str(PurePosixPath(member.name).parent / member.linkname)
                           if not member.linkname.startswith('/') else member.linkname)
                    if exists:
                        if not path.is_symlink() or os.readlink(path) != member.linkname:
                            raise package.Invalid(f'{deb}: symlink conflicts at {member.name}')
                    else:
                        path.symlink_to(member.linkname)
                elif member.isreg() or member.islnk():
                    source = tar.extractfile(member) if member.isreg() else None
                    target = rooted(root, member.linkname) if member.islnk() else None
                    if target and diversions and target in diversions and package_name != diversions[target]['owner']:
                        target = rooted(root, diversions[target]['target'], follow=False)
                    if exists:
                        if path.is_symlink() or not path.is_file():
                            raise package.Invalid(f'{deb}: file conflicts at {member.name}')
                        old_hash = digest(path)
                        new_hash = digest(target) if target else hashlib.file_digest(source, 'sha256').hexdigest()
                        if old_hash != new_hash or path.stat().st_mode & 0o777 != member.mode & 0o777:
                            raise package.Invalid(f'{deb}: different payloads at {member.name}')
                    else:
                        if target:
                            if not target.is_file():
                                raise package.Invalid(f'{deb}: missing hardlink target {member.linkname}')
                            with target.open('rb') as source, path.open('xb') as stream:
                                copy_stream(source, stream, check_space)
                        else:
                            with path.open('xb') as stream:
                                copy_stream(source, stream, check_space)
                        path.chmod(member.mode & 0o777)
                else:
                    raise package.Invalid(f'{deb}: unsupported special file {member.name}')
        error = proc.stderr.read().decode(errors='replace')
        if proc.wait():
            raise package.Invalid(f'{deb}: cannot unpack: {error}')
    finally:
        if proc.poll() is None:
            proc.kill()
        proc.communicate()


def space(path, required=0, minimum=2 << 30, root_minimum=1 << 30):
    """Refuse writes before either the scratch or root filesystem floor is crossed (the house floors by default, ORDER 638:
    1 GiB on the root file system, 2 GiB on another disk)."""
    path = Path(path)
    root_free = shutil.disk_usage('/').free
    if root_free < root_minimum:
        raise package.NoSpace(f'/: free space {root_free} is below root floor {root_minimum}')
    floor = max(minimum, root_minimum) if path.stat().st_dev == Path('/').stat().st_dev else minimum
    available = shutil.disk_usage(path).free
    if available - required < floor:
        raise package.NoSpace(f'{path}: insufficient space: {available} free, {required} requested, floor {floor}')
    # Bind mounts and overlay roots can report different device IDs while sharing
    # backing storage. Reserve the same write against the root floor as well.
    if root_free - required < root_minimum:
        raise package.NoSpace(f'/: insufficient space: {root_free} free, {required} requested, floor {root_minimum}')


def copy_stream(source, target, check_space):
    while True:
        block = source.read(1 << 20)
        if not block:
            break
        check_space(len(block) + 16384)
        target.write(block)


def inventory(root, output):
    """Retain hashes and symlink targets before releasing a reconstructable root."""
    with output.open('w') as stream:
        for base, dirs, names in os.walk(root, followlinks=False):
            for name in sorted(dirs + names):
                path = Path(base) / name
                relative = str(path.relative_to(root))
                if path.is_symlink():
                    stream.write(json.dumps({'path': relative, 'target': os.readlink(path)}) + '\n')
                elif path.is_file():
                    stream.write(json.dumps({'path': relative, 'size': path.stat().st_size,
                                             'sha256': digest(path)}) + '\n')


def frozen(path):
    """What a context freezes of one supplied archive: its identity, digest and shipped preferences."""
    path = Path(path).resolve()
    stat = path.stat()
    stamp = (stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns)
    obj = {'path': path, 'control': control(path), 'sha256': digest(path), 'size': stat.st_size, 'stamp': stamp,
           'preferences': preference_names(shipped_paths(path))}
    current = path.stat()
    if stamp != (current.st_dev, current.st_ino, current.st_size, current.st_mtime_ns, current.st_ctime_ns):
        raise package.Invalid(f'{path}: supplied input changed during verification')
    return obj


def _lists_linked(source, target):
    # apt replaces a list file by renaming a new one over it, so a linked list is never written through
    if Path(source).parent.name == 'lists':
        os.link(source, target)
    else:
        shutil.copy2(source, target)


class ExecutionUnavailable(package.Invalid):
    """The execution environment failed, so baseline error comparison is invalid."""


class Archive:
    """One architecture and one frozen set of signed indexes per comparison.

    Configuration is a JSON list of {uri, suite, components, keyring} sources.
    HTTPS archives and explicit file: fixture archives are accepted. A suite ending
    in "/" is an exact path (a flat repository) with no components (sources.list(5)).
    The optional architectures list limits a source to those architectures, like
    sources.list's Architectures option. The optional check_valid_until=false is for
    immutable snapshots with expired Release dates; it never disables signature or
    hash verification. The APT preferences that the supplied edition packages ship
    apply after the gate's own exact pins, as on a system that has them installed.
    """

    def __init__(self, config, scratch, arch, min_free_gib=None, root_min_free_gib=1, frozen_view=None):
        self.arch = arch
        self.scratch = Path(scratch).resolve()
        ancestor = self.scratch
        while not ancestor.exists():
            ancestor = ancestor.parent
        if min_free_gib is None:       # the house floor of the scratch's disk
            min_free_gib = 1 if ancestor.stat().st_dev == Path('/').stat().st_dev else 2
        if min_free_gib < 1 or root_min_free_gib < 1:
            raise package.Invalid('space floors cannot be below the house floor of 1 GiB')
        self.minimum, self.root_minimum = min_free_gib << 30, root_min_free_gib << 30
        space(ancestor, 1 << 20, self.minimum, self.root_minimum)
        self.scratch.mkdir(parents=True, exist_ok=True)
        self.ensure_space(1 << 20)
        self._inputs, self._indexes, self._active, self._records = {}, set(), set(), {}
        self._preferences, self.policy, self._conditional = {}, [], {}
        self.universes = self.scratch / 'universes'
        self.universes.mkdir(exist_ok=True)
        self.base = Path(tempfile.mkdtemp(prefix=f'link-{arch}-', dir=self.scratch))
        self.cache = self.scratch / 'sha256'
        self.cache.mkdir(exist_ok=True)
        self.env = {'PATH': '/usr/sbin:/usr/bin:/sbin:/bin', 'LC_ALL': 'C', 'LANGUAGE': 'C',
                    'DEBIAN_FRONTEND': 'noninteractive', 'HOME': str(self.base),
                    'APT_CONFIG': str(self.base / 'apt.conf')}
        self.sources = json.loads(Path(config).read_text())
        if not isinstance(self.sources, list) or not self.sources:
            raise package.Invalid('archive configuration must be a nonempty JSON source list')
        for name in ('etc/parts', 'etc/sources.list.d', 'etc/preferences.d', 'etc/auth.conf.d',
                     'etc/trusted.gpg.d', 'state/lists/partial', 'cache/archives/partial', 'log', 'inputs'):
            (self.base / name).mkdir(parents=True)
        (self.base / 'state/status').touch()
        (self.base / 'etc/apt.conf').touch()
        (self.base / 'etc/preferences').touch()
        lines, self.skipped_sources = [], []
        for index, source in enumerate(self.sources):
            if set(source) - {'uri', 'suite', 'components', 'keyring', 'check_valid_until', 'architectures'}:
                raise package.Invalid('unknown archive source configuration field')
            uri = source['uri'].rstrip('/')
            parsed = urlsplit(uri)
            if (parsed.scheme not in ('https', 'file') or parsed.username or parsed.password
                    or parsed.query or parsed.fragment or re.search(r'[\s"\\\[\]]', uri)
                    or (parsed.scheme == 'https' and not parsed.hostname)
                    or (parsed.scheme == 'file' and parsed.netloc)):
                raise package.Invalid(f'archive requires an explicit public HTTPS or file URI: {uri}')
            suite = source['suite']
            components = source.get('components', [])
            # sources.list(5): a suite that ends with "/" is an exact path and takes no
            # components; any other suite needs at least one.
            flat = isinstance(suite, str) and suite.endswith('/')
            if (not isinstance(suite, str) or not re.fullmatch(r'[a-zA-Z0-9._/-]+', suite)
                    or not isinstance(components, list) or bool(components) == flat):
                raise package.Invalid('invalid archive suite or components')
            if any(not isinstance(c, str) or not re.fullmatch(r'[a-zA-Z0-9._/-]+', c) for c in components):
                raise package.Invalid('invalid archive component')
            architectures = source.get('architectures')
            if architectures is not None:
                if (not isinstance(architectures, list) or not architectures
                        or any(not isinstance(a, str) or not re.fullmatch(r'[a-z0-9-]+', a) for a in architectures)):
                    raise package.Invalid('invalid archive architectures')
                if arch not in architectures:
                    self.skipped_sources.append(index)
                    continue
            key = self.base / f'etc/key-{index}.gpg'
            key_source = Path(source['keyring'])
            self.ensure_space(key_source.stat().st_size + 16384)
            with key_source.open('rb') as src, key.open('xb') as dest:
                copy_stream(src, dest, self.ensure_space)
            opts = f'arch={arch} signed-by={key}'
            if source.get('check_valid_until', True) is False:
                opts += ' check-valid-until=no'
            if flat:
                lines.append(f'deb [{opts}] {uri}/ {suite}\n')
            else:
                lines.append(f'deb [{opts}] {uri} {suite} {" ".join(components)}\n')
        if not lines:
            raise package.Invalid(f'archive configuration has no source for {arch}')
        self.public_sources = ''.join(lines)
        (self.base / 'etc/sources.list').write_text(self.public_sources)
        # APT_CONFIG is read BEFORE apt.conf.d, unlike -c and -o. All paths,
        # including auth, trust, extended status and binary caches, are private.
        options = {
            'Dir::Etc': str(self.base / 'etc'), 'Dir::Etc::main': 'apt.conf',
            'Dir::Etc::parts': 'parts', 'Dir::Etc::sourcelist': 'sources.list',
            'Dir::Etc::sourceparts': 'sources.list.d', 'Dir::Etc::preferences': 'preferences',
            'Dir::Etc::preferencesparts': 'preferences.d', 'Dir::Etc::netrc': 'auth.conf',
            'Dir::Etc::netrcparts': 'auth.conf.d', 'Dir::Etc::trusted': 'trusted.gpg',
            'Dir::Etc::trustedparts': 'trusted.gpg.d', 'Dir::State': str(self.base / 'state'),
            'Dir::State::status': str(self.base / 'state/status'),
            'Dir::State::extended_states': str(self.base / 'state/extended_states'),
            'Dir::Cache': str(self.base / 'cache'), 'Dir::Cache::pkgcache': '',
            'Dir::Cache::srcpkgcache': '', 'Dir::Log': str(self.base / 'log'),
            'APT::Architecture': arch, 'APT::Install-Recommends': 'false',
            'APT::Install-Suggests': 'false', 'APT::Get::List-Cleanup': 'false',
            'APT::Get::AllowUnauthenticated': 'false', 'Acquire::AllowInsecureRepositories': 'false',
            'Acquire::AllowDowngradeToInsecureRepositories': 'false',
            'Acquire::Languages': 'none', 'Acquire::ForceHash': 'sha256',
            'Acquire::Retries': '0', 'Acquire::https::Timeout': '60',
            'APT::Sandbox::User': str(os.getuid()),
        }
        for value in options.values():
            if re.search(r'["\\\n]', value):
                raise package.Invalid('scratch path contains unsupported APT configuration characters')
        (self.base / 'apt.conf').write_text(''.join(f'{k} "{v}";\n' for k, v in options.items()) +
                                           f'APT::Architectures {{ "{arch}"; }};\n')
        self.ensure_space(len(lines) << 30)
        self.run(['apt-config', 'dump'], 'configuration')
        if frozen_view:
            retained = Path(frozen_view)
            old = json.loads((retained / 'metadata.json').read_text())
            if old['sources'] != self.sources:
                raise package.Invalid('retained archive configuration differs')
            for row in old['keys']:
                if digest(self.base / row['path']) != row['sha256']:
                    raise package.Invalid('retained archive signing key differs')
            for row in old['metadata']:
                relative = Path(row['path'])
                if relative.parent != Path('state/lists') or relative.name in ('lock', 'partial'):
                    raise package.Invalid('unsafe retained archive metadata path')
                source = retained / relative
                if digest(source) != row['sha256'] or source.stat().st_size != row['size']:
                    raise package.Invalid('retained archive metadata differs: ' + str(source))
                shutil.copyfile(source, self.base / relative)
        else:
            self.run(['apt-get', '-y', '-o', 'APT::Update::Error-Mode=any', '-o', 'Debug::Acquire::gpgv=true', 'update'], 'update')
        self.metadata = [{'path': str(p.relative_to(self.base)), 'size': p.stat().st_size, 'sha256': digest(p)}
                         for p in sorted((self.base / 'state/lists').iterdir()) if p.is_file() and p.name != 'lock']
        if not any(p['path'].endswith('InRelease') or p['path'].endswith('Release.gpg') for p in self.metadata):
            raise package.Invalid('archive update produced no verified signed Release metadata')
        (self.base / 'metadata.json').write_text(json.dumps({'sources': self.sources,
            'skipped_sources': self.skipped_sources, 'metadata': self.metadata,
            'keys': [{'path': str(p.relative_to(self.base)), 'sha256': digest(p)}
                     for p in sorted((self.base / 'etc').glob('key-*.gpg'))],
            'configuration_sha256': digest(self.base / 'apt.conf'),
            'trust': 'APT update succeeded with Signed-By; insecure and unauthenticated inputs disabled'}, indent=2) + '\n')
        if frozen_view:
            from .historical import authenticated_view
            _, rows = authenticated_view(self)
            verified = set()
            for row in rows:
                if row['InRelease'] in verified:
                    continue
                active = [n for n in range(len(self.sources)) if n not in self.skipped_sources]
                key = self.base / f"etc/key-{active[int(row['source'])-1]}.gpg"
                command = ['sqv', '--keyring', str(key), '--cleartext', row['InRelease'],
                           '--output', str(self.base / ('verified-release-' + row['source']))]
                run = subprocess.run(command, capture_output=True, text=True, env=self.env)
                (self.base / ('signature-' + row['source'] + '.log')).write_text(run.stdout + run.stderr)
                if run.returncode:
                    raise package.Invalid('retained InRelease signature refused: ' + row['InRelease'] + ': ' + run.stderr)
                verified.add(row['InRelease'])
            (self.base / 'retained-authentication.json').write_text(json.dumps({
                'source': str(frozen_view), 'signatures': len(verified), 'Packages': len(rows),
                'method': 'sqv with configured archive key; every Packages equals signed InRelease SHA256'}, indent=2) + '\n')


    def ensure_space(self, required=0):
        space(self.scratch, required, self.minimum, self.root_minimum)

    def run(self, args, label, nothing_found=False, policy_solve=False):
        # APT writes only private state. Monitor its growth as well as reserving
        # space before starting; terminate only this command's process group.
        # nothing_found accepts only apt-cache's own exit 100 with no output and
        # "E: No packages found": every argument absent, refused by the caller.
        self.ensure_space(256 << 20)
        proc = subprocess.Popen(args, cwd=self.base, env=self.env, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True, start_new_session=True)
        deadline = time.monotonic() + 300
        try:
            while True:
                try:
                    out, err = proc.communicate(timeout=0.05)
                    break
                except subprocess.TimeoutExpired:
                    self.ensure_space(256 << 20)
                    if time.monotonic() > deadline:
                        raise package.Invalid(f'archive {label} timed out')
        except BaseException:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            out, err = proc.communicate()
            (self.base / f'{label}.log').write_text('$ ' + ' '.join(args) + '\n' + out + err)
            raise
        (self.base / f'{label}.log').write_text('$ ' + ' '.join(args) + '\n' + out + err)
        if nothing_found and proc.returncode == 100 and not out and err == 'E: No packages found\n':
            return out
        if proc.returncode:
            error = PolicySolveFailure if policy_solve and proc.returncode == 100 else package.Invalid
            raise error(f'archive {label} failed (see {self.base / (label + ".log")}):\n' + (out + err)[-5000:])
        return out

    def input(self, path):
        """Freeze a supplied identity/hash once, without copying unselected bytes."""
        path = Path(path).resolve()
        stat = path.stat()
        stamp = (stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns)
        if path in self._inputs:
            obj = self._inputs[path]
            if obj['stamp'] != stamp:
                raise package.Invalid(f'{path}: supplied input changed after its universe was frozen')
            return obj
        return self._admit(frozen(path))

    def _admit(self, obj):
        if obj['control']['Architecture'] not in (self.arch, 'all'):
            raise package.Invalid(f'{obj["path"]}: wrong architecture {obj["control"]["Architecture"]}; context is {self.arch}')
        self._inputs[obj['path']] = obj
        return obj

    def freeze(self, paths):
        """input() for each path not frozen yet, its archive read on every processor, admitted in order (ORDER 638)."""
        for obj in parallel.ordered(frozen, [p for p in dict.fromkeys(Path(p).resolve() for p in paths)
                                             if p not in self._inputs]):
            self._admit(obj)

    def private(self):
        """This context for one worker that qualifies packages beside others (ORDER 638): the same frozen indexes,
        inputs and caches, its own APT state, locks, pins, logs and cases."""
        other = copy.copy(self)
        other.base = Path(tempfile.mkdtemp(prefix=f'link-{self.arch}-', dir=self.scratch))
        old, new = str(self.base), str(other.base)
        shutil.copytree(self.base / 'etc', other.base / 'etc', symlinks=True)
        shutil.copytree(self.base / 'state', other.base / 'state', symlinks=True,
                        ignore=shutil.ignore_patterns('lock', 'partial'), copy_function=_lists_linked)
        for name in ('state/lists/partial', 'cache/archives/partial', 'log', 'inputs'):
            (other.base / name).mkdir(parents=True, exist_ok=True)
        for name in ('apt.conf', 'etc/sources.list', 'etc/local.list'):
            if (self.base / name).is_file():
                (other.base / name).write_text((self.base / name).read_text().replace(old, new))
        shutil.copy2(self.base / 'metadata.json', other.base / 'metadata.json')
        other.public_sources = self.public_sources.replace(old, new)
        other.env = {**self.env, 'HOME': new, 'APT_CONFIG': str(other.base / 'apt.conf')}
        other._active = set()
        if getattr(self, "previous_view", None) is not None:
            other.previous_view = self.previous_view.private()
        return other

    def qualify_previous(self, deb, siblings=()):
        if getattr(self, 'previous_view', None) is not None:
            return self.previous_view.qualify(self, deb, siblings)
        return self.qualify(deb, siblings)

    def preferences(self, item):
        """{name: bytes} of the files a supplied package ships in /etc/apt/preferences.d, read once per hash.

        A name its md5sums lists but its data lacks is no file to apply, as on an installed system.
        """
        if not item['preferences']:
            return {}
        if item['sha256'] in self._preferences:
            return self._preferences[item['sha256']]
        wanted, found = set(item['preferences']), {}
        proc = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(item['path'])], stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE)
        try:
            with tarfile.open(fileobj=proc.stdout, mode='r|*') as tar:
                for member in tar:
                    path = PurePosixPath('/' + os.path.normpath(member.name).lstrip('/'))
                    if path.parent != PREFERENCES_PARTS or path.name not in wanted:
                        continue
                    if not member.isfile():
                        raise package.Invalid(f'{item["path"]}: {path} is not a regular file')
                    if member.size > PREFERENCES_MAX:
                        raise package.Invalid(f'{item["path"]}: {path} exceeds {PREFERENCES_MAX} bytes')
                    found[path.name] = tar.extractfile(member).read()
            while proc.stdout.read(1 << 20):
                pass
        except BaseException:
            proc.kill()
            raise
        finally:
            proc.stdout.close()
            err = proc.stderr.read()
            proc.stderr.close()
            proc.wait()
        if proc.returncode:
            raise package.Invalid(f'{item["path"]}: invalid Debian archive: {err.decode(errors="replace").strip()}')
        self._preferences[item['sha256']] = found
        return found

    def cached_input(self, item):
        """Copy only selected bytes, once, without hardlinking or modifying a source."""
        dest = self.cache / (item['sha256'] + '.deb')
        if dest.exists():
            if dest.stat().st_size != item['size'] or digest(dest) != item['sha256']:
                raise package.Invalid(f'{dest}: corrupt cached package; remove it and retry')
            return dest
        self.ensure_space(item['size'] + 16384)
        with tempfile.NamedTemporaryFile(dir=self.cache, prefix='.input-', delete=False) as stream:
            temporary = Path(stream.name)
            try:
                with item['path'].open('rb') as source:
                    copy_stream(source, stream, self.ensure_space)
                stream.flush()
                if digest(temporary) != item['sha256']:
                    raise package.Invalid(f'{item["path"]}: supplied bytes changed while copying')
                temporary.chmod(0o444)
                try:
                    os.link(temporary, dest)
                except FileExistsError:   # another worker linked the same verified bytes first
                    pass
            finally:
                temporary.unlink(missing_ok=True)
        return dest

    def universe(self, deb, siblings):
        candidate = self.input(deb)
        items = {}
        named = {}
        for path in [deb] + list(siblings):
            item = self.input(path)
            obj = item['control']
            if obj['Package'] == candidate['control']['Package'] and identity(obj) != identity(candidate['control']):
                continue
            key = identity(obj)
            if key in items and items[key]['sha256'] != item['sha256']:
                raise package.Invalid(f'conflicting supplied package identity: {key}')
            name = obj['Package']
            if name in named and named[name] != key:
                raise package.Invalid(f'conflicting supplied package: {name}; provide one authoritative edition snapshot')
            items.setdefault(key, item)
            named[name] = key
        inputs = sorted(items.values(), key=lambda item: identity(item['control']))
        token = hashlib.sha256(json.dumps([item['sha256'] for item in inputs]).encode()).hexdigest()
        local = self.universes / token
        records = []
        for item in inputs:
            obj, sha = item['control'], item['sha256']
            # An apt architecture variant's field (ORDER 108) stays out of this index: the gate asks about the supplied bytes in a native
            # universe, where apt ignores a variant that no Release declares and the solver would take the archive's baseline build instead
            # ("archive attempted to substitute supplied NAME").
            records.append(''.join(f'{key}: {value}\n' for key, value in obj.items() if key != 'Architecture-Variant') +
                           f'Filename: pool/{sha}.deb\nSize: {item["size"]}\nSHA256: {sha}\n')
        index = '\n'.join(records).encode()
        self.ensure_space(len(index) * 3 + (len(inputs) + 10) * 8192)
        if not local.exists():
            temporary = Path(tempfile.mkdtemp(prefix='.universe-', dir=self.universes))
            try:
                (temporary / 'pool').mkdir()
                for item in inputs:
                    # Only metadata and links are offered to APT. Selected bytes
                    # are subsequently copied and reverified in the immutable cache.
                    (temporary / 'pool' / (item['sha256'] + '.deb')).symlink_to(item['path'])
                (temporary / 'Packages').write_bytes(index)
                (temporary / 'Packages').chmod(0o444)
                manifest = [{'identity': identity(item['control']), 'sha256': item['sha256'],
                             'size': item['size'], 'source': str(item['path'])} for item in inputs]
                (temporary / 'universe.json').write_text(json.dumps(manifest, indent=2) + '\n')
                (temporary / 'universe.json').chmod(0o444)
                try:
                    temporary.rename(local)
                except OSError:           # another worker made the same index first
                    if not local.is_dir():
                        raise
            finally:
                if temporary.exists():
                    shutil.rmtree(temporary)
        if (local / 'Packages').read_bytes() != index:
            raise package.Invalid(f'{local}: corrupt immutable local index')
        local_source = f'deb [trusted=yes arch={self.arch}] {local.as_uri()} ./\n'
        (self.base / 'etc/local.list').write_text(local_source)
        (self.base / 'etc/sources.list').write_text(local_source + self.public_sources)
        if token not in self._indexes:
            self.run(['apt-get', '-y', '-o', 'Dir::Etc::sourcelist=local.list', '-o',
                      'APT::Update::Error-Mode=any', 'update'], 'local-' + token)
            self._indexes.add(token)
        self.write_exact_pins(inputs)
        if token not in self._conditional:
            self._conditional[token] = conditional_policies(inputs, self.arch)
        return candidate, inputs, local

    def write_exact_pins(self, inputs, ordered=()):
        """The gate's own pins in /etc/preferences, read before preferences.d: every supplied identity at 1001, every
        other version of a supplied name never. `ordered` holds supplied packages that a selected alternative policy
        names; they get no pin of ours, so that policy's own records order them as they do on an installed system
        (apt_preferences(5): the first specific-form record matching a version decides its priority)."""
        skip = {item['sha256'] for item in ordered}
        preferences = []
        for item in inputs:
            obj = item['control']
            if item['sha256'] not in skip:
                preferences.append(f'Package: {obj["Package"]}\nPin: version {obj["Version"]}\nPin-Priority: 1001\n\n')
        for name in sorted({item['control']['Package'] for item in inputs if item['sha256'] not in skip}):
            preferences.append(f'Package: {name}\nPin: version *\nPin-Priority: -1\n\n')
        (self.base / 'etc/preferences').write_text(''.join(preferences))

    def ordered_by_policy(self, inputs, chosen, conditional):
        """Supplied packages, other than alternative policy owners, that the chosen alternative policies name."""
        tokens = [token for item in chosen for data in self.preferences(item).values() for token in policy_selectors(data)]
        return [item for item in inputs if item['sha256'] not in conditional
                and any(selector_matches(token, item['control'], self.arch) for token in tokens)]

    def apply_policy(self, inputs):
        # Exact edition pins remain in /etc/apt/preferences and precede shipped policy.
        # APT reads these files in lexicographic order; the first specific record wins.
        policy = {}
        for item in inputs:
            for name, data in self.preferences(item).items():
                if name in policy:
                    raise package.Invalid(f'two supplied packages ship {PREFERENCES_PARTS / name}: '
                                          f'{policy[name][0][0]} and {item["control"]["Package"]}')
                policy[name] = (identity(item['control']), data)
        parts = self.base / 'etc/preferences.d'
        self.ensure_space(sum(len(data) for _, data in policy.values()) + (len(policy) + 1) * 4096)
        for old in parts.iterdir():
            old.unlink()
        for name, (owner, data) in sorted(policy.items()):
            (parts / name).write_bytes(data)
        self.policy = [{'path': str(PREFERENCES_PARTS / name), 'package': owner,
                        'sha256': hashlib.sha256(data).hexdigest()} for name, (owner, data) in sorted(policy.items())]

    def attempt(self, inputs, alternatives, common, chosen, conditional, args, label):
        """One solve with the alternative policies in `chosen` enabled and every other alternative excluded.

        The chosen policies' own records order the packages they name, as on an installed system; the gate's exact
        pins keep every other supplied identity. Returns the plan or raises PolicySolveFailure.
        """
        enabled = {item['sha256'] for item in chosen}
        self.apply_policy(common + list(chosen))
        self.write_exact_pins(inputs, self.ordered_by_policy(inputs, chosen, conditional))
        requests = []
        for item in alternatives:
            obj = item['control']
            # Enabled policies must actually be installed; disabled ones cannot enter
            # the dependency closure without their policy. APT handles all relations.
            requests.append(f'{obj["Package"]}={obj["Version"]}' if item['sha256'] in enabled
                            else obj['Package'] + '-')
        return self.run(args + requests, label, policy_solve=True)

    def solve(self, candidate, inputs, local, directory, args):
        conditional = self._conditional[local.name]
        alternatives = [item for item in inputs if item['sha256'] in conditional]
        common = [item for item in inputs if item['sha256'] not in conditional]
        attempts, last_error = [], None
        for count in range(len(alternatives) + 1):
            for chosen in itertools.combinations(alternatives, count):
                enabled = {item['sha256'] for item in chosen}
                if candidate['sha256'] in conditional and candidate['sha256'] not in enabled:
                    continue
                label = directory.name + (f'-policy-{len(attempts)}' if alternatives else '') + '-solve'
                attempt = {'solver': str(self.base / (label + '.log')), 'enabled': [identity(item['control']) for item in chosen]}
                attempts.append(attempt)
                try:
                    plan = self.attempt(inputs, alternatives, common, chosen, conditional, args, label)
                except PolicySolveFailure as error:
                    attempt['preferences'] = self.policy
                    attempt['result'] = 'unsatisfied'
                    last_error = error
                else:
                    attempt['preferences'] = self.policy
                    attempt['result'] = 'selected'
                    (directory / 'policy-attempts.json').write_text(json.dumps(attempts, indent=2) + '\n')
                    (directory / 'preferences.json').write_text(json.dumps(self.policy, indent=2) + '\n')
                    self.selected = (chosen, attempts)
                    self.ordered_names = {item['control']['Package']
                                          for item in self.ordered_by_policy(inputs, chosen, conditional)}
                    return plan, label
        (directory / 'policy-attempts.json').write_text(json.dumps(attempts, indent=2) + '\n')
        last_error.attempts = attempts
        last_error.directory = directory
        raise last_error

    def candidate_priority(self, owner, candidate):
        """The priority owner's preferences files give the candidate's own version, or None."""
        for data in self.preferences(owner).values():
            found = policy_priority(data, candidate['control'], self.arch)
            if found is not None:
                return found
        return None

    def check_policies(self, candidate, inputs, local, directory, args, installed):
        """Every coinstallable policy must also install the case, when the plan uses a name a policy pins.

        `installed` is the control of every package of the selected plan. A name is pinned when a Package token of
        an alternative policy's records names it. The case is then solved once under each alternative policy that
        can be installed with it: one that conflicts with the candidate, with a package of the plan other than a
        policy owner, or with a policy owner the plan needs in every case (a single-alternative Depends) is not
        coinstallable and is recorded as skipped. A solve that fails under a coinstallable policy is a failure of
        the case, not a different configuration. The state of the selected solve is restored afterwards.
        """
        conditional = self._conditional[local.name]
        alternatives = [item for item in inputs if item['sha256'] in conditional]
        if not alternatives:
            return
        common = [item for item in inputs if item['sha256'] not in conditional]
        chosen, attempts = self.selected
        tokens = [token for item in alternatives for data in self.preferences(item).values() for token in policy_selectors(data)]
        owners = {item['control']['Package'] for item in alternatives}
        named = sorted({obj['Package'] for obj in installed
                        if obj['Package'] not in owners and any(selector_matches(t, obj, self.arch) for t in tokens)})
        report = {'named_by_policy': named, 'checks': []}
        if named:
            fixed = [obj for obj in installed if obj['Package'] not in owners]
            needed = set()
            for obj in installed:
                needed |= hard_dependencies(obj)
            required = [item['control'] for item in alternatives if item['control']['Package'] in needed]
            for item in alternatives:
                obj = item['control']
                row = {'policy': identity(obj)}
                report['checks'].append(row)
                if item['sha256'] == candidate['sha256']:
                    row['result'] = 'the case is this policy'
                    continue
                blockers = [other['Package'] for other in fixed + [o for o in required if o is not obj]
                            if conflict_edge(obj, other, self.arch) or conflict_edge(other, obj, self.arch)]
                if blockers:
                    row['result'] = 'skipped: conflicts with ' + ', '.join(sorted(set(blockers)))
                    continue
                # A candidate that one policy locks (1000 or more) and this one pins out (under 1000, "never preferred
                # while the locked version is available") belongs to the other policy's stack: its exact relations
                # are the other stack's, and this policy's own packages are not the ones it asks for.
                mine = self.candidate_priority(item, candidate)
                owners_of = [other for other in alternatives if other is not item
                             if (self.candidate_priority(other, candidate) or 0) >= 1000]
                if mine is not None and mine < 1000 and owners_of:
                    row['result'] = ('skipped: this version is pinned at %d by %s and locked by %s' %
                                     (mine, obj['Package'], ', '.join(sorted(o['control']['Package'] for o in owners_of))))
                    continue
                if [selected['sha256'] for selected in chosen] == [item['sha256']]:
                    row['result'] = 'selected solve'
                    continue
                label = f'{directory.name}-check-{len(report["checks"])}-solve'
                row['solver'] = str(self.base / (label + '.log'))
                try:
                    self.attempt(inputs, alternatives, common, [item], conditional, args, label)
                except PolicySolveFailure as error:
                    row['result'] = 'unsatisfied'
                    row['preferences'] = self.policy
                    (directory / 'policy-checks.json').write_text(json.dumps(report, indent=2) + '\n')
                    raise package.Invalid(f'{identity(candidate["control"])} is installable without {obj["Package"]}'
                                          f' but not under it, and nothing in its plan conflicts with that policy; '
                                          f'it names {", ".join(named)}:\n{error}') from error
                row['result'] = 'selected'
                row['preferences'] = self.policy
        (directory / 'policy-checks.json').write_text(json.dumps(report, indent=2) + '\n')
        # Leave the selected solve's policy and pins in place for the rest of the case.
        self.apply_policy(common + list(chosen))
        self.write_exact_pins(inputs, self.ordered_by_policy(inputs, chosen, conditional))

    def signed(self, directory, local, downloads):
        """Check every downloaded identity against its own record in the signed index.

        apt-cache show prints the records of each argument it finds and skips an absent
        one silently: it exits 0 unless it finds nothing at all (exit 100, "No packages
        found"), and an absent name with '.' or '+' is retried as an unanchored regular
        expression that prints other packages. So a record is matched to its own Package,
        Version and Architecture, never by its position in the output. A record read once
        is reused for the same identity and SHA-256 under the same local index digest: the
        public indexes are frozen for this context, and the local index is the only other
        source APT reads.
        """
        token = digest(local / 'Packages')
        wanted = list(dict.fromkeys(identity(obj) for uri, size, sha, archive, obj in downloads
                                    if (token, identity(obj), sha) not in self._records))
        asked, found = set(wanted), {}
        for number, arguments in enumerate(show_batches(wanted), 1):
            label = f'{directory.name}-signed-index-{number}'
            out = self.run(['apt-cache', 'show'] + arguments, label, nothing_found=True)
            for text in out.split('\n\n'):
                record = fields(text)
                key = tuple(record.get(k) for k in ('Package', 'Version', 'Architecture'))
                if key in asked:
                    found.setdefault(key, (label + '.log', []))[1].append(record)
        provenance = []
        for uri, size, sha, archive, obj in downloads:
            key = (token, identity(obj), sha)
            if key not in self._records and identity(obj) in found:
                self._records[key] = found[identity(obj)]
            log, records = self._records.get(key, (None, []))
            if not records:
                raise package.Invalid(f'{uri}: downloaded identity {identity(obj)} is absent from signed index')
            if not any(record.get('SHA256') == sha and record.get('Size') == str(size)
                       and all(record.get(k, '') == obj.get(k, '') for k in RELATIONSHIPS) for record in records):
                raise package.Invalid(f'{uri}: downloaded package identity differs from signed index')
            provenance.append({'identity': identity(obj), 'sha256': sha, 'record': log})
        (directory / 'signed-index.json').write_text(json.dumps(provenance, indent=2) + '\n')
        return downloads

    def qualify(self, deb, siblings=(), recommends=()):
        """At most two live roots; successful callers must close their qualifiers. `recommends`: package names of
        the candidate's own Recommends to install with it (the link gate's narrow Recommends case, linkcheck)."""
        if len(self._active) >= 2:
            raise package.Invalid('two qualified roots are still active; close them before resolving another case')
        self.ensure_space(1 << 20)
        directory = Path(tempfile.mkdtemp(prefix='case-', dir=self.base))
        try:
            return self._qualify(deb, siblings, directory, tuple(recommends))
        except BaseException as exc:
            (directory / 'failure.txt').write_text(str(exc) + '\n')
            root = directory / 'root'
            if root.exists():
                inventory(root, directory / 'root-files.jsonl')
                shutil.rmtree(root)
            raise

    def _qualify(self, deb, siblings, directory, recommends=()):
        candidate, inputs, local = self.universe(deb, siblings)
        candidate_bytes = self.cached_input(candidate)
        args = ['apt-get', '-y', '--no-remove', '--no-install-recommends', '--download-only',
                '--print-uris', 'install', str(candidate_bytes)] + list(recommends)
        plan, label = self.solve(candidate, inputs, local, directory, args)
        root = directory / 'root'
        root.mkdir()
        for mountpoint in ('proc', 'dev', 'tmp'):
            (root / mountpoint).mkdir()
        for name in ('bin', 'sbin', 'lib', 'lib64'):
            (root / 'usr' / name).mkdir(parents=True)
            (root / name).symlink_to('usr/' + name)
        packages = []
        selected_archives = []
        selected_inputs = []
        by_hash = {item['sha256']: item for item in inputs}
        # A name the selected alternative policy orders is no longer reserved for the supplied identity: its own
        # records decide between the supplied version and the archive's, as on an installed system.
        named = {item['control']['Package'] for item in inputs} - self.ordered_names
        downloads = []
        deferred = None
        try:
            for line in plan.splitlines():
                if not line.startswith("'"):
                    continue
                direct = re.match(r"'file:([^']+)' ", line)
                if direct and Path(unquote(direct[1])) == candidate_bytes:
                    selected_inputs.append(candidate)
                    continue
                match = re.fullmatch(r"'([^']+)' (\S+) (\d+) SHA256:([0-9a-f]{64})", line)
                if not match:
                    raise package.Invalid(f'archive solver returned an unverified download: {line}')
                uri, filename, size, sha = match.groups()
                size = int(size)
                if sha in by_hash:
                    item = by_hash[sha]
                    if (urlsplit(uri).scheme != 'file' or Path(unquote(urlsplit(uri).path)) != local / 'pool' / (sha + '.deb')
                            or size != item['size']):
                        raise package.Invalid(f'archive attempted to substitute supplied {item["control"]["Package"]}')
                    selected_inputs.append(item)
                    continue
                if urlsplit(uri).scheme not in ('https', 'file'):
                    raise package.Invalid(f'unsupported archive download URL: {uri}')
                archive = self.cache / (sha + '.deb')
                if archive.exists() and (archive.stat().st_size != size or digest(archive) != sha):
                    raise package.Invalid(f'{archive}: corrupt cached package; remove it and retry')
                if not archive.exists():
                    self.ensure_space(size + 16384)
                    temporary = directory / 'download.part'
                    with urlopen(uri, timeout=60) as response, temporary.open('xb') as stream:
                        remaining = size
                        promised = response.headers.get('Content-Length') or ''
                        while remaining:
                            try:
                                block = response.read1(min(1 << 20, remaining))
                            except IncompleteRead:      # a chunked answer without its end; read1 has handed on every byte before
                                raise package.Invalid(f'{uri}: the connection was cut: received {size - remaining} of the signed {size} bytes, '
                                                      'and the end of the chunked answer never came') from None
                            if not block:
                                received = size - remaining
                                if promised.isdecimal() and received < int(promised):
                                    raise package.Invalid(f'{uri}: the connection was cut: received {received} of the signed {size} bytes; the answer promised {promised}')
                                raise package.Invalid(f'{uri}: ended early: received {received} of the signed {size} bytes')
                            self.ensure_space(len(block) + 16384)
                            stream.write(block)
                            remaining -= len(block)
                        try:
                            more = response.read(1)
                        except IncompleteRead:
                            raise package.Invalid(f'{uri}: the connection was cut: received the signed {size} bytes, '
                                                  'and the end of the chunked answer never came') from None
                        if more:
                            raise package.Invalid(f'{uri}: exceeds signed package size {size}')
                    if (received := digest(temporary)) != sha:
                        raise package.Invalid(f'{uri}: corrupt download, signed size or SHA-256 differs: received '
                                              f'{temporary.stat().st_size} bytes with SHA-256 {received}, signed {size} bytes with {sha}')
                    temporary.chmod(0o444)
                    temporary.rename(archive)
                obj = control(archive)
                if obj['Architecture'] not in (self.arch, 'all'):
                    raise package.Invalid(f'{uri}: wrong architecture {obj["Architecture"]}; context is {self.arch}')
                if obj['Package'] in named:
                    raise package.Invalid(f'archive attempted to substitute supplied {obj["Package"]}')
                downloads.append((uri, size, sha, archive, obj))
        except Exception as exc:
            # The downloads before this solver line are checked against the signed index
            # first, so the refusal is the first one in solver order, as it was one by one.
            deferred = exc
        for uri, size, sha, archive, obj in self.signed(directory, local, downloads):
            selected_archives.append((archive, obj))
            packages.append({'identity': identity(obj), 'url': uri, 'size': size, 'sha256': sha,
                             'depends': obj.get('Depends', ''), 'pre_depends': obj.get('Pre-Depends', ''),
                             'provides': obj.get('Provides', ''), 'multi_arch': obj.get('Multi-Arch', '')})
        if deferred is not None:
            raise deferred
        if not any(identity(item['control']) == identity(candidate['control']) for item in selected_inputs):
            raise package.Invalid('archive solver omitted the requested candidate')
        selected_archives += [(self.cached_input(item), item['control']) for item in selected_inputs]
        self.check_policies(candidate, inputs, local, directory, args, [obj for _, obj in selected_archives])
        unmodeled = []
        diversions = diversion_map(selected_archives, root, unmodeled)
        (directory / 'diversions.json').write_text(json.dumps(
            {'applied': list(diversions.values()), 'unmodeled_scripts': unmodeled}, indent=2) + '\n')
        for path, obj in selected_archives:
            unpack(path, root, self.ensure_space, diversions, obj['Package'])
        selected = {item['sha256'] for item in selected_inputs}
        evidence = {'architecture': self.arch, 'candidate': identity(candidate['control']), 'recommends': list(recommends),
                    'metadata': str(self.base / 'metadata.json'), 'solver': str(self.base / (label + '.log')), 'status': 'empty',
                    'universe': str(local / 'universe.json'), 'local_index_sha256': digest(local / 'Packages'),
                    'space_floors': {'scratch': self.minimum, 'root': self.root_minimum},
                    'preferences': self.policy,
                    'diversions': list(diversions.values()),
                    'unmodeled_diversion_scripts': unmodeled,
                    'inputs': [{'identity': identity(item['control']), 'sha256': item['sha256'], 'size': item['size'],
                                'source': str(item['path']), 'selected': item['sha256'] in selected,
                                'depends': item['control'].get('Depends', ''), 'pre_depends': item['control'].get('Pre-Depends', '')}
                               for item in inputs], 'packages': packages}
        (directory / 'resolution.json').write_text(json.dumps(evidence, indent=2) + '\n')
        if (self.base / 'state/status').stat().st_size:
            raise package.Invalid('isolated solver status unexpectedly changed')
        q = Qualified(root, candidate['control'], directory, self.arch)
        q.owner = self
        self._active.add(directory)
        return q


class Qualified:
    def __init__(self, root, candidate, directory, arch):
        self.root, self.candidate, self.directory, self.arch = root, candidate, directory, arch

    def close(self):
        if self.root.exists():
            inventory(self.root, self.directory / 'root-files.jsonl')
            shutil.rmtree(self.root)
        if hasattr(self, 'owner'):
            self.owner._active.discard(self.directory)

    def run(self, command, env=None, timeout=20):
        native = subprocess.run(['dpkg', '--print-architecture'], capture_output=True, text=True, check=True).stdout.strip()
        if native != self.arch:
            raise ExecutionUnavailable(f'unsupported execution gate: {self.arch} context on {native}; native runner required')
        if not shutil.which('bwrap'):
            raise ExecutionUnavailable('archive execution requires bubblewrap and unprivileged user namespaces')
        args = ['bwrap', '--unshare-all', '--die-with-parent', '--new-session', '--cap-drop', 'ALL',
                '--ro-bind', str(self.root), '/', '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
                '--clearenv', '--setenv', 'PATH', '/usr/bin:/bin', '--setenv', 'LC_ALL', 'C',
                '--setenv', 'HOME', '/tmp', '--chdir', '/']
        for key, value in (env or {}).items():
            args += ['--setenv', key, value]
        args += ['--'] + list(command)
        run = subprocess.run(args, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        with (self.directory / 'execution.jsonl').open('a') as stream:
            stream.write(json.dumps({'argv': args, 'returncode': run.returncode,
                                     'stdout': run.stdout, 'stderr': run.stderr}) + '\n')
        if 'bwrap:' in run.stderr:
            raise ExecutionUnavailable(f'isolated execution unavailable: {run.stderr.strip()}')
        return run
