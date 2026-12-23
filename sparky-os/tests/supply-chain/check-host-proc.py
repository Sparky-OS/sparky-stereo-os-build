#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""Row 1358: no container gives root a writable view of the build host's kernel settings. Nothing is started.

Docker keeps /proc/sys, /proc/sysrq-trigger and others read-only or masked in a container. The Lean Code gate's bubblewrap
needs them open, and with them open root in the container writes the host's settings (on 2026-12-23 a dependency's trigger
changed the build host's kernel.core_pattern). So the open form is written once, in repo/build-provenance.sh
(SPARKY_OPEN_ARGS), and every other file is refused:
  open-paths  systempaths, MaskedPaths, ReadonlyPaths, --privileged or privileged: true, whatever the quoting, also in a page
  unknown     a --security-opt whose value cannot be read here, or is not one of those known not to open the paths
  root        SPARKY_OPEN_ARGS in a launch that does not name an ordinary user, or outside any launch this check can read
  capability  SYS_ADMIN or ALL added to a container of root, who can then unmount Docker's read-only paths
  host-mount  the host's own /proc or /sys mounted into a container
A comment line is not read. EXCEPTIONS names, with its reason, each file left; an exception that finds nothing is a fault too.
What it does not see: options that come from the caller's environment, and a container started by hand.
Usage: check-host-proc.py [BUILD_ROOT]      exit 0 when nothing is found
"""
import argparse
from pathlib import Path
import re
import subprocess

HOME = 'sparky-os/repo/build-provenance.sh'
OWN = {f'sparky-os/tests/supply-chain/{name}' for name in ('check-host-proc.py', 'test-host-proc.py', 'check-container-core.py')}
OWN.add('sparky-os/lean/tests/test_provenance_init.py')     # it names the words the build user's container must get
EXCEPTIONS = {
    ('sparky-os/iso-build/build-beta.sh', 'open-paths'): 'makes the ISO: root mounts proc, sys and an overlay in a chroot and packs it; no gate runs in it',
    ('sparky-os/iso-build/boot-matrix/disk-tool.sh', 'open-paths'): 'reads an installed test disk: root sets up a loop device and mounts its partitions; it installs nothing',
    ('tools/rust-lean-experiment/runner.py', 'capability'): 'the measuring kit of the reserved A10 bench: its install step is root with SYS_ADMIN, on no network',
    ('sparky-os/packages/coolercontrol/tests/systemd-proof.sh', 'capability'): 'a proof under systemd in a container started by hand: root mounts a made-up fan folder over /sys/class/hwmon; it says so when it cannot',
}
# any quoting: the words are looked for after quotes and backslashes inside a word are taken away
# (ReadOnlyPaths, with a capital O, is systemd's unit setting and another matter)
OPEN = re.compile(r'(?!ReadOnlyPaths)(?:(?i:systempaths|maskedpaths|readonlypaths|--privileged\b(?!=false)|\bprivileged["\']?\s*[:=]\s*true))')
SECURITY = re.compile(r'--security-opt(?:[=\s]+|["\']\s*,\s*)(\S+)')
KNOWN = re.compile(r'(?:no-new-privileges(?:[:=]true)?|seccomp[:=][\w./-]+|apparmor[:=][\w./-]+|label[:=][\w:.-]+|writable-cgroups=(?:true|false))$')
CAPABILITY = re.compile(r'(?:--cap-add(?:[=\s]+|["\']\s*,\s*)|\bcap_add["\']?\s*[:=]\s*\[?\s*)["\']?(?:CAP_)?(SYS_ADMIN|ALL)\b', re.I)
HOST = re.compile(r'(?:(?:-v|--volume)[=\s"\']+|(?:src|source)=["\']?)/(?:proc|sys)(?=[/:,"\'\s])')
LAUNCH = re.compile(r'\b(?:docker|podman|nerdctl)(?:\s+container)?\s+(?:run|create)\b')
ARRAY = re.compile(r'^\s*(?:local\s+)?(\w+)\+?=\((.*?)\)\s*$', re.M | re.S)
REF = re.compile(r'"?\$\{(\w+)\[[@*]\]\}"?')
USER = re.compile(r'(?:--user|(?<!\S)-u)[=\s]+("[^"]*"|\'[^\']*\'|\S+)')
ORDINARY = re.compile(r'\$\(id -u\)(?::\$\(id -g\))?$|[1-9]\d*(?::\d+)?$')
ANSWERER = '$2:$3'      # build-provenance.sh, sparky_build_user_run: two numbers that sparky_build_serve has read as not 0


def logical_lines(text):
    first, parts = 1, []
    for number, line in enumerate(text.split('\n'), 1):
        if not parts:
            first = number
            if re.match(r'\s*#', line):
                continue
        going = line.endswith('\\')
        parts.append(line[:-1] if going else line)
        if not going:
            yield first, ' '.join(parts)
            parts = []
    if parts:
        yield first, ' '.join(parts)


def ordinary(options, rel):
    users = [u.strip('"\'') for u in USER.findall(options)]
    return bool(users) and (bool(ORDINARY.match(users[-1])) or (rel == HOME and users[-1] == ANSWERER))


def findings(rel, text):
    out = []
    page = rel.endswith(('.md', '.txt', '.rst'))
    code = list(enumerate(text.split('\n'), 1)) if page else list(logical_lines(text))
    arrays = {}
    for name, body in ARRAY.findall(re.sub(r'(?m)^\s*#.*$', '', text).replace('\\\n', ' ')):
        arrays[name] = arrays.get(name, '') + ' ' + body

    def expand(line, seen=()):
        return REF.sub(lambda m: m[0] if m[1] == 'SPARKY_OPEN_ARGS' or m[1] not in arrays or m[1] in seen
                       else expand(arrays[m[1]], (*seen, m[1])), line)
    inside = False      # the one definition, in its home
    for number, line in code:
        if rel == HOME and line.startswith('SPARKY_OPEN_ARGS=('):
            inside = True
        if inside:
            inside = not line.rstrip().endswith(')')
            continue
        plain = re.sub(r'(?<=\w)["\'\\]+(?=\w)', '', line)
        if OPEN.search(plain):
            out.append((number, 'open-paths', OPEN.search(plain)[0]))
        for value in SECURITY.findall(line):
            value = value.strip('"\'),;]')
            if not KNOWN.match(value) and 'systempaths' not in value and not (page and '`' in value):
                out.append((number, 'unknown', '--security-opt ' + value))
        if page:
            continue
        if HOST.search(line):
            out.append((number, 'host-mount', HOST.search(line)[0]))
        if re.search(r'\bSPARKY_OPEN_ARGS\+?=', line):
            out.append((number, 'root', 'SPARKY_OPEN_ARGS is written only in ' + HOME))
        starts = list(LAUNCH.finditer(line))
        for i, start in enumerate(starts):
            whole = expand(line[start.end():starts[i + 1].start() if i + 1 < len(starts) else len(line)])
            options = re.split(r'\s(?:ba|da)?sh\s', whole)[0]
            for name, what in (('root', 'SPARKY_OPEN_ARGS'), ('capability', None)):
                hit = re.search(r'\$\{?SPARKY_OPEN_ARGS', options) if what else CAPABILITY.search(options)
                if hit and not ordinary(options, rel):
                    out.append((number, name, (what or hit[0]) + ' and no ordinary --user'))
        if not starts and CAPABILITY.search(line):
            held = [n for n, b in arrays.items() if CAPABILITY.search(b)]
            uses = [expand(l) for _, l in code if LAUNCH.search(l) and any('{' + n + '[' in l for n in held)]
            if not uses or not all(ordinary(u, rel) for u in uses):
                out.append((number, 'capability', CAPABILITY.search(line)[0] + ' in a form this check cannot tie to an ordinary user'))
        if not starts and re.search(r'\$\{?SPARKY_OPEN_ARGS', line):
            held = [n for n, b in arrays.items() if 'SPARKY_OPEN_ARGS' in b]
            uses = [expand(l) for _, l in code if LAUNCH.search(l) and any('{' + n + '[' in l for n in held)]
            if not uses or not all(ordinary(u, rel) for u in uses):
                out.append((number, 'root', 'SPARKY_OPEN_ARGS in a form this check cannot tie to an ordinary user'))
    return out


def check(root):
    paths = subprocess.check_output(['git', '-C', str(root), 'ls-files', '--cached', '--others', '--exclude-standard'])
    problems, read, used = [], 0, set()
    for rel in paths.decode().splitlines():
        path = root / rel
        if rel in OWN or path.is_symlink() or not path.is_file():
            continue
        raw = path.read_bytes()
        if b'\0' in raw[:8192] or rel.endswith(('.patch', '.po', '.svg', '.json')) and b'docker' not in raw and b'Paths' not in raw:
            continue
        text = raw.decode(errors='replace')
        read += 1
        for number, kind, what in findings(rel, text):
            if (rel, kind) in EXCEPTIONS:
                used.add((rel, kind))
            else:
                problems.append(f'{rel}:{number}: {kind}: {what}')
    for rel, kind in EXCEPTIONS.keys() - used:
        problems.append(f'{rel}: exception "{kind}" finds nothing any more: take it out of EXCEPTIONS')
    return problems, read


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('root', nargs='?', type=Path, default=Path(__file__).resolve().parents[3])
    args = parser.parse_args()
    problems, read = check(args.root)
    if problems:
        print('\n'.join(problems))
    print(f'host /proc check: {read} files read, {len(problems)} findings, {len(EXCEPTIONS)} named exceptions')
    return int(bool(problems))


if __name__ == '__main__':
    raise SystemExit(main())
