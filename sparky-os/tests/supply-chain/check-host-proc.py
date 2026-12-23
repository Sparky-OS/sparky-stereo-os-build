#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""Row 1358: no container gives root a writable view of the build host's kernel settings. Nothing is started.

Docker keeps /proc/sys, /proc/sysrq-trigger and others read-only or masked in a container. The Lean Code gate's bubblewrap
needs them open, and with them open root in the container writes the host's settings (on 2026-12-23 a dependency's trigger
changed the build host's kernel.core_pattern). So the open form is written once, in repo/build-provenance.sh
(SPARKY_OPEN_ARGS), and every other file is refused:
  open-paths      systempaths, MaskedPaths, ReadonlyPaths, --privileged or privileged: true, whatever the quoting, also in a page
  unknown         a --security-opt whose value is not one of those known not to open the paths
  root            SPARKY_OPEN_ARGS in a launch that does not name an ordinary user before the image, or outside any launch read here
  capability      SYS_ADMIN, SYS_MODULE, SYS_RAWIO, SYS_PTRACE or ALL added to a container of root
  host-mount      the host's own /, /proc or /sys, or Docker's socket, mounted into a container
  host-namespace  --pid, --ipc, --uts, --userns or --cgroupns=host
  host-device     a block device of the host
  root-exec       docker exec as root into a container that runs
  cannot-judge    an option, or the value of one of the options above, that comes from a variable this file does not set
