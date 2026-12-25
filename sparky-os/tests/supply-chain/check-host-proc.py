#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""Row 1358: no container gives root a writable view of the build host's kernel settings. Nothing is started.

Docker keeps /proc/sys, /proc/sysrq-trigger and others read-only or masked in a container. The Lean Code gate's bubblewrap
needs them open, and with them open root in the container writes the host's settings (on 2026-12-23 a dependency's trigger
changed the build host's kernel.core_pattern). So the open form is written once, in repo/build-provenance.sh
(SPARKY_OPEN_ARGS), and every other file is refused:
  open-paths      systempaths, MaskedPaths, ReadonlyPaths, --privileged or privileged: true (yes, on), whatever the quoting, also in a page
  unknown         a --security-opt whose value is not one of those known not to open the paths
  root            SPARKY_OPEN_ARGS in a launch that does not name an ordinary user and group before the image, in every value the
                  user's variable takes, or outside any launch read here
  capability      SYS_ADMIN, SYS_MODULE, SYS_RAWIO, SYS_PTRACE or ALL added to a container of root
  host-mount      the host's own /, /proc, /sys, /run, /var or Docker's folder (FOLDERS), or an engine's socket, mounted into a container,
                  however the path is spelled, also as the device of a named volume
  host-namespace  --pid, --ipc, --uts, --userns or --cgroupns=host; nsenter
  host-device     a disk of the host, its memory (/dev/mem, /dev/port), the whole of /dev, or --device-cgroup-rule
  sysctl          --sysctl
  root-exec       docker exec as root into a container that runs
  pull            a run or create without --pull=never (SPARKY_PROV_ARGS holds it): Docker would ask a registry for an image that is
                  not on this machine, and before that the person's credential helper, which may open a passphrase window (row 1367);
                  docker pull; docker build, but for tools/https-only-build.sh, which checks the Dockerfile's images first
  cannot-judge    an option, or the value of one of the options above, that comes from a variable this file does not set; the
                  starter's own number (--user "$(id -u)") with the open paths or a capability, which is root's when root starts the
                  launcher, unless the launcher refuses that first (sparky_never_root, repo/build-provenance.sh)
