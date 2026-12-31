# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
# SPDX-License-Identifier: MIT
"""Link and start gate for lc1 packages: a rebuild must still link and load like the build it replaces.

Why this exists (found 2026-10-22): torcs 1.3.7+dfsg-5+stereo3d1+lc1 was published
and installed although torcs-bin could not start ("undefined symbol XRRConfigCurrentConfiguration
in libtgfclient.so"). The lc1 link dropped libXrandr from NEEDED and libxrandr2 from Depends
because nothing checked that the rebuilt ELF files still resolve every symbol. The payload
hashes of `check-debs` prove the archive bytes, not that the programs run.

Four checks, none installs anything and none needs a display:

  stereo   a symbol with "stereo" in its name that an ELF file imported in the previous build
           and no longer imports: the stereo feature was compiled out (blocks).
  needed   NEEDED libraries and shlib Depends lost against the previous build of the same
           package. Reported; blocks only together with an unresolved symbol (a library
           that is no longer needed because nothing uses it is a legitimate --as-needed result).
  resolve  archive-loader tracing equivalent to `ldd -r` on every ELF the host loads, with
           private library directories inside the qualified root. Every "not found" and every
           "undefined symbol" must already exist in the previous build's result; a package
           without a previous build must have no missing library and no undefined symbol in
           an executable (a library alone reports what its program supplies). A plugin outside the
           system library directories whose previous build already left symbols to its program may
           leave it new ones when every executable of this build that supplies the old ones (with the
           build's shared objects in the plugin's directory) supplies the new ones too (a note; QEMU's ui-gtk.so with
           qemu-system-x86_64 and ui-opengl.so). An ELF file of another machine is guest data only where Debian keeps
           it (GUEST_DATA); it is noted.
  smoke    start the programs named in a smoke table with LD_BIND_NOW=1 (every symbol is bound
           at load, which is exactly what failed for torcs) and no display; a dynamic-loader
           error in the output blocks.

The stereo and needed checks read each host ELF file's inventory with readelf -d and nm -D. An inventory that
cannot be read (the tool fails, times out or is missing) blocks, naming the tool's own error: it never stands for
a file that imports nothing. A static file has a readable, empty inventory (readelf: "There is
no dynamic section", nm: "no symbols", both exit 0).

Recommends, narrowly (fltk1.4's flpuzzle): Depends-only resolution is the rule. Where an ELF's
missing library is shipped by a package that the supplied package's own Recommends names, that ELF is resolved again
with those Recommends installed, and the result is a note naming them; the predecessor is treated the same way. Debian
Policy 7.2: Recommends "declares a strong, but not absolute, dependency" and "should list packages that would be found
together with this one in all but unusual installations"; dpkg-shlibdeps(1) -ddependency-field puts a program's library
dependencies in that field ("The default dependency-field is Depends"), and Debian's fltk1.4 sends flpuzzle's there
(-dRecommends). The edition installs Recommends by default, so its systems have them. A library that no Depends and no
such Recommends provides still fails.

Runtime dependencies come from explicit signed archives through lean.archive.
The loader and smoke programs run in a bubblewrap root containing only qualified
inputs, without workstation library paths, cache, configuration or environment.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile
import types

from . import archive, package, parallel

LOADER_ERRORS = re.compile(
    r'symbol lookup error|undefined symbol|cannot open shared object file|'
    r'error while loading shared libraries|version `[^\']+\' not found')


def _is_elf(path):
    try:
        with open(path, 'rb') as handle:
            return handle.read(4) == b'\x7fELF'
    except OSError:
        return False


def elf_files(root):
    """Regular ELF files of an extracted tree, never following symlinks, debug-symbol files excluded."""
    root = Path(root)
    found = []
    for base, dirs, names in os.walk(root):
        if '/usr/lib/debug' in base[len(str(root)):] + '/':
            dirs[:] = []
            continue
        for name in names:
            path = Path(base) / name
            if not path.is_symlink() and path.is_file() and _is_elf(path):
                found.append(path)
    return sorted(found)


class InventoryError(package.Invalid):
    """An ELF inventory (NEEDED, stereo imports) that could not be read: never an empty inventory (U58)."""


def probe(args, what, path, timeout):
    """The output of an inventory tool, read in the C locale; its failure is an InventoryError naming the tool's own
    error, so a failed probe never passes for a file with nothing to report."""
    env = {'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'}
    try:
        try:
            run = subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=env)
        except subprocess.TimeoutExpired:
            # one longer try on a busy machine, as for the loader trace
            run = subprocess.run(args, capture_output=True, text=True, timeout=timeout * 6, env=env)
    except subprocess.TimeoutExpired:
        raise InventoryError(f'cannot verify the {what} of {path}: {args[0]} timed out after {timeout * 6} s')
    except OSError as exc:
        raise InventoryError(f'cannot verify the {what} of {path}: {args[0]}: {exc}')
    if run.returncode:
        error = ' '.join(run.stderr.strip().splitlines()[-2:]) or 'no message'
        raise InventoryError(f'cannot verify the {what} of {path}: {" ".join(args[:-1])} exited {run.returncode}: '
                             f'{error}')
    return run.stdout


def needed(path):
    out = probe(['readelf', '-d', '-W', str(path)], 'NEEDED libraries', path, 30)
    return sorted(line.split('[', 1)[1].rstrip(']') for line in out.splitlines() if '(NEEDED)' in line)


MULTIARCH = {'amd64': 'x86_64-linux-gnu', 'i386': 'i386-linux-gnu', 'arm64': 'aarch64-linux-gnu'}

STEREO = re.compile(r'stereo', re.I)


def stereo_import_tokens(path):
    """{symbol: token} of the dynamic symbols a file imports whose token, as `nm -D` prints it, mentions stereo: the
    symbol's own name (stereo_declare_*) or the version it is bound to (a library named stereo, such as
    libstereo-layer, or Mesa's libgallium, which Debian names after the package version:
    dri_create_image@libgallium-26.2.8-2+stereo3d1+lc1.so). The token is kept so that a recorded retirement can name
    the import exactly as nm prints it (lean/archive.md). A file without dynamic symbols (a static program) has none:
    nm says "no symbols" and exits 0."""
    out = probe(['nm', '-D', '--undefined-only', str(path)], 'stereo imports', path, 60)
    found = {}
    for line in out.splitlines():
        part = line.split()
        if len(part) >= 2 and part[0] == 'U' and STEREO.search(part[-1]):
            found[part[-1].split('@')[0]] = part[-1]
    return found


def stereo_imports(path):
    """The names of the stereo imports of stereo_import_tokens(), without their versions."""
    return set(stereo_import_tokens(path))


RETIRED_FILE = 'debian/sparky-lean-retired-stereo-imports'


def declared_retirements(root):
    """What a source declares in RETIRED_FILE: the stereo imports it stopped calling on purpose, {symbol: reason}, or
    {} when it has no such file. One line a symbol: the name exactly as `nm -D` prints it, white space, the reason.
    lean.debhelper reads it once and writes it into every archive's lc1 manifest (package.RETIRED); the link gate
    never reads this file, only the archive. A line without a reason, or a name that is no stereo symbol, stops the
    build: a declaration is never guessed."""
    path = Path(root) / RETIRED_FILE
    if not path.is_file():
        return {}
    retired = {}
    for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        parts = line.split(None, 1)
        if len(parts) != 2 or parts[0] in retired:
            raise package.Invalid(f'{path}:{number}: a retired stereo import is its symbol, white space and the reason, once')
        retired[parts[0]] = parts[1].strip()
    if not retired:
        raise package.Invalid(f'{path}: declares nothing; remove the file')
    try:
        return package.retired_imports(retired)
    except package.Invalid as error:
        raise package.Invalid(f'{path}: {error}') from error


def retired_stereo_imports(deb):
    """The stereo imports the archive itself records as retired on purpose (its lc1 manifest, bound by the control
    marker): {symbol: reason}. An archive without the lc1 mark records none. The build's gate and the publisher's
    both ask the archive, so neither can let through what the other refuses."""
    fields = subprocess.run(['dpkg-deb', '-f', str(deb), package.FIELD], capture_output=True, text=True, check=True).stdout
    if not fields.strip():
        return {}
    return package.deb_manifest(deb)[3].get(package.RETIRED, {})


def extract(deb, dest, check_space=None):
    archive.unpack(deb, Path(dest), check_space)


def control_field(deb, field):
    return subprocess.run(['dpkg-deb', '-f', str(deb), field], capture_output=True, text=True, check=True).stdout.strip()


def system_library_dir(rel_dir):
    """A directory the dynamic loader searches by itself (/lib, /usr/lib and the multiarch ones): an object there is a
    library any program may link, never a plugin of one program. Only the multiarch directory itself
    (/usr/lib/x86_64-linux-gnu), never a program's private directory deeper down whose name ends the same way: Octave
    keeps its functions in /usr/lib/x86_64-linux-gnu/octave/11.3.0/oct/x86_64-pc-linux-gnu."""
    return rel_dir in ('/usr/lib', '/lib', '/usr/lib64', '/lib64') or bool(re.fullmatch(r'/(usr/)?lib/[^/]+-linux-gnu', rel_dir))


def shared_object(path):
    """Whether an ELF file is a library or a plugin, never a program: named as a library (`*.so`, `*.so.N`), or, under
    any other name, of ELF type DYN with no program interpreter and no DF_1_PIE flag. Octave's functions are such files
    (`*.oct` in Octave's own directory, built without its libraries in NEEDED, as Debian builds them): Octave loads them
    with dlopen() and they take its symbols from it (dpkg-shlibdeps(1): "The binary is most likely a plugin and the
    symbol is probably provided by the program that loads this plugin"; Debian Policy 10.2: "Shared object files (often
    .so files)"). A static-pie program is DYN with DF_1_PIE and stays a program, as loader_command() reads it."""
    if re.search(r'\.so(\.|$)', Path(path).name):
        return True
    out = probe(['readelf', '-h', '-l', '-d', '-W', str(path)], 'ELF type', path, 30)
    return bool(re.search(r'^\s*Type:\s+DYN\b', out, re.M)) and 'Requesting program interpreter' not in out \
        and not re.search(r'\(FLAGS_1\)\s+Flags:.*\bPIE\b', out)


def named_library_symbols(path, root, arch, cache):
    """The defined dynamic symbols of the libraries the program at `path` names (NEEDED), read from the qualified
    root. The loader puts them in the global scope with the program's own, so a module the program opens finds them
    although it names no library itself: QEMU's hw-usb-host.so takes g_free from the GLib that qemu-system-x86_64
    names. A library the root does not hold supplies nothing here, so what only it could supply stays a finding."""
    symbols = set()
    for name in needed(path):
        if name not in cache:
            found = [archive.rooted(root, f'{where}/{MULTIARCH[arch]}/{name}') for where in ('/usr/lib', '/lib')
                     ] if arch in MULTIARCH else []
            library = next((item for item in found if item.is_file()), None)
            out = probe(['nm', '-D', '--defined-only', str(library)], 'exported symbols', library, 60) if library else ''
            # a versioned name is printed as NAME@@VERSION
            cache[name] = {line.split()[-1].split('@')[0] for line in out.splitlines() if len(line.split()) >= 3}
        symbols |= cache[name]
    return symbols


def program_exports(debs, directory, check_space=None, root=None, arch=None):
    """({(package file, program path): its defined dynamic symbols, with those of the libraries it names when `root`
    holds them (named_library_symbols)}, {private directory: the defined dynamic symbols of the shared objects
    there}) for the packages. A plugin in a private directory takes the symbols it leaves undefined from the program
    that loads it, from the libraries that program names and from the plugins loaded before it: QEMU's ui-gtk.so from
    qemu-system-x86_64 (linked with --export-dynamic) and from ui-opengl.so of the same directory, which QEMU's
    module loader opens first; the loader trace of the plugin alone cannot see any of them."""
    programs, plugins, libraries = {}, {}, {}
    for deb in debs:
        with tempfile.TemporaryDirectory(prefix='programs-', dir=directory) as tree:
            extract(deb, tree, check_space)
            for path in elf_files(tree):
                rel = '/' + str(path.relative_to(tree))
                library = shared_object(path)
                if library and system_library_dir(str(Path(rel).parent)):
                    continue
                out = probe(['nm', '-D', '--defined-only', str(path)], 'exported symbols', path, 60)
                symbols = {line.split()[-1] for line in out.splitlines() if len(line.split()) >= 3}
                if not symbols:
                    continue
                if library:
                    plugins.setdefault(str(Path(rel).parent), set()).update(symbols)
                else:
                    programs[(Path(deb).name, rel)] = symbols | (
                        named_library_symbols(path, root, arch, libraries) if root else set())
    return programs, plugins


def supplied_by_programs(name, items, before, programs, plugins):
    """The programs of this build that supply the plugin `name` its new undefined `items`, or [].
    Only a shared object outside the system library directories, whose previous build already left symbols to its
    program, counts as a plugin. What a program supplies it is its own exports, those of the libraries it names and
    those of this build's shared objects in the plugin's directory; its programs are the executables that, so
    counted, supply every symbol the previous build left undefined, and each of them must supply every new one too.
    Anything else stays a finding.
    A file whose previous build left symbols undefined is a shared object (compare() asks only for those),
    whatever its name: an Octave function (`*.oct`) counts as a plugin as a `*.so` module does."""
    if system_library_dir(str(Path(name).parent)):
        return []
    earlier = {item for (rel, kind, item) in before if rel == name and kind == 'undefined'}
    if not earlier:
        return []
    neighbours = plugins.get(str(Path(name).parent), set())
    hosts = sorted(key for key, symbols in programs.items() if earlier <= symbols | neighbours)
    if hosts and all(set(items) <= programs[key] | neighbours for key in hosts):
        return hosts
    return []


def private_dirs(root):
    """Directories of the tree holding shared objects outside the system multiarch directories."""
    root = Path(root)
    dirs = set()
    for path in elf_files(root):
        if '.so' in path.name:
            rel = '/' + str(path.parent.relative_to(root))
            if rel not in ('/usr/lib', '/lib') and not rel.endswith('-linux-gnu'):
                dirs.add(str(path.parent))
    return sorted(dirs)



LOADERS = {'amd64': '/lib64/ld-linux-x86-64.so.2', 'i386': '/lib/ld-linux.so.2',
           'arm64': '/lib/ld-linux-aarch64.so.1'}
MACHINES = {'amd64': 'Advanced Micro Devices X86-64', 'i386': 'Intel 80386', 'arm64': 'AArch64'}


# An ELF file of another machine that no host loader loads: QEMU's guest firmware, which
# qemu-system-data ships in /usr/share/qemu and its machine models read with load_elf(). Debian's rule:
# Lintian's binary-from-other-architecture compares each ELF with its package's architecture and has none
# to compare in an Architecture: all package (lib/Lintian/Check/Binaries/Architecture/Other.pm); such a
# package's "binary blobs for other purposes independent of the host architecture (such as BIOS updates or
# firmware)" take an override (arch-independent-package-contains-binary-or-object), and /usr/share is
# reserved for architecture-independent files (arch-dependent-file-in-usr-share; FHS 3.0, 4.11), which is
# where Debian's qemu-system-data overrides both. Neither the dynamic loader nor dpkg-shlibdeps looks for
# libraries there (Dpkg::Shlibs: /lib, /usr/lib, ld.so.conf, the multilib directories), while /usr/lib may
# hold both kinds (Debian Policy 9.1.1) and its plugins are loaded by path. An ELF file of the host's
# machine is traced wherever it is, and a foreign one anywhere else still fails the machine check.
GUEST_DATA = {'architecture': 'all', 'under': ('/usr/share/',)}


def guest_data(path, rel, qualified):
    """The machine of an ELF file another consumer loads, or None when it is the host's to load."""
    if (qualified.candidate.get('Architecture') != GUEST_DATA['architecture']
            or not rel.startswith(GUEST_DATA['under'])):
        return None
    run = subprocess.run(['readelf', '-h', '-W', str(path)], capture_output=True, text=True, timeout=30,
                         env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
    machine = re.search(r'Machine:\s*(.+)', run.stdout)
    if run.returncode or not machine or machine[1].strip() == MACHINES.get(qualified.arch):
        return None
    return machine[1].strip()


def loader_command(path, root, qualified):
    """Use the matching archive loader and libc inside the qualified filesystem."""
    run = subprocess.run(['readelf', '-h', '-l', '-d', '-W', str(path)], capture_output=True,
                         text=True, timeout=30, env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
    if run.returncode:
        raise package.Invalid(f'unusable ELF: {run.stderr.strip()}')
    machine = re.search(r'Machine:\s*(.+)', run.stdout)
    if not machine or machine[1].strip() != MACHINES.get(qualified.arch):
        raise package.Invalid(f'ELF machine does not match {qualified.arch}')
    rel = '/' + str(path.relative_to(root))
    interp = re.search(r'Requesting program interpreter: ([^]]+)', run.stdout)
    # A static-pie executable (no interpreter, no NEEDED, DF_1_PIE) starts with no loader at all, as file(1)
    # ("static-pie linked"), glibc's ldd ("statically linked") and Lintian's statically-linked-binary
    # (#1068304) see it: Debian builds qemu-user's programs so. A library without NEEDED is still traced.
    pie = re.search(r'\(FLAGS_1\)\s+Flags:.*\bPIE\b', run.stdout)
    if not interp and '(NEEDED)' not in run.stdout and ('There is no dynamic section' in run.stdout or pie):
        return [rel], True
    loader = interp[1] if interp else LOADERS.get(qualified.arch)
    if not loader or not archive.rooted(qualified.root, loader).is_file():
        raise package.Invalid(f'qualified interpreter missing: {loader}; declare the matching libc dependency')
    directories = [str(Path(d).relative_to(root)) for d in private_dirs(root)]
    directories += [str(Path(d).relative_to(qualified.root)) for d in private_dirs(qualified.root)]
    directories += [f'usr/lib/{MULTIARCH[qualified.arch]}', f'lib/{MULTIARCH[qualified.arch]}', 'usr/lib', 'lib']
    search = ':'.join(dict.fromkeys('/' + d for d in directories))
    return [loader, '--inhibit-cache', '--library-path', search, rel], False


def resolve(root, timeout=20, extra_dirs=(), qualified=None, notes=None):
    """{(relative file, kind, item): True}, confined to the qualified archive root; guest data goes to notes."""
    if extra_dirs:
        raise package.Invalid('unqualified library directories are forbidden; supply sibling .debs')
    if qualified is None:
        raise package.Invalid('archive-qualified execution context required; use lean.release check-link')
    root = Path(root)
    # Loader diagnostics are parsed in the C locale even when the invoking desktop
    # uses another language; static ELF detection does not depend on translated ldd output.
    result = {}
    for path in elf_files(root):
        rel = '/' + str(path.relative_to(root))
        machine = guest_data(path, rel, qualified)
        if machine:
            if notes is not None:
                notes.append(f'{rel}: {machine} ELF in an Architecture: all package under /usr/share, '
                             'data for another consumer, never loaded by the host')
            continue
        try:
            command, static = loader_command(path, root, qualified)
            if static:
                continue
            trace = {'LD_TRACE_LOADED_OBJECTS': '1', 'LD_WARN': 'yes', 'LD_BIND_NOW': 'yes'}
            try:
                run = qualified.run(command, trace, timeout)
            except subprocess.TimeoutExpired:
                # a loader trace takes milliseconds; on a machine busy with packages checked side by side the limit can
                # pass before the trace starts, so one longer try decides: a file that really hangs still ends as a timeout
                run = qualified.run(command, trace, timeout * 6)
        except subprocess.TimeoutExpired:
            result[(rel, 'timeout', '')] = True
            continue
        except archive.ExecutionUnavailable:
            raise
        except package.Invalid as exc:
            result[(rel, 'loader error', str(exc))] = True
            continue
        text = run.stdout + run.stderr
        parsed = False
        for line in text.splitlines():
            line = line.strip()
            if 'not found' in line:
                result[(rel, 'not found', line.split('=>')[0].strip())] = True
                parsed = True
            elif 'undefined symbol' in line:
                symbol = line.split('undefined symbol:', 1)[1].split(',')[0].split('\t')[0].strip()
                result[(rel, 'undefined', symbol)] = True
                parsed = True
            elif LOADER_ERRORS.search(line):
                result[(rel, 'loader error', line.split('error while loading shared libraries:', 1)[-1].strip())] = True
                parsed = True
        if run.returncode != 0 and not parsed:
            last = text.strip().splitlines()[-1] if text.strip() else f'loader exited {run.returncode}'
            result[(rel, 'loader error', last.strip())] = True
    return result


def inventories(root, qualified, findings, whose):
    """({file: NEEDED}, {file: stereo imports}) of the ELF files the host loads; guest data is resolve()'s note, never
    loaded by the host. A file whose inventory cannot be read is a finding (U58: a failed readelf or nm gave an empty
    inventory, the same as a file that imports nothing, and could hide a lost stereo import)."""
    needed_of, stereo_of = {}, {}
    paths = [path for path in elf_files(root) if not guest_data(path, '/' + str(path.relative_to(root)), qualified)]
    for path, (libraries, imports, error) in zip(paths, parallel.ordered(_inventory, paths)):
        rel = str(path.relative_to(root))
        if error:
            findings.append(f'/{rel} ({whose}): {error.replace(str(path), "/" + rel)}')
        else:
            needed_of[rel] = libraries
            stereo_of[rel] = imports
    return needed_of, stereo_of


def _inventory(path):
    try:
        return needed(path), stereo_import_tokens(path), None
    except InventoryError as exc:
        return None, None, str(exc)


def recommends_of(deb):
    """The package's Recommends: one list of alternative package names per relation."""
    fields = control_field(deb, 'Recommends')
    return [[re.split(r'[ (:]', alt.strip())[0] for alt in part.split('|') if alt.strip()]
            for part in fields.split(',') if part.strip()]


def deb_basenames(deb):
    """The names (last path component) of the files a package ships."""
    listing = subprocess.run(['dpkg-deb', '--fsys-tarfile', str(deb)], capture_output=True, check=True).stdout
    import io
    import tarfile
    with tarfile.open(fileobj=io.BytesIO(listing)) as tar:
        return {Path(m.name).name for m in tar.getmembers() if not m.isdir()}


def selected_debs(qualified):
    """{package name: .deb} of what a qualified case installed: the archives it downloaded and the inputs it selected."""
    import json
    evidence = json.loads((qualified.directory / 'resolution.json').read_text())
    out = {}
    for item in evidence['packages']:
        out[item['identity'][0]] = qualified.owner.cache / (item['sha256'] + '.deb')
    for item in evidence['inputs']:
        if item['selected']:
            out[item['identity'][0]] = Path(item['source'])
    return out


def with_recommends(deb, siblings, root, result, archive_context, notes, whose):
    """The narrow Recommends case (module docstring): `result` with each ELF whose every missing library a package
    named in the supplied package's own Recommends ships resolved again with those Recommends installed."""
    missing = {}
    for name, kind, item in result:
        if kind == 'not found':
            missing.setdefault(name, set()).add(item)
    groups = recommends_of(deb)
    if not missing or not groups:
        return result
    names = [alts[0] for alts in groups]
    try:
        rq = archive_context.qualify(deb, siblings, recommends=names)
    except (OSError, package.Invalid) as exc:
        notes.append(f'{whose}: its Recommends ({", ".join(names)}) could not be installed with it, so the missing '
                     f'libraries stay missing: {str(exc).splitlines()[0][:200]}')
        return result
    try:
        again = resolve(root, qualified=rq)
        debs = selected_debs(rq)
        shipped = {alt: deb_basenames(debs[alt]) for alts in groups for alt in alts if alt in debs}
    finally:
        rq.close()
    out = dict(result)
    for rel, libs in sorted(missing.items()):
        providers = {lib: sorted(alt for alt, files in shipped.items() if lib in files) for lib in libs}
        if not all(providers.values()):
            continue
        for key in [k for k in out if k[0] == rel]:
            del out[key]
        out.update({k: v for k, v in again.items() if k[0] == rel})
        named = ', '.join(f'{lib} from {" | ".join(p)}' for lib, p in sorted(providers.items()))
        notes.append(f'{rel} ({whose}): resolved with its Recommends installed, which ship its libraries ({named}); '
                     f'Depends alone leave them out (Debian Policy 7.2: "all but unusual installations")')
    return out


def compare(new_deb, previous_deb=None, extra_dirs=(), qualified=None, previous_qualified=None,
            archive_context=None, siblings=(), previous_siblings=None, previous_smoke=None):
    """Return (findings, notes). A finding blocks the release, a note is informational.
    With `archive_context`, the predecessor is qualified here (after this build's narrow Recommends case, so that
    at most two roots are live), and both builds get the narrow Recommends case."""
    findings, notes = [], []
    with tempfile.TemporaryDirectory(prefix='inspect-new-', dir=qualified.directory) as new_root:
        extract(new_deb, new_root, qualified.owner.ensure_space)
        now = resolve(new_root, extra_dirs=extra_dirs, qualified=qualified, notes=notes)
        if archive_context is not None:
            now = with_recommends(new_deb, siblings, new_root, now, archive_context, notes, 'this build')
        if previous_deb:
            # the inventories are compared with the previous build's, so they are read only when there is one
            new_needed, new_stereo = inventories(new_root, qualified, findings, 'this build')
            own_previous = previous_qualified is None
            old_inputs = siblings if previous_siblings is None else previous_siblings
            if own_previous:
                try:
                    previous_qualified = archive_context.qualify_previous(previous_deb, old_inputs)
                except package.NoSpace:
                    # no room is the machine's state, not the previous edition's: the gate's one-at-a-time recheck takes it
                    raise
                except (OSError, package.Invalid) as exc:
                    from .historical import EligibilityStop
                    error = EligibilityStop if isinstance(exc, EligibilityStop) else package.Invalid
                    raise error(f'{Path(previous_deb).name}: previous edition dependency qualification '
                                          f'failed; provide the matching previous sibling snapshot:\n{exc}') from exc
            if previous_qualified is None:
                # The checked historical rule established no usable baseline.
                # Run the existing baseline-free checks in full, without old failures
                # excusing any candidate result. The caller still runs candidate smoke.
                # What the previous build's own files call and need is read without its dependencies, so a stereo
                # call this build lost is still found.
                bare_findings, bare_notes = compare(new_deb, qualified=qualified, archive_context=archive_context,
                                                    siblings=siblings)
                with tempfile.TemporaryDirectory(prefix='inspect-old-', dir=qualified.directory) as old_root:
                    extract(previous_deb, old_root, qualified.owner.ensure_space)
                    alone = types.SimpleNamespace(candidate={'Architecture': control_field(previous_deb, 'Architecture')},
                                                  arch=qualified.arch)
                    old_needed, old_stereo = inventories(old_root, alone, findings, 'the previous build')
                kept = []
                carried(new_deb, previous_deb, old_needed, old_stereo, new_needed, new_stereo, findings, kept)
                return findings + bare_findings, kept + bare_notes
            try:
                with tempfile.TemporaryDirectory(prefix='inspect-old-', dir=previous_qualified.directory) as old_root:
                    extract(previous_deb, old_root, previous_qualified.owner.ensure_space)
                    before = resolve(old_root, qualified=previous_qualified)
                    if (previous_smoke and getattr(archive_context, 'predecessor_result', {}).get('view') in ('dated', 'mixed')):
                        failed = smoke(previous_deb, previous_smoke, qualified=previous_qualified, notes=notes)
                        if failed:
                            raise package.Invalid('dated predecessor failed start qualification: ' + '; '.join(failed))
                    if own_previous:
                        previous_qualified.close()
                    if archive_context is not None:
                        before = with_recommends(previous_deb, old_inputs, old_root, before, previous_qualified.owner, notes,
                                                 'the previous build')
                    old_needed, old_stereo = inventories(old_root, previous_qualified, findings, 'the previous build')
                    # read while the previous build's files are still on disk
                    old_shared = {rel for (rel, kind, _) in before
                                  if kind == 'undefined' and shared_object(Path(old_root) / rel.lstrip('/'))}
                    old_files = {'/' + str(path.relative_to(old_root)) for path in elf_files(old_root)}
            finally:
                if own_previous:
                    previous_qualified.close()
            # An unusable predecessor cannot establish a successful regression
            # baseline. Library-only imports supplied by a program remain valid (a library or plugin under any name,
            # shared_object()).
            broken_before = [key for key in before if key[1] != 'undefined' or key[0] not in old_shared]
            # A library the previous build could not find and this build finds is an improvement, not a regression
            # (qt6-declarative-examples: Qt's attachedstyleproperties plugin had a run path one directory short of its
            # libMyStyle.so, fixed in +stereo3d2). The gate says so and goes on. A library missing in both builds
            # stays a block: a carried defect is fixed, not noted; any other unusable predecessor stops the build.
            # The key is also absent when this build no longer ships the ELF file at all: then nothing finds the
            # library, and the note says that instead.
            # The same holds for a symbol a program of the previous build left undefined and this build resolves
            # (pipewire-tests: the installed JACK examples loaded jackd2's libjack, which lacks PipeWire's
            # jack_get_video_image_size, fixed in +stereo3d1): a note, and the comparison goes on; a symbol undefined
            # in both builds stays a block, and a new undefined symbol is a finding below.
            shipped = {'/' + str(path.relative_to(new_root)) for path in elf_files(new_root)}
            for name, kind, item in [k for k in broken_before if k[1] in ('not found', 'undefined') and k not in now]:
                if kind == 'not found':
                    notes.append(f'{name}: the previous build could not find {item}; this build finds it' if name in shipped
                                 else f'{name}: the previous build could not find {item}; this build no longer ships the file')
                else:
                    notes.append(f'{name}: the previous build left {item} undefined; this build resolves it' if name in shipped
                                 else f'{name}: the previous build left {item} undefined; this build no longer ships the file')
            broken_before = [k for k in broken_before if k[1] not in ('not found', 'undefined') or k in now]
            if broken_before:
                raise package.Invalid('predecessor failed archive-qualified resolution: ' +
                                      '; '.join(f'{name}: {kind} {item}' for name, kind, item in broken_before[:5]))
            grouped = {}
            for key in sorted(now):
                if key not in before:
                    grouped.setdefault((key[0], key[1]), []).append(key[2])
            programs = plugins = None
            left_open = {item for (rel, kind, item) in before if kind == 'undefined' and rel in old_shared}
            for (name, kind), items in sorted(grouped.items()):
                shown = ', '.join(items[:3]) + (f' and {len(items) - 3} more' if len(items) > 3 else '')
                hosts = []
                # Only a shared object of the previous build can be a plugin; a program whose old symbol this build
                # resolves (noted above) never is, whatever another program of the package exports.
                if kind == 'undefined' and name in old_shared:
                    if programs is None and any(k == 'undefined' and rel == name for (rel, k, _) in before):
                        programs, plugins = program_exports(dict.fromkeys([Path(new_deb)] + [Path(d) for d in siblings]),
                                                            qualified.directory, qualified.owner.ensure_space,
                                                            qualified.root, qualified.arch)
                    hosts = supplied_by_programs(name, items, before, programs or {}, plugins or {})
                # A shared object the previous build did not ship has no baseline of its own. It is judged by the
                # package's: every symbol it leaves open is one that a shared object of the previous build already left
                # to the program loading it (python3-vtk9: a second Python version's modules and their libraries leave
                # the same C API to the interpreter). One other open symbol stays a finding.
                if kind == 'undefined' and name not in old_files and set(items) <= left_open \
                        and shared_object(Path(new_root) / name.lstrip('/')):
                    notes.append(f'{name}: new in this build; {len(items)} symbols left to the program that loads it, as '
                                 f"the previous build's shared objects leave them: {shown}")
                elif hosts:
                    named = ', '.join(f'{program} ({deb})' for deb, program in hosts[:2]) + \
                        (f' and {len(hosts) - 2} more' if len(hosts) > 2 else '')
                    notes.append(f'{name}: {len(items)} new symbols left to the programs that load it, each of which '
                                 f'supplies them, with the shared objects of its directory, as it supplies every symbol '
                                 f'the previous build left to them: {shown}; {named}')
                else:
                    findings.append(f'{name}: {len(items)} new {kind}: {shown} '
                                    + ('(the previous build resolved them)' if name in old_files else
                                       '(the previous build did not ship this file)'))
            carried(new_deb, previous_deb, old_needed, old_stereo, new_needed, new_stereo, findings, notes)
        else:
            library_only = {}
            for key in sorted(now):
                is_exec = key[1] != 'undefined' or not shared_object(Path(new_root) / key[0].lstrip('/'))
                # A library alone reports symbols that its program supplies; only a program
                # or a missing library is a certain failure without a baseline.
                if key[1] != 'undefined' or is_exec:
                    findings.append(f'{key[0]}: {key[1]} {key[2]} (no previous build to compare)')
                else:
                    library_only[key[0]] = library_only.get(key[0], 0) + 1
            for name, count in sorted(library_only.items()):
                notes.append(f'{name}: {count} symbols left to its program (no previous build to compare)')
    return findings, notes


def carried(new_deb, previous_deb, old_needed, old_stereo, new_needed, new_stereo, findings, notes):
    """What this build no longer calls, needs or depends on, read from the two builds' own files alone."""
    # A stereo feature that an optional build dependency switched off compiles and links
    # cleanly (analitza 4:26.04.0-1+stereo3d2+lc1 lost stereo_declare_wayland this way).
    # A record names the import by its symbol, or by its token as the previous build's nm printed it (the
    # symbol bound to the library version it was called from: an import counted as stereo for that version).
    retired = retired_stereo_imports(new_deb)
    for rel in sorted(set(old_stereo) & set(new_stereo)):
        gone = sorted(set(old_stereo[rel]) - set(new_stereo[rel]))
        recorded = {symbol: name for symbol in gone
                    for name in (symbol, old_stereo[rel][symbol]) if name in retired}
        for symbol, name in recorded.items():
            notes.append(f"/{rel}: stereo import {name} is no longer called, as the package's lc1 record declares: {retired[name]}")
        gone = [symbol for symbol in gone if symbol not in recorded]
        if gone:
            findings.append(f'/{rel}: stereo imports lost: {", ".join(gone[:4])}'
                            f'{" and more" if len(gone) > 4 else ""} (the previous build called them)')
    for rel in sorted(set(old_needed) & set(new_needed)):
        lost = sorted(set(old_needed[rel]) - set(new_needed[rel]))
        if lost:
            notes.append(f'{rel}: NEEDED no longer lists {", ".join(lost)}')
    old_dep = _depends(previous_deb)
    new_dep = _depends(new_deb)
    for name in sorted(old_dep - new_dep):
        notes.append(f'Depends no longer names {name}')


def _depends(deb):
    fields = control_field(deb, 'Depends')
    return {re.split(r'[ (:]', alt.strip())[0] for part in fields.split(',') for alt in part.split('|') if alt.strip()}


def smoke(deb, table, timeout=10, extra_dirs=(), qualified=None, notes=None):
    """Start smoke programs with immediate binding in the qualified, headless root."""
    if extra_dirs or qualified is None:
        raise package.Invalid('smoke requires archive-qualified inputs; supply sibling .debs')
    name, arch = control_field(deb, 'Package'), qualified.arch
    findings = []
    own_notes = notes is None
    notes = notes if notes is not None else []
    rows = [line.split('\t') for line in Path(table).read_text().splitlines()
            if line.strip() and not line.startswith('#')]
    with tempfile.TemporaryDirectory(prefix='inspect-smoke-', dir=qualified.directory) as root:
        extract(deb, root, qualified.owner.ensure_space)
        for row in rows:
            if row[0] != name:
                continue
            program = row[1].replace('{multiarch}', MULTIARCH.get(arch, arch))
            exe = Path(root) / program.lstrip('/')
            if not exe.is_file():
                findings.append(f'{program}: listed in the smoke table, missing from the package')
                continue
            args = row[2].split() if len(row) > 2 else ['--version']
            run = None
            try:
                command, _ = loader_command(exe, Path(root), qualified) if _is_elf(exe) else ([program], False)
                run = qualified.run(command + args, {'LD_BIND_NOW': '1'}, timeout)
                text = run.stdout + run.stderr
                if 'bwrap:' in text:
                    findings.append(f'{program}: isolated smoke runner failed: {text.strip()[:300]}')
            except subprocess.TimeoutExpired as exc:
                text = (exc.stdout or b'').decode(errors='replace') + (exc.stderr or b'').decode(errors='replace')
            except (OSError, package.Invalid) as exc:
                findings.append(f'{program}: loader error at start: {exc}')
                continue
            if LOADER_ERRORS.search(text):
                findings.append(f'{program}: loader error at start: {text.strip()[:300]}')
            elif run is not None and run.returncode and 'bwrap:' not in text:
                status = str(run.returncode)
                number = -run.returncode if run.returncode < 0 else run.returncode - 128
                try:
                    status += f' ({signal.Signals(number).name})'
                except ValueError:
                    pass
                stderr = run.stderr.strip().splitlines()
                detail = stderr[0] if stderr else 'no stderr'
                # Keep the first line and Qt's fatal diagnosis when setup warnings precede it.
                platform = next((line for line in stderr[1:] if 'platform plugin' in line), None)
                if platform:
                    detail += '; ' + platform
                notes.append(f'{program}: smoke status {status}: {detail}')
    if own_notes:
        (qualified.directory / 'smoke.json').write_text(json.dumps({
            'package': str(deb), 'findings': findings, 'notes': notes,
        }, indent=2) + '\n')
        for note in notes:
            print(f'lc1 link note: {Path(deb).name}: {note}')
    return findings


def check(new_deb, previous_deb=None, smoke_table=None, extra_dirs=(), archive_context=None, siblings=(),
          previous_siblings=None):
    """Compare correct old/new edition universes against one frozen public archive."""
    if extra_dirs or archive_context is None:
        raise package.Invalid('archive context required; configure --archive-config and --scratch, and supply sibling .debs')
    qualified = previous_qualified = None
    try:
        qualified = archive_context.qualify(new_deb, siblings)
        # the predecessor is qualified inside compare, after this build's narrow Recommends case (two live roots)
        findings, notes = compare(new_deb, previous_deb, qualified=qualified, archive_context=archive_context,
                                  siblings=siblings, previous_siblings=previous_siblings, previous_smoke=smoke_table)
        if smoke_table:
            findings += smoke(new_deb, smoke_table, qualified=qualified, notes=notes)
        record = {
            'package': str(new_deb), 'findings': findings, 'notes': notes,
            **({'predecessor': archive_context.predecessor_result}
               if getattr(archive_context, 'previous_view', None) is not None else {}),
        }
        archive_context.link_result = record
        (qualified.directory / 'link-check.json').write_text(json.dumps(record, indent=2) + '\n')
        for note in notes:
            print(f'lc1 link note: {Path(new_deb).name}: {note}')
        if findings:
            raise package.Invalid(f'{Path(new_deb).name}: link check failed:\n  ' + '\n  '.join(findings))
        return notes
    finally:
        for context in (previous_qualified, qualified):
            if context is not None:
                context.close()