Options are read as Docker reads them, up to the image's name, with the variables and arrays the same file sets.
A comment line is not read. EXCEPTIONS names, with its reason, each file left; an exception that finds nothing is a fault too.
What it does not see: a container started by hand, or with options a person puts in the environment (${NET:---network none} is
read as its default); the folder behind a -v or --mount whose path is a variable not set in the file (the recipes' own form:
-v "$OUT":/out); /dev as a mount; --network=host; capabilities not named above; what a launcher reads from another file
(--env-file, a compose file named in a variable) or hands to an API; a word built by a command substitution inside a value.
Usage: check-host-proc.py [BUILD_ROOT]      exit 0 when nothing is found
"""
import argparse
import ast
from pathlib import Path
import re
import subprocess

HOME = 'sparky-os/repo/build-provenance.sh'
OWN = {f'sparky-os/tests/supply-chain/{name}' for name in ('check-host-proc.py', 'test-host-proc.py', 'check-container-core.py', 'test-container-core.py')}
OWN.add('sparky-os/lean/tests/test_provenance_init.py')     # it names the words the build user's container must get
CALLERS = 'hands on the words of its callers, whose options are read where they are written'
# (file, kind, what was found): the reason it stays
EXCEPTIONS = {
    ('sparky-os/iso-build/build-beta.sh', 'open-paths', '--privileged'):
        'makes the ISO: root mounts proc, sys and an overlay in a chroot and packs it; rootfs.sh and pack.sh make the /proc/sys of the chroot read-only; no gate runs in it',
    ('sparky-os/iso-build/boot-matrix/disk-tool.sh', 'open-paths', '--privileged'):
        'reads an installed test disk: root sets up a loop device and mounts its partitions; it installs nothing',
    ('tools/rust-lean-experiment/runner.py', 'capability', "--cap-add','SYS_ADMIN"):
        'the measuring kit of the reserved A10 bench: its install step is root with SYS_ADMIN, on no network',
    ('sparky-os/packages/coolercontrol/tests/systemd-proof.sh', 'capability', '--cap-add SYS_ADMIN'):
        'a proof under systemd in a container started by hand: root mounts a made-up fan folder over /sys/class/hwmon; it says so when it cannot',
    ('sparky-os/packages/sparky-pjeoffice/tests/rig/host/run-plasma.sh', 'capability', '--cap-add SYS_PTRACE'):
        'a login proof on no network: SYS_PTRACE reaches the processes of its own container only, under Docker\'s default paths',
    ('sparky-os/repo/run-build-container.sh', 'cannot-judge', '"$@"'): CALLERS,
    ('sparky-os/packages/sparky-stereo-look/build.sh', 'cannot-judge', '"$@"'): CALLERS,
    ('sparky-os/packages/spirula-studio/build-container.sh', 'cannot-judge', '"$@"'): CALLERS + '; never root (--user)',
    ('sparky-os/packages/sparky-stereo-hardware/tests/variant-check.sh', 'cannot-judge', '"$@"'): CALLERS + '; docker exec into its own proof container',
    ('sparky-os/packages/headset-stream-1034/panel-rig/guest/runtime.sh', 'cannot-judge', '"$@"'): CALLERS + ' (start.sh, pc-run.sh)',
    ('sparky-os/packages/kubabbar-glass/rig/m9/rerun.sh', 'cannot-judge', '"$@"'): CALLERS + ', in the same file; never root (--user)',
    **{(f'sparky-os/upstream/krita/{part}/proof/kdrun.sh', 'cannot-judge', '"$@"'): 'a proof run by hand: -e VAR=value words of the person; never root (-u)'
       for part in ('part3', 'part3b', 'part3c', 'part3d')},
    ('sparky-os/upstream/fraqtive/proof/check.sh', 'cannot-judge', '${RENDER_ARGS:?}'): 'the render node the person names, as its header says; never root (--user)',
    ('sparky-os/upstream/marble/proof/rig.sh', 'cannot-judge', '$MOUNTS'): 'folders the person names, as its header says; never root (--user)',
    **{('sparky-os/packages/waterfox-yt3d/build-browser.sh', 'cannot-judge', f'"$(in_memory {folder})"'): 'in_memory, in the same file, prints one --mount of an in-memory volume'
       for folder in ('"$rust_target" "$BROWSER_RUST_TMPFS_BYTES"', '/work/build "$BROWSER_TREE_TMPFS_BYTES"',
                      '/work/build/source/obj-x86_64-pc-linux-gnu "$BROWSER_OBJ_TMPFS_BYTES"', '/work/plain "$BROWSER_SOURCE_TMPFS_BYTES"')},
    ('sparky-os/release/qualify-browser-package.py', 'cannot-judge', "'--device',"): 'render, a constant of the file: /dev/dri/renderD128; never root (--user)',
    ('sparky-os/tests/live-captions/rig/rerun.py', 'cannot-judge', "'--device',"): 'device, set in the file: the render node or the NVIDIA card',
    ('sparky-os/tests/lab/lab.py', 'cannot-judge', '"--device",'): 'the devices of the row in matrix.json: render nodes and /dev/kvm',
    ('tools/kde-ci-local/kde-ci-local', 'cannot-judge', '"--device",'): 'the vkms card the program finds itself',
}
# any quoting: the words are looked for after quotes and backslashes inside a word are taken away
# (ReadOnlyPaths, with a capital O, is systemd's unit setting and another matter)
OPEN = re.compile(r'(?!ReadOnlyPaths)(?:(?i:systempaths|maskedpaths|readonlypaths|--privileged\b(?!=false)|\bprivileged["\']?\s*[:=]\s*true))')
SECURITY = re.compile(r'--security-opt(?:[=\s]+|["\']\s*,\s*)(\S+)')
KNOWN = re.compile(r'(?:no-new-privileges(?:[:=]true)?|seccomp[:=][\w./-]+|apparmor[:=][\w./-]+|label[:=][\w:.-]+|writable-cgroups=(?:true|false))$')
# between an option and its value: a space, a line's end, =, or the comma of a list of quoted words
SEP = r'(?:(?:[=\s]|["\']\s*,)\s*)["\']?'
CAPABILITY = re.compile(r'(?:--cap-add' + SEP + r'|\bcap_add["\']?\s*[:=]\s*\[?\s*(?:["\']?\w+["\']?\s*,\s*)*["\']?|\bcap_add:\s*\n(?:\s*-\s*\S+\s*\n)*?\s*-\s*["\']?)'
                        r'(?:CAP_)?(SYS_(?:ADMIN|MODULE|RAWIO|PTRACE)|ALL)\b', re.I)
SOURCE = r'(?:/(?:proc|sys)(?:/[^:,"\'\s]*)?|/|[^\s:,"\']*docker\.sock)'
HOST = re.compile(r'(?:(?:(?<!\S)-v\s*|--volume' + SEP + r'|["\']-v["\']\s*,\s*)["\']?|^\s*-\s*["\']?(?=\S+:/))' + SOURCE + r'["\']?:'
                  r'|\b(?:src|source)=["\']?' + SOURCE + r'(?=[,"\'\s]|$)|--use-api-socket', re.M)
NAMESPACE = re.compile(r'--(?:pid|ipc|uts|userns|cgroupns)' + SEP + r'host\b|\b(?:pid|ipc|uts|userns|cgroupns)_mode["\']?\s*[:=]\s*["\']?host\b'
                       r'|"(?:Pid|Ipc|UTS|Userns|Cgroupns)Mode"\s*:\s*"host"|^\s+(?:pid|ipc|uts|cgroup):\s*["\']?host\b', re.M)
DEVICE = re.compile(r'--device' + SEP + r'/dev/(?:[shv]d[a-z]|xvd|nvme|loop|mapper/|disk/|dm-|mmcblk|md\d|sr\d|zd\d|block/)')
EXEC = re.compile(r'["\']exec["\'][^\]]*?["\'](?:-u|--user)["\']\s*,\s*["\'](?:0|root)\b')
# a list of words (Python) that ends after the option, or gives it a name instead of a word
UNREAD = re.compile(r'["\']--(cap-add|security-opt|device|pid|ipc|uts|userns|cgroupns)(?:=?["\']\s*(?:,\s*(?=[^\s"\'])|\+)|=\{)')
# a file without one of these words starts no container and holds no option of one
CONCERNED = re.compile(r'(?i)docker|podman|nerdctl|HostConfig|containers|services:|SPARKY_OPEN_ARGS|cap_add|--cap-add|--security-opt|--device|--userns|--cgroupns|--pid')
LAUNCH = re.compile(r'(?<![\w-])(?:docker|podman|nerdctl)(?:\s+container)?\s+(run|create|exec)(?=\s)')
ORDINARY = re.compile(r'\$\(id -u\)(?::\$\(id -g\))?$|[1-9]\d*(?::\d+)?$')
ANSWERER = '$2:$3'      # build-provenance.sh, sparky_build_step: two numbers that sparky_build_serve has read as not 0
# docker run's options without a value; every other one takes one
ALONE = set('detach interactive tty rm init privileged read-only publish-all no-healthcheck oom-kill-disable sig-proxy '
            'disable-content-trust quiet help use-api-socket replace no-hosts tls-verify'.split())
JUDGED = ('cap-add', 'security-opt', 'device', 'pid', 'ipc', 'uts', 'userns', 'cgroupns')
# a quoted variable is the image when its name says so, or when a command follows it
IMAGE = re.compile(r'(?i)ima?ge?|base')
COMMAND = re.compile(r'(?:(?:ba|da)?sh|python3|env|timeout|sleep|true|/\S+)$')
UNKNOWN = '\0'          # stands for the part of a word that this file does not set


def enclosed(text, i, first, last):     # the index after the bracket that closes the one at i
    depth = 0
    while i < len(text):
        if text[i] == '\\':
            i += 1
        elif text[i] == "'" and first == '(':
            i = max(text.find("'", i + 1), i)
        elif text[i] == first:
            depth += 1
        elif text[i] == last:
            depth -= 1
            if not depth:
                return i + 1
        i += 1
    return len(text)


def words(text, i=0, ends='\n;|&)<>'):
    """The words of the shell command that starts at i, as they are written, up to its end; and where it ends."""
    out, word, started = [], '', False
    while i < len(text):
        c, start = text[i], i
        if text.startswith('\\\n', i):
            i += 2
            continue
        if c == '\\':
            i += 2
        elif c == "'":
            i = max(text.find("'", i + 1), i) + 1
        elif c == '"':
            i += 1
            while i < len(text) and text[i] != '"':
                i = enclosed(text, i + 1, '(', ')') if text.startswith('$(', i) else i + (2 if text[i] == '\\' else 1)
            i += 1
        elif text.startswith('$(', i):
            i = enclosed(text, i + 1, '(', ')')
        elif text.startswith('${', i):
            i = enclosed(text, i + 1, '{', '}')
        elif c in ' \t' or c in ends or (c == '#' and not started):
            if started:
                out.append(word)
                word, started = '', False
            if c not in ' \t':
                break
            i += 1
            continue
        else:
            i += 1
        word, started = word + text[start:i], True
    if started:
        out.append(word)
    return out, i


class Shell:
    """What one file sets: every value a variable is given in it, and the words of every array."""
    def __init__(self, text):
        self.values, self.arrays = {}, {}
        for m in re.finditer(r'(?:^|[\s;(&|])(\w+)(\+?)=(\(?)', text):
            name, more = m[1], m[2]
            if m[3]:
                self.arrays.setdefault(name, []).extend(words(text, m.end(), ')')[0] if '\n' not in text[m.end():m.end() + 1] else
                                                        words(text[m.end():].replace('\n', ' '), 0, ')')[0])
                continue
            value = (words(text, m.end())[0] or [''])[0] if text[m.end():m.end() + 1] not in ('', ' ', '\n', ';') else ''
            held = self.values.setdefault(name, [])
            held.extend([old + value for old in held] if more and held else [value])

    def read(self, word, seen=()):
        """Every text the word can be, without its quotes; UNKNOWN for what the file does not say."""
        out, i = [''], 0
        while i < len(word):
            c = word[i]
            if c == '\\':
                piece, i = [word[i + 1:i + 2]], i + 2
            elif c in '"\'':
                if c == "'" and (end := word.find("'", i + 1)) > 0:
                    piece, i = [word[i + 1:end]], end + 1
                else:
                    piece, i = [''], i + 1
            elif word.startswith('$(id -', i):
                end = enclosed(word, i + 1, '(', ')')
                piece, i = [word[i:end]], end
            elif word.startswith('$(', i) or c == '`':
                piece, i = [UNKNOWN], enclosed(word, i + 1, '(', ')') if c == '$' else max(word.find('`', i + 1), i) + 1
            elif c == '$' and (m := re.compile(r'\$(?:(\w+|[@*#?!-])|\{)').match(word, i)):
                end = m.end() if m[1] else enclosed(word, i + 1, '{', '}')
                name, rest = (m[1], '') if m[1] else (re.match(r'[#!]?(\w*|[@*])', word[i + 2:end - 1])[0], '')
                rest = '' if m[1] else word[i + 2 + len(name):end - 1]
                held = self.values.get(name, [])
                if name in seen:        # x="$x more": what x held before is one of its other values
                    held = [] if re.match(':?[-=]', rest) else ['']
                piece = [v for value in held[:8] for v in self.read(value, (*seen, name))]
                if d := re.match(r':?[-=]', rest):
                    piece += self.read(rest[d.end():], (*seen, name))
                elif rest or (len(piece) == 0):
                    piece = [UNKNOWN]
                i = end
            else:
                piece, i = [c], i + 1
            out = [a + b for a in out for b in dict.fromkeys(piece)][:32]
        return out

    def options(self, raw, seen=()):
        """The words of a launch with arrays, unquoted variables and ${x:+words} put in their place: (word, its texts)."""
        out = []
        for word in raw:
            whole = re.fullmatch(r'"?\$\{(\w+)\[[@*]\](?::?\+.*)?\}"?', word, re.S)
            given = re.fullmatch(r'\$\{\w+(?:\[[@*]\])?:?\+(.*)\}', word, re.S)
            alone = re.fullmatch(r'\$\{?(\w+)(?::?[-=](.*))?\}?', word, re.S)
            if whole and whole[1] in ('SPARKY_OPEN_ARGS', 'SPARKY_PROV_ARGS'):
                out.append((whole[1], [whole[1]]))
            elif whole and whole[1] in self.arrays and whole[1] not in seen:
                out += self.options(self.arrays[whole[1]], (*seen, whole[1]))
            elif given:
                out += self.options(words(given[1])[0], seen)
            elif alone and alone[1] not in seen and (alone[1] in self.values or alone[2]):
                for value in [*self.values.get(alone[1], []), alone[2] or '']:
                    for text in self.read(value, (alone[1],)):
                        out += [(word if w.startswith(UNKNOWN) else w, [w]) for w in words(text)[0]]
            else:
                out.append((word, self.read(word)))
        return out


def launch(shell, raw, act='run'):
    """The options before the image: (option without its dashes, its possible values); the option None is a word nobody can read."""
    out, line, i = [], shell.options(raw), 0
    while i < len(line):
        word, texts = line[i]
        i += 1
        if word in ('SPARKY_OPEN_ARGS', 'SPARKY_PROV_ARGS'):
            out.append((word, ['']))
            continue
        dashed = [t for t in texts if t.startswith('-')]
        if not dashed:
            unread = any(t.startswith(UNKNOWN) for t in texts)
            named = act == 'exec' or IMAGE.search(word) or word[:1] == '"' and i < len(line) and COMMAND.match(line[i][0])
            if unread and (re.search(r'\$\{?@|\[[@*]\]', word) or not named):
                out.append((None, [word]))
                continue
            break
        text = dashed[0]
        if text.startswith('--'):
            name, joined, value = text[2:].partition('=')
            values = [t.partition('=')[2] for t in dashed]
        else:
            letters = re.match(r'-([dPitq]*)(.?)(.*)', text, re.S)
            name, value, joined = letters[2] or 'interactive', letters[3], letters[3]
            values = [value.removeprefix('=')]
            name = {'u': 'user', 'v': 'volume'}.get(name, name)
        if UNKNOWN in name:
            out.append((None, [word]))
            continue
        if not joined and name not in ALONE and i < len(line):
            values = line[i][1]
            if name == 'user' and UNKNOWN in values[-1]:
                values = [line[i][0].strip('"')]
            i += 1
        out.append((name, values))
    return out


def ordinary(options, rel):
    users = [v for name, values in options if name == 'user' for v in values[-1:]]
    return bool(users) and (bool(ORDINARY.match(users[-1])) or rel == HOME and users[-1] == ANSWERER)


def judge(name, value):
    """The kind of finding an option with this value is, or None."""
    if name in JUDGED and UNKNOWN in value:
        return None if name == 'pid' and value.startswith('container:') or name == 'security-opt' and value.startswith('seccomp=') else 'cannot-judge'
    text = f'--{name}={value}'
    if name == 'security-opt' and not KNOWN.match(value) and not OPEN.search(value):
        return 'unknown'
    for kind, form in (('open-paths', OPEN), ('host-namespace', NAMESPACE), ('host-device', DEVICE), ('host-mount', HOST), ('capability', CAPABILITY)):
        if form.search(text):
            return kind


def another_programs(text, position):
    """The list of words around this option starts with a program that is not docker."""
    first = re.match(r'\s*["\']([^"\']*)', text[text.rfind('[', 0, position) + 1:])
    return bool(first) and first[1][:1] != '-' and first[1] not in ('docker', 'podman', 'nerdctl')


def python_lists(text):
    """Lines of the lists of words given to docker whose part comes from a name this file gives no list."""
    try:
        tree = ast.parse(text)
    except (SyntaxError, ValueError):
        return
    named = {t.id for n in ast.walk(tree) if isinstance(n, (ast.Assign, ast.AugAssign, ast.AnnAssign)) for t in getattr(n, 'targets', [getattr(n, 'target', None)])
             if isinstance(t, ast.Name)}
    known = {n for n in named}
    for node in ast.walk(tree):
        if not isinstance(node, ast.List):
            continue
        held = [e.value for e in node.elts if isinstance(e, ast.Constant) and isinstance(e.value, str)]
        if 'docker' in held[:1] and {'run', 'create'} & set(held[1:3]):
            for e in node.elts:
                if isinstance(e, ast.Starred) and isinstance(e.value, ast.Name) and e.value.id not in known:
                    yield e.lineno, '*' + e.value.id
    for node in ast.walk(tree):
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add) and isinstance(node.right, ast.Name) and node.right.id not in known:
            left = node.left
            while isinstance(left, ast.BinOp):
                left = left.left
            if isinstance(left, ast.List) and any(isinstance(e, ast.Constant) and e.value == 'docker' for e in left.elts[:1]):
                yield node.lineno, '+ ' + node.right.id


def logical_lines(text):
    first, parts = 1, []
    for number, line in enumerate(text.split('\n'), 1):
        if not parts:
            first = number
        going = line.endswith('\\')
        parts.append(line[:-1] if going else line)
        if not going:
            yield first, ' '.join(parts)
            parts = []
    if parts:
        yield first, ' '.join(parts)


def findings(rel, text):
    out = []
    page = rel.endswith(('.md', '.txt', '.rst'))
    if not page:
        text = re.sub(r'(?m)^[ \t]*#.*$', '', text)      # the lines keep their numbers
    inside = False      # the one definition of the open array, in its home
    for number, line in (enumerate(text.split('\n'), 1) if page else logical_lines(text)):
        if rel == HOME and line.startswith('SPARKY_OPEN_ARGS=('):
            inside = True
        if inside:
            inside = not line.rstrip().endswith(')')
            text = text.replace(line, '', 1)
            continue
        plain = re.sub(r'(?<=\w)["\'\\]+(?=\w)', '', line)
        if OPEN.search(plain):
            out.append((number, 'open-paths', OPEN.search(plain)[0]))
        if not page and re.search(r'\bSPARKY_OPEN_ARGS\+?=', line):
            out.append((number, 'root', 'SPARKY_OPEN_ARGS is written only in ' + HOME))
        for value in SECURITY.findall(line) if page or rel.endswith('.py') else ():
            value = value.strip('"\'),;]')
            if not KNOWN.match(value) and not OPEN.search(value) and not (page and '`' in value) and value[:1].isalpha() and re.search('[=:]', value):
                out.append((number, 'unknown', '--security-opt ' + value))
    if page or not CONCERNED.search(text):
        return out

    def at(position):
        return text.count('\n', 0, position) + 1
    for kind, form in (('host-namespace', NAMESPACE), ('host-mount', HOST), ('host-device', DEVICE), ('root-exec', EXEC), ('cannot-judge', UNREAD)):
        out += [(at(m.start()), kind, ' '.join(m[0].split())) for m in form.finditer(text)
                if not (kind == 'cannot-judge' and another_programs(text, m.start()))
                and not (kind == 'host-mount' and m[0].lstrip().startswith('- ') and not rel.endswith(('.yaml', '.yml')))]
    # which arrays and which capabilities reach a launch, and whether every such launch is an ordinary user's
    shell, spans, uses = Shell(text), [], {}
    for m in LAUNCH.finditer(text):
        raw, end = words(text, m.end())
        options, number = launch(shell, raw, m[1]), at(m.start())
        spans.append((m.start(), end))
        mine = ordinary(options, rel)
        for name in set(re.findall(r'\$\{?(\w+)', ' '.join(raw))):
            uses.setdefault(name, []).append(mine)
        for name, values in options:
            if name is None:
                out.append((number, 'cannot-judge', values[0]))
            elif m[1] == 'exec':
                if name == 'user' and (not re.match(r'[\w:-]+$', values[-1]) or re.match(r'(?:0|root)(?::|$)', values[-1])):
                    out.append((number, 'root-exec' if re.match(r'(?:0|root)(?::|$)', values[-1]) else 'cannot-judge', '-u ' + values[-1].replace(UNKNOWN, '?')))
            elif name == 'SPARKY_OPEN_ARGS':
                if not mine:
                    out.append((number, 'root', name + ' and no ordinary --user'))
            else:
                for value in values:
                    kind = judge(name, value)
                    if kind and not (kind == 'capability' and mine):
                        out.append((number, kind, f'--{name} {value}'.replace(UNKNOWN, '?')))
    for kind, form, what in (('capability', CAPABILITY, None), ('root', re.compile(r'\$\{?SPARKY_OPEN_ARGS'), 'SPARKY_OPEN_ARGS')):
        for m in form.finditer(text):
            if any(a <= m.start() < b for a, b in spans):
                continue
            held = [n for n, w in shell.arrays.items() if form.search(' '.join(w))] + [n for n, v in shell.values.items() if form.search(' '.join(v))]
            reach = [mine for n in held for mine in uses.get(n, [])]
            if not reach or not all(reach):
                out.append((at(m.start()), kind, (what or ' '.join(m[0].split())) + ' in a form this check cannot tie to an ordinary user'))
    if rel.endswith('.py'):
        out += [(number, 'cannot-judge', what) for number, what in python_lists(text)]
    return sorted(dict.fromkeys(out))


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
            what = ' '.join(what.split())
            key = rel, kind, re.split(' in a form this| and no ordinary', what)[0]
            if key in EXCEPTIONS:
                used.add(key)
            else:
                problems.append(f'{rel}:{number}: {kind}: {what}')
    for rel, kind, what in sorted(EXCEPTIONS.keys() - used):
        problems.append(f'{rel}: exception "{kind}: {what}" finds nothing any more: take it out of EXCEPTIONS')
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