Options are read as Docker reads them, up to the image's name, with the variables and arrays the same file sets; so is a command
kept in an array or a variable and run from there, a program or a verb in quotes or in a variable ("docker" run, docker "$verb"),
and a list of words that a Python file builds with +, +=, append and extend.
A variable is taken for the image by its name (image, img, base), never when it ends in OPTS, ARGS and the like.
A comment line is not read. EXCEPTIONS names, with its reason, each file left; an exception that finds nothing is a fault too.
What it does not see: a container started by hand, or with options a person puts in the environment (${NET:---network none} is
read as its default); the folder behind a -v or --mount whose path is a variable not set in the file (the recipes' own form:
-v "$OUT":/out); /dev, /etc or /home as a mount; --network=host; --volumes-from; capabilities not named above, and any capability
given to an ordinary user's container; a launch without -e container=docker (SPARKY_PROV_ARGS holds it); what a launcher
reads from another file (--env-file, a compose file named in a variable) or hands to an API as anything but the words above; a
word built by a command substitution inside a value; the callers of a function that hands its words to docker (d() { docker "$@"; });
${x:+--user N}, read as given; docker exec without a user, and an image whose own USER is root, when the launch names none;
systemd-nspawn, unshare and chroot; in a page (.md, .txt, .rst) everything but the first two kinds.
What it does not see of the pull rule: docker compose run or up, docker service create; buildah and skopeo; docker-py's containers.run and
images.pull and the API's images/create; words that xargs or a JavaScript or Perl list hands to docker; a program's name built from
pieces (${a}er) or by a command ($(command -v docker) run); a verb this file does not set (docker "$1"); SPARKY_PROV_ARGS emptied after
sparky_provenance_init, or its stop ignored (sparky_provenance_init X || true).
What it does not see of the rights: nsenter named by a variable; RUN --security=insecure in a Dockerfile and buildx --allow; a mount
source that climbs from a variable ($PWD/../../../proc); --runtime.
Usage: check-host-proc.py [BUILD_ROOT]      exit 0 when nothing is found
"""
import argparse
import ast
from pathlib import Path
import posixpath
import re
import subprocess

HOME = 'sparky-os/repo/build-provenance.sh'
BUILDER, IMAGES = 'tools/https-only-build.sh', re.compile(r'(?m)^python3 -I "\$here/dockerfile-images\.py" "\$@"$')     # the one docker build, and its check
OWN = {f'sparky-os/tests/supply-chain/{name}' for name in ('check-host-proc.py', 'test-host-proc.py', 'check-container-core.py', 'test-container-core.py')}
OWN.add('sparky-os/lean/tests/test_provenance_init.py')     # it names the words the build user's container must get
OWN.add('sparky-os/tests/supply-chain/test-dockerfile-images.py')     # it names the sentence of dockerfile-images.py; its docker is a stand-in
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
        'a login proof (no network, unless its caller opens one with NET: ${NET---network none}): SYS_PTRACE reaches the processes of its own container only, under Docker\'s default paths',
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
    ('sparky-os/tests/live-captions/rig/rerun.py', 'cannot-judge', "'--device',"): 'device, set in the file: the render node or the NVIDIA card',
    ('sparky-os/tests/live-captions/rig/rerun.py', 'cannot-judge', '*"$options"'): CALLERS + ', in the same file',
    ('sparky-os/tests/live-captions/rerun-milestone2.py', 'cannot-judge', '*"$options"'): CALLERS + ', in the same file',
    ('sparky-os/tests/lab/lab.py', 'cannot-judge', '--device ?'): 'the devices of the row in matrix.json: render nodes and /dev/kvm',
    ('tools/dockerfile-images.py', 'pull', 'docker pull asks a registry'): 'its sentence to the person names docker pull; it starts docker image inspect and nothing else',
    **{('tools/kde-ci-local/kde-ci-local', 'pull', f'docker {act} asks a registry'): "a person's own run of KDE's CI, no recipe: it fetches KDE's job images and says so first (pulling)"
       for act in ('pull', 'build')},
    ('tools/kde-ci-local/kde-ci-local', 'cannot-judge', '--device ?:/dev/dri/card1'): 'the vkms card the program finds itself',
}
# any quoting: the words are looked for after quotes and backslashes inside a word are taken away
# (ReadOnlyPaths, with a capital O, is systemd's unit setting and another matter)
OPEN = re.compile(r'(?!ReadOnlyPaths)(?:(?i:systempaths|maskedpaths|readonlypaths|--privileged\b(?!=false)|\bprivileged["\']?\s*[:=]\s*["\']?(?:true|yes|on|y)\b))')
SECURITY = re.compile(r'--security-opt(?:[=\s]+|["\']\s*,\s*)(\S+)')
KNOWN = re.compile(r'(?:no-new-privileges(?:[:=]true)?|seccomp[:=][\w./-]+|apparmor[:=][\w./-]+|label[:=][\w:.-]+|writable-cgroups=(?:true|false))$')
# between an option and its value: a space, a line's end, =, or the comma of a list of quoted words
SEP = r'(?:(?:[=\s]|["\']\s*,)\s*)["\']?'
CAPABILITY = re.compile(r'(?:--cap-add' + SEP + r'|"CapAdd"\s*:\s*\[\s*(?:"\w+"\s*,\s*)*"|\bcap_add["\']?\s*[:=]\s*\[?\s*(?:["\']?\w+["\']?\s*,\s*)*["\']?|\bcap_add:\s*\n(?:\s*-\s*\S+\s*\n)*?\s*-\s*["\']?)'
                        r'(?:CAP_)?(SYS_(?:ADMIN|MODULE|RAWIO|PTRACE)|ALL)\b', re.I)
# where a mount's source stands: -v, a list entry of a compose file, src= and source=, and the device of a named volume
MOUNT = re.compile(r'(?:(?:(?<!\S)-v\s*|--volume' + SEP + r'|["\']-v["\']\s*,\s*)["\']?|^(?P<list>\s*-\s*)["\']?(?=\S+:/))(?P<a>[^\s:,"\']+)["\']?:'
                   r'|\b(?:src|source)=["\']?(?P<b>[^\s,"\']+)|(?:volume-opt=|--opt[\s=]+|(?<!\S)-o\s*)device=["\']?(?P<c>[^\s,"\']+)'
                   r'|^\s*(?:-\s*)?(?P<yaml>source|device):\s*["\']?(?P<d>[^\s,"\']+)', re.M)
OTHER_MOUNT = re.compile(r'--use-api-socket|(?:volume-opt=|--opt[\s=]+|(?<!\S)-o\s*)type=["\']?(?:proc|sysfs)\b')
FOLDERS = re.compile(r'/|/(?:proc|sys)(?:/.*)?|/run|/var(?:/run|/lib)?|/var/lib/(?:docker|containerd|containers)(?:/.*)?'
                     r'|/(?:var/)?run/(?:docker|containerd|podman|crio)(?:/.*)?|.*/(?:docker|containerd|podman|crio)\.sock', re.S)
# the same in the words of the API or of a Python library: "Binds": ["/:/host"], volumes={'/': ...}, devices=['/dev/sda:...']
LISTED = re.compile(r'["\']?\b(Binds|volumes|Devices|devices|PathOnHost)["\']?\s*[:=]\s*([\[{][^\]}]*|["\'][^"\']*["\'])')
NAMESPACE = re.compile(r'--(?:pid|ipc|uts|userns|cgroupns)' + SEP + r'host\b|\b(?:pid|ipc|uts|userns|cgroupns)_mode["\']?\s*[:=]\s*["\']?host\b'
                       r'|"(?:Pid|Ipc|UTS|Userns|Cgroupns)Mode"\s*:\s*"host"|^\s+(?:pid|ipc|uts|cgroup):\s*["\']?host\b', re.M)
DEVICES = re.compile(r'/dev(?:/(?:[shv]d[a-z].*|xvd.*|nvme.*|loop.*|mapper/.*|disk/.*|dm-.*|mmcblk.*|md\d.*|sr\d.*|sg\d.*|zd\d.*|block/.*|mem|kmem|port|kmsg))?', re.S)
DEVICE = re.compile(r'--device' + SEP + r'(?P<a>/[^\s:,"\']*)')
RULE = re.compile(r'--device-cgroup-rule\b|\bdevice_cgroup_rules["\']?\s*[:=]|"DeviceCgroupRules"\s*:\s*\[\s*"')
SYSCTL = re.compile(r'--sysctls?\b|\bsysctls["\']?\s*[:=]|"Sysctls"\s*:\s*\{\s*"')
NSENTER = re.compile(r'(?<![\w.-])nsenter(?=\s+-)|["\']nsenter["\']\s*,')
EXEC = re.compile(r'["\']exec["\'][^\]]*?["\'](?:-u|--user)["\']\s*,\s*["\'](?:0|root)\b')
# a list of words (Python) that ends after the option, or gives it a name instead of a word
UNREAD = re.compile(r'["\']--(cap-add|security-opt|device|pid|ipc|uts|userns|cgroupns)(?:=?["\']\s*(?:,\s*(?=[^\s"\'])|\+)|=\{)')
# a file without one of these words starts no container and holds no option of one
CONCERNED = re.compile(r'(?i)docker|podman|nerdctl|nsenter|HostConfig|containers|services:|SPARKY_OPEN_ARGS|cap_add|--cap-add|--security-opt|--device|--userns|--cgroupns|--pid')
GAP = r'(?:[ \t]|\\\n)+'
# Docker's own options, or a variable that holds them, stand between the program and its command
GLOBALS = r'(?:' + GAP + r'(?:-\S+(?:' + GAP + r'(?!(?:run|create|exec|container)\s)[^\s;|&-][^\s;|&]*)?|"?\$[^\s;|&]+))*'
LAUNCH = re.compile(r'(?<![\w-])(?:docker|podman|nerdctl)' + GLOBALS + r'(?:\s+container)?\s+(run|create|exec)(?=\s)')
PROGRAMS = {'docker', 'podman', 'nerdctl'}
# the program's name as a word of its own, in quotes or not, for the calls LAUNCH does not match
CALL = re.compile(r'(?<![\w$.{}/=:@-])(["\']?)(?:/[\w./-]*/)?(?:docker|podman|nerdctl)\1' + r'(?=(?:[ \t]|\\\n)+["\'\\$\w-])')
ACTS = ('run', 'create', 'exec', 'pull', 'build')
# a sentence to a person that names docker pull or docker build, not handed on to a shell
SAID = re.compile(r'\b(?:echo|printf|print|SystemExit|sys\.exit)\b[^;|&\n]*$')
COMMAND = re.compile(r'(?:["\'(;&|]\s*|\b(?:sudo|then|do)\s+)$')      # where a command starts in a string of a Python file
HANDED = re.compile(r'[^\n]*\|\s*(?:sudo\s+)?(?:(?:ba|da|z)?sh|xargs|ssh)\b')
BEFORE = set('sudo exec env command nice ionice time timeout stdbuf setsid nohup taskset systemd-run'.split())
NUMBERS = re.compile(r'[1-9]\d*(?::[1-9]\d*)?$')
STARTER = re.compile(r'\$\(id -u\)(?::(?:\$\(id -g\)|[1-9]\d*))?$')      # root's when root starts the launcher
ZERO = r'"?\$(?:\(id -u\)|\{?E?UID\}?)"?\s+'
REFUSES = re.compile(r'(?m)^(?:sparky_never_root\b|\[\[?\s+' + ZERO + r'(?:!=|-ne|-gt)\s+"?0"?\s*\]\]?\s*\|\|[^\n]*\bexit [1-9]'
                     r'|\[\[?\s+' + ZERO + r'(?:==?|-eq)\s+"?0"?\s*\]\]?\s*&&[^\n]*\bexit [1-9]'
                     r'|if not os\.gete?uid\(\):\s*(?:raise|sys\.exit)|if os\.gete?uid\(\) == 0:\s*(?:raise|sys\.exit))')
ANSWERER = '$2:$3'      # build-provenance.sh, sparky_build_step: two numbers that sparky_build_serve has read as not 0
# docker run's options without a value; every other one takes one
ALONE = set('detach interactive tty rm init privileged read-only publish-all no-healthcheck oom-kill-disable sig-proxy '
            'disable-content-trust quiet help use-api-socket replace no-hosts tls-verify'.split())
JUDGED = ('cap-add', 'security-opt', 'device', 'pid', 'ipc', 'uts', 'userns', 'cgroupns')
# a variable is the image when its name says so: a word for an image in it, and none for options at its end
IMAGE = re.compile(r'(?i)(?:^|_|(?<=[a-z]))(?:image|img|base)(?:s|\d+)?(?:$|_)')
NOT_IMAGE = re.compile(r'(?i)(?:opts?|options?|args?|arguments?|flags?|extras?|more|params?|words|line|command|cmd|mounts?|volumes?|env)$')
STARTED = ': root when root starts the launcher (sparky_never_root before it refuses that)'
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
    blank = ' \t' if '\n' in ends else ' \t\n'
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
        elif c in blank or c in ends or (c == '#' and not started):
            if started:
                out.append(word)
                word, started = '', False
            if c not in blank:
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
        self.values, self.arrays, self.built = {}, {}, []      # built: [name, where, its words, where each part of it stands]
        for m in re.finditer(r'(?:^|[\s;()&|])(\w+)(\+?)=(\(?)', text):
            name, more = m[1], m[2]
            if m[3]:
                part, end = words(text, m.end(), ')')
                self.arrays.setdefault(name, []).extend(part)
                held = [b for b in self.built if b[0] == name]
                if more and held:
                    held[-1][2].extend(part)
                    held[-1][3].append((m.start(1), end))
                else:
                    self.built.append([name, m.start(1), part, [(m.start(1), end)]])
                continue
            part, end = words(text, m.end()) if text[m.end():m.end() + 1] not in ('', ' ', '\n', ';') else ([''], m.end())
            value, held = (part or [''])[0], self.values.setdefault(name, [])
            itself = re.compile(r'\$(?:%s\b|\{%s\})' % (name, name))
            # x="$x more" and x+=more hold what x held before
            now = [old + value for old in held] if more and held else \
                [itself.sub(lambda _: re.sub(r'^"(.*)"$', r'\1', old, flags=re.S), value) for old in held[-4:]] if held and itself.search(value) else [value]
            held.extend(now)
            for whole in now:
                inner = re.sub(r'^(["\'])(.*)\1$', r'\2', whole, flags=re.S)
                if not inner.startswith(('$(', '`')):
                    self.built.append([name, m.start(1), words(inner)[0], [(m.start(1), m.end() + len(value))]])

    def read(self, word, seen=()):
        """Every text the word can be, without its quotes; UNKNOWN for what the file does not say."""
        out, i = [''], 0
        while i < len(word):
            c = word[i]
            if c == '\\':
                piece, i = [word[i + 1:i + 2]], i + 2
            elif word.startswith("$'", i) and (end := word.find("'", i + 2)) > 0:
                piece, i = [re.sub(r'\\x([0-9a-fA-F]{1,2})|\\([0-7]{1,3})', lambda m: chr(int(m[1], 16) if m[1] else int(m[2], 8)), word[i + 2:end])], end + 1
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


def program(line):
    """(one of ACTS; the words after it) of a list of words that starts docker, or None."""
    i = 0
    while i < len(line):
        word, texts = line[i]
        i += 1
        if {t.rsplit('/', 1)[-1] for t in texts} & PROGRAMS or UNKNOWN in ''.join(texts) and re.search(r'(?i)docker|podman', word):
            break
        if not any(t in BEFORE or re.match(r'-|\w+=|[\d.]+[smh]?$|$', t) for t in texts):
            return None
    while i < len(line):
        word, texts = line[i]
        i += 1
        if act := next((t for t in texts if t in ACTS), None):
            while i < len(line) and line[i][1][0] in ACTS:       # the other values of an unquoted $verb, each a word here
                i += 1
            return act, line[i:]
        if texts[0].startswith('-'):
            i += '=' not in texts[0] and texts[0] not in ('-D', '--debug', '--tls', '--tlsverify')
        elif not (UNKNOWN in texts[0] or texts[0] in ('', 'container', 'image', 'buildx', 'builder')):
            return None
    return None


def an_image(word):
    names = re.findall(r'\$\{?(\w+)', word)
    return bool(names) and '[@]' not in word and '[*]' not in word and any(IMAGE.search(n) and not NOT_IMAGE.search(n) for n in names)


def launch(line, act='run'):
    """The options before the image: (option without its dashes, its possible values); the option None is a word nobody can read.
    And whether the image was reached."""
    out, i = [], 0
    while i < len(line):
        word, texts = line[i]
        i += 1
        if word in ('SPARKY_OPEN_ARGS', 'SPARKY_PROV_ARGS'):
            out.append((word, ['']))
            continue
        if re.match(r'-*\{[^{}"\']*,[^{}"\']*\}', word):         # {--pid,host}
            out.append((None, [word]))
            continue
        dashed = [t for t in texts if t.startswith('-')]
        unread = word[:1] == '*' or any(t.startswith(UNKNOWN) for t in texts) and not (act == 'exec' or an_image(word))
        if unread and (dashed or act != 'exec' or re.search(r'\$\{?@|\[[@*]\]|^\*', word)):
            out.append((None, [word]))
            if not dashed:
                continue
        elif act == 'exec' and not dashed and re.search(r'\$\{?@|\[[@*]\]|^\*', word):
            out.append((None, [word]))
            continue
        if not dashed:
            if not any(texts):       # an empty value is no word
                continue
            return out, True
        found = {}
        for text in dashed:
            if text.startswith('--'):
                name, joined, value = text[2:].partition('=')
            else:
                letters = re.match(r'-([dPitq]*)(.?)(.*)', text, re.S)
                name, value, joined = letters[2] or 'interactive', letters[3].removeprefix('='), letters[3]
                name = {'u': 'user', 'v': 'volume'}.get(name, name)
            found.setdefault((name, bool(joined)), []).append(value)
        taken = False
        for (name, joined), values in found.items():
            if UNKNOWN in name:
                out.append((None, [word]))
                continue
            if not joined and name not in ALONE and i < len(line):
                values, taken = line[i][1], True
                if name == 'user' and UNKNOWN in ''.join(values):
                    values = [v if UNKNOWN not in v else line[i][0].strip('"') for v in values]
            out.append((name, values))
        i += taken
    return out, False


def ordinary(options, rel, refused):
    """'yes', 'starter' (the number of whoever starts the launcher) or '' for the user of a launch: every value the last --user can take."""
    users = [values for name, values in options if name == 'user'][-1:]
    if not users or any(re.match(r'(?:0|root)$', v) for name, values in options if name == 'group-add' for v in values):
        return ''
    kinds = {'yes' if NUMBERS.match(v) or rel == HOME and v == ANSWERER else 'starter' if STARTER.match(v) else '' for v in users[0]}
    return '' if '' in kinds else 'starter' if 'starter' in kinds and not refused else 'yes'


def of_the_host(path):
    """A mount source that is one of FOLDERS, however it is spelled."""
    return bool(FOLDERS.fullmatch(posixpath.normpath(path).replace('//', '/') if path[:1] == '/' else path))


def a_device(path):
    return path[:1] == '/' and bool(DEVICES.fullmatch(posixpath.normpath(path).replace('//', '/')))


def mounted(text, yaml=True):
    """(where, what) of each mount of the host's own folders in a text."""
    for m in MOUNT.finditer(text):
        if (m['list'] or m['yaml']) and not yaml:
            continue
        if of_the_host(m['a'] or m['b'] or m['c'] or m['d']):
            yield m.start(), ' '.join(m[0].split())
    for m in OTHER_MOUNT.finditer(text):
        yield m.start(), ' '.join(m[0].split())


