#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""Row 1367: stops a docker build whose Dockerfile needs an image that is not on this machine. Asks Docker, never a registry.

docker build asks a registry for a missing FROM image by itself (and before that the person's credential helper, which may open a
passphrase window), and it has no --pull=never. So tools/https-only-build.sh starts this first, with docker build's own arguments.
Read: every FROM (all stages, --target or not) with its ARG values, --platform and stage names, COPY --from= and RUN --mount from=
that name no stage and no named context, a "# syntax=" line, and --build-context NAME=docker-image://IMAGE. An image of another
platform than the one asked for counts as missing, because Docker asks a registry then too.
Usage: dockerfile-images.py [docker build arguments]     exit 0: every image is here; 1: one is not; 2: the build cannot be read
"""
import os
from pathlib import Path
import platform
import re
import subprocess
import sys

ALONE = {'no-cache', 'pull', 'push', 'load', 'quiet', 'check', 'force-rm', 'rm', 'squash', 'compress', 'debug', 'help'}
OWN = {'https-only-apt', 'host-ca'}      # the two contexts https-only-build.sh names itself
MACHINES = {'x86_64': 'amd64', 'aarch64': 'arm64', 'i686': '386'}


def stop(status, *sentences):
    print(*(f'https-only-build: {s}' for s in sentences), sep='\n', file=sys.stderr)
    raise SystemExit(status)


def arguments(argv):
    """The options of a docker build command line, {name: [values]}, and its context."""
    options, context, i = {}, None, 0
    while i < len(argv):
        word, i = argv[i], i + 1
        if word.startswith('--'):
            name, joined, value = word[2:].partition('=')
        elif word.startswith('-') and word != '-':
            letters = re.match(r'-([qD]*)(.?)(.*)', word)
            name, value = {'t': 'tag', 'f': 'file', 'o': 'output', '': 'quiet'}.get(letters[2], letters[2]), letters[3].removeprefix('=')
            joined = letters[3] or not letters[2]
        else:
            context = word
            continue
        if not joined and name not in ALONE and i < len(argv):
            value, i = argv[i], i + 1
        options.setdefault(name, []).append(value)
    return options, context


def lines(text):
    """The instructions of a Dockerfile, each on one line; comments and the bodies of here-documents left out."""
    held, ends = '', []
    for line in text.splitlines():
        if ends:
            if line.strip() == ends[0]:
                ends.pop(0)
            continue
        if re.match(r'\s*#', line) or held and not line.strip():
            continue
        if line.rstrip().endswith('\\'):
            held += line.rstrip()[:-1] + ' '
            continue
        whole, held = held + line, ''
        ends = re.findall(r'<<-?["\']?(\w+)', whole) if re.match(r'\s*(?:RUN|COPY|ADD)\b', whole, re.I) else []
        if whole.strip():
            yield whole.strip()


def expand(text, values):
    def one(m):
        value = values.get(m[1] or m[2])
        if m[3] in (':-', '-'):
            return value or expand(m[4], values) if m[3] == ':-' or value is None else value
        if m[3] in (':+', '+'):
            return expand(m[4], values) if value or m[3] == '+' and value is not None else ''
        return value or ''
    return re.sub(r'\$(?:(\w+)|\{(\w+)(?:(:?[-+])([^{}]*))?\})', one, text)


def needed(text, given, contexts, asked):
    """[(image, platform or '')] in the order of the Dockerfile; an image whose name is empty has its written form in brackets."""
    here = 'linux/' + MACHINES.get(platform.machine(), platform.machine())
    target = asked or here
    values = {'BUILDPLATFORM': here, 'TARGETPLATFORM': target, 'TARGETOS': target.split('/')[0], 'TARGETARCH': target.split('/')[1] if '/' in target else ''}
    out, stages, first = [], set(), True
    if frontend := re.match(r'(?:\s*#\s*(?!syntax\b)\w+\s*=.*\n)*\s*#\s*syntax\s*=\s*(\S+)', text, re.I):
        out.append((frontend[1], ''))

    def image(name, wanted=''):
        if name.lower() not in stages | contexts | {'scratch'} and not name.isdigit():
            out.append((name, wanted))
    for line in lines(text):
        word, _, rest = line.partition(' ')
        rest = rest.strip()
        if word.upper() == 'ARG' and first:
            for name, _, value in (a.partition('=') for a in rest.split()):
                values[name] = given.get(name, expand(value.strip('"\''), values) or values.get(name, ''))
        elif word.upper() == 'FROM':
            first = False
            wanted = target
            if m := re.match(r'--platform=(\S+)\s+', rest):
                wanted, rest = expand(m[1], values), rest[m.end():]
            words = rest.split()
            name = expand(words[0].strip('"\''), values)
            image(name or f'[{words[0]}]', wanted)
            if len(words) > 2 and words[1].lower() == 'as':
                stages.add(words[2].lower())
        elif word.upper() == 'COPY':
            for m in re.findall(r'(?:^|\s)--from=(\S+)', rest):
                image(m)
        elif word.upper() == 'RUN':
            for m in re.findall(r'--mount=\S*?\bfrom=([^,\s]+)', rest):
                image(m)
    return list(dict.fromkeys(out))


def main(argv):
    options, context = arguments(argv)
    if any(v.lower() not in ('false', '0') for v in options.get('pull', [])):
        stop(2, '--pull asks a registry for every image, stopping: docker pull NAME, by you at a terminal, brings a newer one')
    if context is None:
        return      # docker build says what is missing
    file = options.get('file', [None])[-1]
    if file == '-' or context == '-' or '://' in context or context.startswith('git@'):
        stop(2, 'the Dockerfile is not a file on this machine, so its images cannot be checked, stopping')
    try:
        text = Path(file or Path(context) / 'Dockerfile').read_text()
    except OSError as e:
        stop(2, f'the Dockerfile cannot be read, stopping: {e}')
    given = {}
    for name, joined, value in (a.partition('=') for a in options.get('build-arg', [])):
        if joined or name in os.environ:
            given[name] = value if joined else os.environ[name]
    named = [c.partition('=')[::2] for c in options.get('build-context', [])]
    asked = (options.get('platform') or [os.environ.get('DOCKER_DEFAULT_PLATFORM', '')])[-1]
    images = [(v.removeprefix('docker-image://'), asked) for _, v in named if v.startswith('docker-image://')]
    said = []
    for image, wanted in images + needed(text, given, OWN | {n.lower() for n, _ in named}, asked):
        if image.startswith('['):
            said.append(f'{image[1:-1]} in a FROM line has no value, stopping: give it with --build-arg')
            continue
        done = subprocess.run(['docker', 'image', 'inspect', '--format', '{{.Os}}/{{.Architecture}}', image], capture_output=True, text=True)
        held = done.stdout.strip()
        pull = f'docker pull {f"--platform {wanted} " if wanted else ""}{image}'
        rest = f'stopping: build or load it first or, for a public image, run "{pull}" yourself at a terminal (a build never asks a registry for one)'
        if done.returncode:
            words = ' '.join(done.stderr.split())
            if not re.search(r'(?i)no such image|image not known', words):
                stop(2, f'Docker does not say whether the image {image} is on this machine, stopping: {words or "no answer"}')
            said.append(f'the image {image} is not on this machine, {rest}')
        elif wanted and held.split('/')[:2] != wanted.split('/')[:2]:
            said.append(f'the image {image} is on this machine for {held} and not for {wanted}, {rest}')
    if said:
        stop(1, *said)


if __name__ == '__main__':
    main(sys.argv[1:])
