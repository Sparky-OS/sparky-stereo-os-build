#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""Row 1367: tools/https-only-build.sh stops before docker build when an image of the Dockerfile is not on this machine.
A stand-in docker holds the images a row names and writes down what it was asked; the real one is never called."""
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[3]
DOCKER = r'''#!/bin/sh
echo "$*" >> "$LOG"
[ "$1" = image ] || exit 0
for last; do :; done
[ -z "$AWAY" ] || { echo 'Cannot connect to the Docker daemon' >&2; exit 1; }
while read -r name platform; do [ "$name" != "$last" ] || { echo "$platform"; exit 0; }; done < "$HELD"
echo "Error response from daemon: No such image: $last" >&2; exit 1
'''
# every script of the tree that reaches the wrapper: the Dockerfile it builds, its arguments and the image it needs
ROUTES = {
    'kernel/build-deb.sh, kernel/tests/config-proof.sh': (['kernel/docker'], 'debian:testing'),
    'kernel/qualification/hibernate-bench/run-in-docker.sh': (['kernel/qualification/hibernate-bench'], 'debian:testing'),
    'sparky-os/iso-build/build-beta.sh': (['sparky-os/iso-build'], 'debian:testing@sha256:9e1caa3238f2e4eee5b28c781ec712798d5d1192a6206d9e0bc7ee2861717a00'),
    'sparky-os/repo/appstream/build-image.sh': (['sparky-os/repo/appstream'], 'debian@sha256:fea1f7fbaa08297f09c45ce561d07f078dfa10acb3cb5492d9e5f42a846bfd19'),
    'sparky-os/secureboot/sign-kernel.sh, sign-kernel-deb.sh': (['-q', '-f', 'sparky-os/secureboot/Dockerfile.sbtools', 'sparky-os/secureboot'], 'debian:testing'),
    'sparky-os/secureboot/sign-modules.sh': (['-q', '-f', 'sparky-os/secureboot/Dockerfile.sbmodules', 'sparky-os/secureboot'],
                                             'debian:testing@sha256:9e1caa3238f2e4eee5b28c781ec712798d5d1192a6206d9e0bc7ee2861717a00'),
}


class Images(unittest.TestCase):
    def build(self, arguments, held=(), **environ):
        """The wrapper with these arguments: (exit status, its words, whether docker build was started)."""
        with TemporaryDirectory() as d:
            d = Path(d)
            (d / 'docker').write_text(DOCKER)
            (d / 'docker').chmod(0o755)
            (d / 'held').write_text(''.join(f'{x if " " in x else x + " linux/amd64"}\n' for x in held))
            (d / 'log').write_text('')
            (d / 'ca-certificates.crt').write_text('')
            done = subprocess.run(['sh', str(ROOT / 'tools/https-only-build.sh'), *arguments], cwd=ROOT, capture_output=True, text=True,
                                  env=dict(os.environ, PATH=f'{d}:{os.environ["PATH"]}', LOG=str(d / 'log'), HELD=str(d / 'held'), HOST_CA_DIR=str(d), **environ))
            asked = (d / 'log').read_text().splitlines()
            self.assertFalse([a for a in asked if not a.startswith(('image inspect ', 'build '))], asked)
            return done.returncode, done.stderr, any(a.startswith('build ') for a in asked)

    def file(self, text, held=(), arguments=('--platform', 'linux/amd64'), **environ):
        with TemporaryDirectory() as d:
            (Path(d) / 'Dockerfile').write_text(text)
            return self.build([*arguments, d], held, **environ)

    def needs(self, text, *images, arguments=('--platform', 'linux/amd64')):
        """Each of the images, taken away alone, stops the build and is named; with all of them it starts."""
        self.assertEqual(self.file(text, images, arguments), (0, '', True), text)
        for missing in images:
            status, said, started = self.file(text, [i for i in images if i != missing], arguments)
            self.assertEqual((status, started), (1, False), text)
            self.assertIn(f'the image {missing.split()[0]} is not on this machine, stopping: build or load it first or, for a public image, run "docker pull ', said)

    def test_every_route_of_the_tree(self):
        named = set()
        for route, (arguments, image) in ROUTES.items():
            arguments = ['--platform', 'linux/amd64', '-t', 'x', *arguments]
            self.assertEqual(self.build(arguments, [image]), (0, '', True), route)
            status, said, started = self.build(arguments)
            self.assertEqual((status, started), (1, False), route)
            self.assertIn(f'the image {image} is not on this machine', said, route)
            folder = ''
            for part in route.split(', '):
                folder = part.rpartition('/')[0] or folder
                named.add(f'{folder}/{part.rpartition("/")[2]}')
        reach = subprocess.run(['git', '-C', str(ROOT), 'grep', '-lE', r'^[^#]*https-only-build\.sh"? ', '--', '*.sh'], capture_output=True, text=True)
        if reach.returncode == 0:       # not in a checkout: the table is then taken as it is
            self.assertEqual(set(reach.stdout.split()) - {'tools/https-only-build.sh'}, named)

    def test_the_forms_of_a_dockerfile(self):
        self.needs('FROM a:1\n', 'a:1')
        self.needs('from --platform=linux/amd64 a:1 as x\nFROM b AS y\nFROM x\nCOPY --from=y /f /f\n', 'a:1', 'b')
        self.needs('# note\nARG TAG=2 NAME="a"\nFROM ${NAME}:$TAG\nARG TAG=9\nFROM b:${TAG:-7}\n', 'a:2', 'b:2')
        self.needs('ARG BASE\nFROM ${BASE}\n', 'c:3', arguments=('--platform=linux/amd64', '--build-arg', 'BASE=c:3'))
        self.needs('FROM scratch\nCOPY --from=c:1 --chown=0 /f /f\nRUN --mount=type=bind,from=d:1,target=/d true\nRUN --mount=type=bind,from=host-ca,target=/c true\n', 'c:1', 'd:1')
        self.needs('FROM \\\n  a:1\nRUN <<END\nFROM not-an-image\nEND\nCOPY --from=0 /f /f\n', 'a:1')
        self.needs('# syntax=docker/dockerfile:1\nFROM a:1\n', 'docker/dockerfile:1', 'a:1')
        self.needs('FROM base\nCOPY --from=repo /f /f\n', 'z:1', arguments=('--build-context', 'base=docker-image://z:1', '--build-context=repo=/srv'))

    def test_an_image_of_another_platform_is_not_here(self):
        status, said, started = self.file('FROM a:1\n', ['a:1 linux/386'])
        self.assertEqual((status, started), (1, False))
        self.assertIn('the image a:1 is on this machine for linux/386 and not for linux/amd64', said)
        self.assertEqual(self.file('FROM --platform=linux/386 a:1\n', ['a:1 linux/386']), (0, '', True))
        self.assertIn('"docker pull --platform linux/386 a:1"', self.file('FROM --platform=linux/386 a:1\n')[1])

    def test_what_cannot_be_read_stops_too(self):
        for text, arguments, words, environ in (('FROM ${BASE}\n', (), '${BASE} in a FROM line has no value', {}), ('FROM a:1\n', ('--pull',), '--pull asks a registry', {}),
                                                ('FROM a:1\n', ('-f', '-'), 'not a file on this machine', {}), ('FROM a:1\n', (), 'Docker does not say whether the image a:1', {'AWAY': '1'}),
                                                ('FROM a:1\n', ('-f', '/nonexistent/Dockerfile'), 'the Dockerfile cannot be read', {})):
            status, said, started = self.file(text, ['a:1'], arguments, **environ)
            self.assertNotEqual(status, 0, words)
            self.assertFalse(started, words)
            self.assertIn(words, said)
        self.assertEqual(self.file('FROM a:1\n', ['a:1'], ('--pull=false', '--platform', 'linux/amd64')), (0, '', True))


if __name__ == '__main__':
    unittest.main()