def judge(name, value):
    """The kind of finding an option with this value is, or None."""
    if name in JUDGED and UNKNOWN in value:
        return None if name == 'pid' and value.startswith('container:') or name == 'security-opt' and value.startswith('seccomp=') else 'cannot-judge'
    text = f'--{name}={value}'
    if name == 'pull':
        return None if value == 'never' else 'cannot-judge' if UNKNOWN in value else 'pull'
    if name == 'sysctl':
        return 'sysctl'
    if name == 'device-cgroup-rule' or name == 'device' and a_device(value.partition(':')[0]):
        return 'host-device'
    if name == 'security-opt' and not KNOWN.match(value) and not OPEN.search(value):
        return 'unknown'
    if next(mounted(text, False), None):
        return 'host-mount'
    for kind, form in (('open-paths', OPEN), ('host-namespace', NAMESPACE), ('capability', CAPABILITY)):
        if form.search(text):
            return kind


def another_programs(text, position):
    """The list of words around this option starts with a program that is not docker."""
    first = re.match(r'\s*["\']([^"\']*)', text[text.rfind('[', 0, position) + 1:])
    return bool(first) and first[1][:1] != '-' and first[1] not in ('docker', 'podman', 'nerdctl')


class Python:
    """The lists of words a Python file builds, followed by name within a function and the module: +, +=, append, extend, *more."""
    def __init__(self, text):
        self.tree, self.held, self.given, self.outer, self.scope, self.parent, self.defined = ast.parse(text), {}, {}, {}, {}, {}, {}
        self.visit(self.tree, None)

    def note(self, scope, name, how, value):
        self.held.setdefault(scope, {}).setdefault(name, []).append((how, value))

    def visit(self, node, scope):
        self.scope[node] = scope
        inner = scope
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
            inner, a = node, node.args
            self.outer[node] = scope
            names, defaults = [x.arg for x in a.posonlyargs + a.args], a.defaults
            self.given[node] = dict(zip(names, [None] * (len(names) - len(defaults)) + defaults)) | dict(zip([x.arg for x in a.kwonlyargs], a.kw_defaults)) \
                | {x.arg: None for x in (a.vararg, a.kwarg) if x}
            if not isinstance(node, ast.Lambda):
                self.defined[node.name] = node
        for child in ast.iter_child_nodes(node):
            self.parent[child] = node
            self.visit(child, inner)
        # noted after the children, in the order of the file
        if isinstance(node, ast.Assign):
            for target in node.targets:
                self.target(scope, target, node.value)
        elif isinstance(node, (ast.AnnAssign, ast.NamedExpr)) and node.value:
            self.target(scope, node.target, node.value)
        elif isinstance(node, ast.AugAssign) and isinstance(node.target, ast.Name):
            self.note(scope, node.target.id, '+', node.value)
        elif isinstance(node, (ast.For, ast.AsyncFor, ast.comprehension)):
            self.target(scope, node.target, node.iter, 'each')
        elif isinstance(node, ast.withitem) and node.optional_vars:
            self.target(scope, node.optional_vars, None)
        elif isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and isinstance(node.func.value, ast.Name) and node.args:
            if node.func.attr in ('extend', 'append', 'insert'):
                self.note(scope, node.func.value.id, '+' if node.func.attr == 'extend' else 'one', node.args[-1])

    def target(self, scope, target, value, how='='):
        if isinstance(target, ast.Name):
            self.note(scope, target.id, how, value)
        elif isinstance(target, ast.Subscript) and isinstance(target.slice, ast.Slice) and isinstance(target.value, ast.Name):
            self.note(scope, target.value.id, '+', value)       # command[2:2] = more
        elif isinstance(target, (ast.Tuple, ast.List)):
            same = how == '=' and isinstance(value, (ast.Tuple, ast.List)) and len(value.elts) == len(target.elts)
            for i, part in enumerate(target.elts):
                self.target(scope, part, value.elts[i] if same else None)

    def find(self, name, scope):
        """What the name is given where it is used: [(how, value)], or None when this file does not say."""
        while True:
            held = self.held.get(scope, {}).get(name)
            if scope in self.given and name in self.given[scope]:
                return [('=', None), *([('=', self.given[scope][name])] if self.given[scope][name] else []), *(held or [])]
            if held:
                return held
            if scope is None:
                return None
            scope = self.outer.get(scope)

    @staticmethod
    def written(node):
        if isinstance(node, ast.Constant):
            return str(node.value)
        if isinstance(node, ast.Name):
            return f'"${node.id}"'
        if isinstance(node, ast.Attribute):
            return f'"${node.attr}"'
        if isinstance(node, ast.Subscript):
            return Python.written(node.slice).replace('"', '').join(('"$', '"')) if isinstance(node.slice, ast.Constant) else Python.written(node.value)
        if isinstance(node, ast.Call):
            return Python.written(node.args[0] if isinstance(node.func, ast.Name) and node.func.id == 'str' and node.args else node.func)
        if isinstance(node, ast.JoinedStr) and node.values:
            return Python.written(node.values[0])
        if isinstance(node, (ast.FormattedValue, ast.Starred)):
            return Python.written(node.value)
        if isinstance(node, ast.BinOp):
            return Python.written(node.left)
        if isinstance(node, ast.IfExp):
            return Python.written(node.body)
        return type(node).__name__

    def texts(self, node, seen=()):
        """Every text the expression can be, as Shell.read."""
        def joined(parts):
            out = ['']
            for part in parts:
                out = [a + b for a in out for b in dict.fromkeys(part)][:32]
            return out
        if node is None or node in seen or len(seen) > 40:
            return [UNKNOWN]
        seen = (*seen, node)
        if isinstance(node, ast.Constant):
            return [str(node.value)]
        if isinstance(node, ast.JoinedStr):
            return joined([self.texts(v, seen) for v in node.values])
        if isinstance(node, ast.FormattedValue):
            return self.texts(node.value, seen)
        if isinstance(node, ast.BinOp) and isinstance(node.op, (ast.Add, ast.Div)):
            return joined([self.texts(node.left, seen), ['' if isinstance(node.op, ast.Add) else '/'], self.texts(node.right, seen)])
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Mod) and isinstance(node.left, ast.Constant):
            values = node.right.elts if isinstance(node.right, ast.Tuple) else [node.right]
            pieces = re.split(r'%[\d.]*[sdr]', str(node.left.value))
            return joined([x for i, piece in enumerate(pieces) for x in ([piece], *([self.texts(values[i], seen)] if i < len(values) and i < len(pieces) - 1 else []))])
        if isinstance(node, ast.IfExp):
            return self.texts(node.body, seen) + self.texts(node.orelse, seen)
        if isinstance(node, ast.BoolOp):
            return [t for v in node.values for t in self.texts(v, seen)]
        if isinstance(node, ast.Name):
            out = []
            for how, value in self.find(node.id, self.scope.get(node)) or [('=', None)]:
                if how == 'each':
                    out += [t for _, texts in self.items(value, seen) for t in texts]
                elif how == '+':
                    out = [a + b for a in out for b in self.texts(value, seen)][:32]
                else:
                    out += self.texts(value, seen)
            return list(dict.fromkeys(out))[:32] or [UNKNOWN]
        if isinstance(node, ast.Call):
            name = self.written(node.func)[2:-1]
            if name in ('getuid', 'geteuid', 'getgid', 'getegid'):
                return ['$(id -u)' if name.endswith('uid') else '$(id -g)']
            if name in ('str', 'Path', 'PurePath') and len(node.args) == 1:
                return self.texts(node.args[0], seen)
            if name in ('get', 'getenv') and len(node.args) == 2:
                return [UNKNOWN, *self.texts(node.args[1], seen)]
        return [UNKNOWN]

    def items(self, node, seen=()):
        """The words of a list, as Shell.options; a word that starts with * is a part this file does not say."""
        unread = [('*' + (self.written(node) if node else ''), [UNKNOWN])]
        if node in seen or node is None or len(seen) > 40:
            return unread
        if isinstance(node, (ast.List, ast.Tuple, ast.Set)):
            out = []
            for e in node.elts:
                out += self.items(e.value, (*seen, node)) if isinstance(e, ast.Starred) else [(self.written(e), self.texts(e, seen))]
            return out
        seen = (*seen, node)
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
            return self.items(node.left, seen) + self.items(node.right, seen)
        if isinstance(node, ast.IfExp):
            return self.items(node.body, seen) + self.items(node.orelse, seen)
        if isinstance(node, ast.BoolOp):
            return [x for v in node.values for x in self.items(v, seen)]
        if isinstance(node, ast.Constant) and not node.value:
            return []
        if isinstance(node, (ast.ListComp, ast.GeneratorExp)):
            pairs = node.generators[-1].iter        # [x for d in devices for x in ('--device', d)]
            if len(node.generators) > 1 and isinstance(node.elt, ast.Name) and isinstance(pairs, (ast.Tuple, ast.List)):
                return self.items(pairs, seen)
            return [(self.written(node.elt), self.texts(node.elt, seen))]
        if isinstance(node, ast.Name):
            held = self.find(node.id, self.scope.get(node))
            return [x for line, _ in self.builds(held, seen, node.id) for x in line] if held else unread
        if isinstance(node, ast.Call):
            name = self.written(node.func)[2:-1]
            if name == 'provenance_args':
                return [('SPARKY_PROV_ARGS', ['SPARKY_PROV_ARGS'])]
            if name in ('list', 'tuple', 'sorted') and isinstance(node.func, ast.Name) and len(node.args) == 1:
                return self.items(node.args[0], seen)
            if name == 'split':
                said = node.func.value if isinstance(node.func.value, ast.Constant) else node.args[0] if node.args else None
                if isinstance(said, ast.Constant) and isinstance(said.value, str):
                    return [(w, [w]) for w in said.value.split()]
            if isinstance(node.func, ast.Name) and name in self.defined:
                back = [n.value for n in ast.walk(self.defined[name]) if isinstance(n, ast.Return) and n.value]
                return [x for value in back for x in self.items(value, seen)] or unread
        return unread

    def builds(self, held, seen=(), name=''):
        """Each list a name is given and what is added to it: (its words, the expressions they come from)."""
        out = []
        for how, value in held:
            if how in ('=', 'each') or not out:
                out.append(([], []))
            line, nodes = out[-1]
            line += [(self.written(value), self.texts(value, seen))] if how == 'one' else self.items(value, seen) if value and how != 'each' else [(f'*"${name}"', [UNKNOWN])]
            nodes += [value] if value is not None else []
        return out

    def launches(self):
        """(the words, the expressions, whether the list is a part of another one) of each list that starts docker."""
        parts = {n.id for n in ast.walk(self.tree) if isinstance(n, ast.Name) and isinstance(self.parent.get(n), (ast.BinOp, ast.Starred))}
        for names in self.held.values():
            for name, held in names.items():
                for line, nodes in self.builds(held, name=name):
                    if nodes:
                        yield line, nodes, name in parts
        for node in self.scope:
            above = self.parent.get(node)
            if isinstance(node, (ast.List, ast.Tuple)) or isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
                if not isinstance(above, (ast.BinOp, ast.Starred, ast.List, ast.Tuple)) and not (isinstance(above, ast.Assign) and isinstance(above.targets[0], ast.Name)):
                    yield self.items(node), [node], False
            elif isinstance(node, ast.Call) and re.fullmatch(r'"\$_?(?:docker|podman)"', self.written(node.func)):
                yield [('docker', ['docker']), *self.items(ast.Tuple(elts=node.args))], [node], False
            elif isinstance(node, ast.BinOp) and isinstance(node.op, ast.Mod) and not isinstance(above, ast.BinOp):        # 'docker run --pid=%s img' % mode
                for text in self.texts(node):
                    if re.match(r'\s*(?:sudo\s+)?(?:docker|podman|nerdctl)\s', text):
                        yield [(w, [w]) for w in words(text)[0]], [node], False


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
    script = rel.endswith('.py') or text.startswith('#!') and 'python' in text.partition('\n')[0]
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
    python = None
    if script:
        try:
            python = Python(text)
        except (SyntaxError, ValueError, RecursionError):
            out.append((1, 'cannot-judge', 'a Python file that this check cannot read'))
    spoken = text       # without the sentences of a Python file's own documentation
    if python:
        lines = text.split('\n')
        for node in python.scope:
            if isinstance(node, ast.Expr) and isinstance(node.value, ast.Constant) and isinstance(node.value.value, str):
                lines[node.lineno - 1:node.end_lineno] = [''] * (node.end_lineno - node.lineno + 1)
        spoken = '\n'.join(lines)
    shell, spans, uses, ranges = Shell(spoken), [], {}, []

    def judged(line, act, number, part=False):
        """One launch: its findings; and whether its user is an ordinary one."""
        if act in ('pull', 'build'):
            if not (act == 'build' and rel == BUILDER and any(at(m.start()) < number for m in IMAGES.finditer(text))):
                out.append((number, 'pull', f'docker {act} asks a registry'))
            return ''
        options, whole = launch(line, act)
        mine = ordinary(options, rel, any(r <= number for r in refusals))
        for name, values in options:
            if name is None:
                out.append((number, 'cannot-judge', values[0]))
            elif act == 'exec':
                for value in values if name == 'user' else ():
                    if re.match(r'(?:0|root)(?::|$)', value):
                        out.append((number, 'root-exec', '-u ' + value))
                    elif not re.match(r'[\w:-]+$|\$\(id -u\)', value):
                        out.append((number, 'cannot-judge', '-u ' + value.replace(UNKNOWN, '?')))
                if name == 'privileged':
                    out.append((number, 'open-paths', '--privileged'))
            elif name == 'SPARKY_OPEN_ARGS':
                if not mine:
                    out.append((number, 'root', name + ' and no ordinary --user'))
                elif mine == 'starter':
                    out.append((number, 'cannot-judge', name + STARTED))
            else:
                for value in values:
                    kind = judge(name, value)
                    if kind == 'capability' and mine:
                        if mine == 'yes':
                            continue
                        out.append((number, 'cannot-judge', f'--{name} {value}' + STARTED))
                    elif kind:
                        out.append((number, kind, f'--{name} {value}'.replace(UNKNOWN, '?')))
        if act != 'exec' and not {'pull', 'SPARKY_PROV_ARGS'} & {name for name, _ in options} and (whole or not part):
            out.append((number, 'pull', act + ' without --pull=never'))
        return mine

    refusals = [at(m.start()) for m in REFUSES.finditer(text)]
    if python:
        for line, nodes, part in python.launches():
            if started := program(line):
                judged(started[1], started[0], nodes[0].lineno, part)
                ranges += [(n.lineno, n.end_lineno) for n in nodes]

    def in_a_list(number):
        return any(a <= number <= b for a, b in ranges)
    # a command kept in an array or a variable, with the words that follow where it is used
    for name, start, raw, parts in shell.built:
        line = shell.options(raw)
        if not line or not any({t.rsplit('/', 1)[-1] for t in texts} & PROGRAMS for _, texts in line[:4]):
            continue
        sites = [m.end() for m in re.finditer(r'"?\$(?:\{%s(?:\[[@*]\])?\}|%s\b)"?' % (name, name), spoken) if not any(a <= m.start() < b for a, b in parts)]
        found = False
        for site in sites or [None]:
            rest = shell.options(words(spoken, site)[0]) if site is not None else []
            if started := program(line + rest):
                found = True
                judged(started[1], started[0], at(start if program(line) else site))
        if program(line):
            spans += parts if found else []
    held = list(spans)
    for m in LAUNCH.finditer(spoken):
        if any(a <= m.start() < b for a, b in held):
            continue
        raw, end = words(spoken, m.end())
        spans.append((m.start(), end))
        mine = judged(shell.options(raw), m[1], at(m.start()))
        for name in set(re.findall(r'\$\{?(\w+)', ' '.join(raw))):
            uses.setdefault(name, []).append(mine)
    for m in CALL.finditer(spoken):
        if any(a <= m.start() < b for a, b in spans) or in_a_list(at(m.start())):
            continue
        raw, end = words(spoken, m.end())
        started = program([('docker', ['docker']), *shell.options(raw)])
        line = spoken[spoken.rfind('\n', 0, m.start()) + 1:m.start()]
        if started and started[1] and not (script and not COMMAND.search(line + m[1])) and not (started[0] in ('pull', 'build') and SAID.search(line) and not HANDED.match(spoken, m.end())):
            spans.append((m.start(), end))
            mine = judged(started[1], started[0], at(m.start()))
            for name in set(re.findall(r'\$\{?(\w+)', ' '.join(raw))):
                uses.setdefault(name, []).append(mine)
    yaml = rel.endswith(('.yaml', '.yml'))
    out += [(at(where), 'host-mount', what) for where, what in mounted(text, yaml)]
    out += [(at(m.start()), 'host-device', ' '.join(m[0].split())) for m in DEVICE.finditer(text) if a_device(m['a'])]
    for m in LISTED.finditer(text) if yaml or rel.endswith(('.py', '.json')) or '"HostConfig"' in text else ():
        for value in re.findall(r'["\']([^"\']+)["\']', m[2]):
            if m[1] in ('Binds', 'volumes') and of_the_host(value.partition(':')[0]):
                out.append((at(m.start()), 'host-mount', f'{m[1]} {value}'))
            elif m[1] not in ('Binds', 'volumes') and a_device(value.partition(':')[0]):
                out.append((at(m.start()), 'host-device', f'{m[1]} {value}'))
    if yaml:
        for m in re.finditer(r'(?m)^\s*security_opt:[^\n]*\n(?:\s*-[^\n]*(?:\n|$))+', text):
            out += [(at(m.start()), 'unknown', 'security_opt ' + v) for v in re.findall(r'(?m)^\s*-\s*["\']?([^\s"\']+)', m[0]) if not KNOWN.match(v) and not OPEN.search(v)]
        out += [(at(m.start()), 'host-device', ' '.join(m[0].split())) for m in re.finditer(r'(?m)^\s*-\s*["\']?(/[^\s:"\']+)', text) if a_device(m[1])]
    for kind, form in (('host-namespace', NAMESPACE), ('host-namespace', NSENTER), ('host-device', RULE), ('sysctl', SYSCTL), ('root-exec', EXEC), ('cannot-judge', UNREAD)):
        out += [(at(m.start()), kind, ' '.join(m[0].split())) for m in form.finditer(text)
                if not (kind == 'cannot-judge' and (another_programs(text, m.start()) or in_a_list(at(m.start()))))]
    # which capabilities and which use of the open array stand outside a launch, and whether every launch they reach is an ordinary user's
    for kind, form, what in (('capability', CAPABILITY, None), ('root', re.compile(r'\$\{?SPARKY_OPEN_ARGS'), 'SPARKY_OPEN_ARGS')):
        for m in form.finditer(text):
            if any(a <= m.start() < b for a, b in spans) or in_a_list(at(m.start())):
                continue
            held = [n for n, w in shell.arrays.items() if form.search(' '.join(w))] + [n for n, v in shell.values.items() if form.search(' '.join(v))]
            reach = [mine for n in held for mine in uses.get(n, [])]
            if not reach or '' in reach:
                out.append((at(m.start()), kind, (what or ' '.join(m[0].split())) + ' in a form this check cannot tie to an ordinary user'))
            elif 'starter' in reach:
                out.append((at(m.start()), 'cannot-judge', (what or ' '.join(m[0].split())) + STARTED))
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
            key = rel, kind, re.split(' in a form this| and no ordinary|: root when root', what)[0]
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
    print(f'host /proc check: {read} files read, {len(problems)} findings, {len(EXCEPTIONS)} named exceptions, '
          f'{sum(kind == "cannot-judge" for _, kind, _ in EXCEPTIONS)} of them forms it cannot judge')
    return int(bool(problems))


if __name__ == '__main__':
    raise SystemExit(main())
