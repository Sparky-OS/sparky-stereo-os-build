#!/usr/bin/env python3
"""Build one prepared Lean Code kernel source package unsigned, in a disposable container.

    run-kernel-build.py FLAVOUR --counter N [--memory 16g] [--floor-gb G] [--archive-config FILE]
                        [--container NAME] [--cpus N] [--jobs N] [--detach]

prepare-kernel-source.py has already written SPARKY_MIGRATION_WORK/kernel-sources/FLAVOUR. The packages stay unsigned
(no SPARKY_SIGNING_KEY_DIR is mounted): the release coordinator signs the image afterwards (kernel/qualification/sign-kernel-image.py).
Module signing uses Kbuild's own key, which exists only during the build. The tree of a finished build is pruned by
the caller once its packages are retained. SPARKY_MIGRATION_WORK may be on any local solid-state disk with room (ORDER 638;
a hard disk or a network mount is refused), so two flavours can use two disks; the build stops when it has less than
--floor-gb free (default the house floor of its disk: 1 GiB on the root file system, 2 GiB on another).
The Lean Code link gate (lean.debhelper, ORDER 198) runs inside the package build: it resolves the packages' runtime
dependencies from the public archives of --archive-config (default sparky-os/lean/archive.example.json, Debian forky main)
and starts their programs in bubblewrap. Root's container has bubblewrap installed and keeps Docker's default rights; the package
build runs in the build user's own container, the only one with open system paths (sparky-os/repo/run-build-container.sh; skill
edition-packaging, the-build-launcher-and-the-host.md).
The gate keeps the same house floors: its scratch's disk the floor above, the root file system (the host's, inside the
container) 1 GiB.
--container names the container (default sparky-lc-kernel-FLAVOUR; two runs of one flavour need two names), --cpus sets its
CPU quota (default every processor of the host) and --jobs its make jobs (default what nproc grants inside the container, the
quota; more jobs than CPUs let a quota raised later with docker update --cpus be used). --detach
starts the container detached and waits on its state, then writes docker logs to build.log: a Docker socket proxy can cut the
attached output of a long run while the build goes on (ORDER 627).
The container gets the host's provenance facts as sparky-os/repo/build-provenance.sh gives them (the build repository's commit
and whether sparky-os is dirty, the builder image's id and digests, an invocation id, the start time), so the job's
`lean.release check-debs` writes the build record (ORDER 394b, 412); the source date stays the prepared source's own.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
import uuid
from datetime import datetime, timezone
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'sparky-os' / 'config'))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'sparky-os' / 'release'))
import local_config as cfg
from build_slots import start_build
import scratch_disk

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('flavour', choices=['base', 'v3', 'rt'])
parser.add_argument('--counter', required=True)
parser.add_argument('--packaging-revision')
parser.add_argument('--memory', default='16g')
parser.add_argument('--floor-gb', type=float)
parser.add_argument('--archive-config', type=Path)
parser.add_argument('--container')
parser.add_argument('--cpus', default=str(os.cpu_count()))
parser.add_argument('--jobs', type=int)
parser.add_argument('--detach', action='store_true')
args = parser.parse_args()
base = cfg.path('SPARKY_MIGRATION_WORK')
scratch_disk.check(base)
floor = args.floor_gb if args.floor_gb is not None else scratch_disk.floor_gib(base)
kit = cfg.TREE
flavour = args.flavour
name = 'linux-stereo-' + flavour
origin = base / 'kernel-sources' / flavour
sys.path.insert(0, str(kit / 'kernel/lean'))
import upstream
upstream_version = upstream.versions(json.loads((origin / 'source/SOURCE.edition.json').read_text())['tag'])[1]
version = upstream_version + '-' + args.counter + ('.' + args.packaging_revision if args.packaging_revision else '') + '+lc1'
work = base / 'jobs' / (name + '-amd64')
if work.exists():
    raise SystemExit(f'{name}: existing job needs review; never overwrite it')
source = origin / 'source'
for filename in ['build.sh', 'stage.sh', 'check-module-signature.py', 'check-source-consumers.py']:
    assert (source / 'debian' / filename).read_bytes() == (kit / 'kernel/lean' / filename).read_bytes(), \
        'Prepared source recipe changed; repackage before building'
recipe_dir = source / 'debian/kernel-recipe'
for relative in ['libc-dev.py', 'maint/image.preinst', 'maint/image.postinst', 'maint/image.prerm', 'maint/image.postrm']:
    assert (recipe_dir / relative).read_bytes() == (kit / 'kernel/lean' / relative).read_bytes(), \
        'Prepared source recipe changed; repackage before building'
descriptor = origin / f'{name}_{version}.dsc'
sys.path.insert(0, str(kit / 'sparky-os'))
from lean.package import stanzas
fields = next(stanzas(descriptor.read_text()))
work.mkdir(parents=True)
(work / descriptor.name).hardlink_to(descriptor)
for row in fields['checksums-sha256'].splitlines():
    if not row.strip():
        continue
    expected_sha, size, filename = row.split()
    archive = origin / filename
    assert archive.stat().st_size == int(size)
    with archive.open('rb') as stream:
        assert hashlib.file_digest(stream, 'sha256').hexdigest() == expected_sha
    (work / filename).hardlink_to(archive)
shutil.move(source, work / 'source')
shutil.copy2(args.archive_config or kit / 'sparky-os/lean/archive.example.json', work / 'archives.json')
recipe = '''#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS=parallel=@JOBS@
sh /run/https-only-apt.sh
apt-get -y update
apt-get -y --no-install-recommends build-dep /work/source
apt-get -y --no-install-recommends install bubblewrap
useradd --create-home --uid 1000 builder
mkdir -p /work/lc-scratch
chown -R builder:builder /work
cd /work/source
bash /run/as-build-user.sh builder env SPARKY_LC_ARCHIVE_CONFIG=/work/archives.json SPARKY_LC_SCRATCH=/work/lc-scratch \
    dpkg-buildpackage -us -uc -b -j@JOBS@
cp .sparky-lc/source.json /work/native-source.json
tar -cJf /work/native-authored-evidence.tar.xz .sparky-lc
PYTHONPATH=/toolkit python3 -m lean.release check-debs /work/*+lc1_*.deb
find build/certs -name signing_key.pem -o -name x509.genkey > /work/key-remnants.txt
test ! -s /work/key-remnants.txt
'''
(work / 'run.sh').write_text(recipe.replace('@JOBS@', str(args.jobs) if args.jobs else '$(nproc)'))
status = dict(source=name, version=version, architecture='amd64', state='queued', archives=[],
              signed=False, source_descriptor_sha256=hashlib.sha256(descriptor.read_bytes()).hexdigest())
(work / 'status.json').write_text(json.dumps(status, indent=2) + '\n')
container = args.container or 'sparky-lc-kernel-' + flavour
image = 'sparky-lc-migration:20261020'
# container=docker: procps's trigger must not run `sysctl --system` in here (see sparky-os/repo/build-provenance.sh)
provenance = ['-e', 'container=docker', '-e', 'SPARKY_BUILD_INVOCATION=' + str(uuid.uuid4()),
              '-e', 'SPARKY_BUILD_STARTED=' + datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
              '-e', 'SPARKY_BUILD_IMAGE_NAME=' + image]
commit = subprocess.run(['git', '-C', str(kit), 'rev-parse', '--verify', 'HEAD'], capture_output=True, text=True)
if commit.returncode == 0 and len(commit.stdout.strip()) == 40:
    dirty = subprocess.run(['git', '-C', str(kit), 'status', '--porcelain', '--untracked-files=normal', '--', 'sparky-os'],
                           capture_output=True, text=True, check=True).stdout.strip()
    provenance += ['-e', 'SPARKY_BUILD_COMMIT=' + commit.stdout.strip(), '-e', 'SPARKY_BUILD_DIRTY=' + ('1' if dirty else '0')]
else:
    print('provenance: NOT recorded: the build repository is not a git checkout with a commit', file=sys.stderr)
image_id = subprocess.run(['docker', 'image', 'inspect', '--format', '{{.Id}}', image], capture_output=True, text=True)
if image_id.returncode == 0 and image_id.stdout.strip().startswith('sha256:'):
    digests = subprocess.run(['docker', 'image', 'inspect', '--format', '{{range .RepoDigests}}{{.}} {{end}}', image],
                             capture_output=True, text=True).stdout.strip()
    provenance += ['-e', 'SPARKY_BUILD_IMAGE_ID=' + image_id.stdout.strip(), '-e', 'SPARKY_BUILD_IMAGE_REPO_DIGESTS=' + digests]
else:
    print(f'provenance: NOT recorded: docker image inspect {image} gave no id', file=sys.stderr)
# root installs the build dependencies under Docker's default rights; the build user's part runs in a second container
command = ['bash', str(Path(__file__).resolve().parents[2] / 'sparky-os/repo/run-build-container.sh'),
           *(['--detached', container] if args.detach else ['--rm', '--name', container]),
           '--platform', 'linux/amd64', '--cpus', args.cpus, '--memory', args.memory,
           '-e', f'SPARKY_LC_MIN_FREE_GIB={int(scratch_disk.floor_gib(base))}', '-v', str(work) + ':/work',
           '-v', str(kit / 'sparky-os') + ':/toolkit:ro',
           '-v', '/etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro',
           '-v', str(Path(__file__).resolve().parents[2] / 'tools' / 'https-only-apt.sh') + ':/run/https-only-apt.sh:ro',
           *provenance, image, 'bash', '/work/run.sh']
os.environ['SPARKY_BUILD_RECIPE'] = f'{Path(__file__).resolve().parents[1]}/{flavour}'  # what a killed build left is looked for by it
with (work / 'build.log').open('w') as log:
    process = start_build(command, container, log)
    status['state'] = 'building'
    (work / 'status.json').write_text(json.dumps(status, indent=2) + '\n')
    start, stopped = time.time(), False
    def running():
        return process.poll() is None  # run-build-container.sh ends with its container, detached or not
    if args.detach and process.poll():  # start_build returned: the container is there, or it did not start
        raise SystemExit(f'{container}: the container did not start, see {work / "build.log"}')
    while running():
        if shutil.disk_usage(base).free < floor * 1024**3:
            subprocess.run(['docker', 'stop', '-t', '20', container], check=False)
            stopped = True
            break
        time.sleep(5)
    if args.detach:
        process.wait()
        state = subprocess.run(['docker', 'inspect', '-f', '{{.State.Status}} {{.State.ExitCode}}', container],
                               capture_output=True, text=True, check=True).stdout.split()
        if state[:1] != ['exited']:  # the exit code of a container that still runs reads 0
            raise SystemExit(f'{container}: its end could not be read (docker inspect: {state}); it is left as it is')
        result = int(state[1])
        subprocess.run(['docker', 'logs', container], stdout=log, stderr=subprocess.STDOUT, check=True)
        subprocess.run(['docker', 'rm', container], capture_output=True, check=True)
    else:
        result = process.wait()
status.update(state='candidate-needs-review' if result == 0 else 'needs-repair',
              exit_code=result, disk_floor_stop=stopped, seconds=round(time.time() - start, 1),
              archives=sorted(p.name for p in work.glob('*+lc1_*.deb')))
(work / 'status.json').write_text(json.dumps(status, indent=2) + '\n')
print(name, status['state'], flush=True)
raise SystemExit(result)
