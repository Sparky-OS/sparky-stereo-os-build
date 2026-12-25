#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
"""One planted red per form of check-host-proc.py, and the greens beside them. No Docker runs."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('hostproc', Path(__file__).with_name('check-host-proc.py'))
hostproc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hostproc)
THREE = '--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined'
OPEN = '"${SPARKY_OPEN_ARGS[@]}"'
ME = '--user "$(id -u):$(id -g)"'
REFUSES = '. "$HERE/../../repo/build-provenance.sh"\nsparky_never_root\n'      # the launcher does not start as root


class HostProc(unittest.TestCase):
    def kinds(self, text, rel='sparky-os/packages/x/build.sh'):
        return sorted({kind for _, kind, _ in hostproc.findings(rel, text)})

    def red(self, kind, text, rel='sparky-os/packages/x/build.sh'):
        self.assertIn(kind, self.kinds(text, rel), text)

    def green(self, text, rel='sparky-os/packages/x/build.sh'):
        self.assertEqual([kind for kind in self.kinds(text, rel) if kind != 'pull'], [], text)

    def test_the_form_of_main(self):
        self.red('open-paths', f'docker run --ulimit core=1 \\\n\t{THREE} \\\n\t"${{SPARKY_PROV_ARGS[@]}}" img bash -c true')
        self.red('open-paths', f'docker run {ME} {THREE} img true')      # also for an ordinary user: the array is the one form

    def test_any_quoting(self):
        for form in ("--security-opt 'systempaths=unconfined'", '--security-opt="systempaths=unconfined"', '--security-opt system"paths"=unconfined',
                     "--security-opt system''paths=unconfined", '--security-opt system\\paths=unconfined', '--security-opt SystemPaths=unconfined'):
            self.red('open-paths', f'docker run {form} img true')

    def test_in_a_variable(self):
        self.red('open-paths', 'gate=(--security-opt systempaths=unconfined)\ndocker run "${gate[@]}" img true')
        self.red('open-paths', 'opt=systempaths=unconfined\ndocker run --security-opt $opt img true')
        self.red('cannot-judge', 'docker run --security-opt "$opt" img true')
        self.red('cannot-judge', 'docker run --security-opt ${a}paths=unconfined img true')

    def test_an_unknown_option_of_the_family(self):
        self.red('unknown', 'podman run --security-opt unmask=ALL img true')
        self.red('unknown', 'docker run --security-opt procpaths=open img true')
        self.red('unknown', 'services:\n  a:\n    security_opt:\n      - no-new-privileges:true\n      - unmask=all', 'a/compose.yaml')
        self.green('services:\n  a:\n    security_opt:\n      - no-new-privileges:true', 'a/compose.yaml')

    def test_privileged(self):
        for form in ('--privileged', '--privileged=true', "'--privileged'", '--privi""leged'):
            self.red('open-paths', f'docker run {form} img true')
        self.red('open-paths', "run(['docker', 'run', '--privileged', image])", 'a/b.py')
        self.red('open-paths', '    privileged: true', 'a/compose.yaml')
        self.red('open-paths', "client.containers.run(image, privileged=True)", 'a/b.py')

    def test_the_api_with_empty_lists(self):
        self.red('open-paths', '''curl --unix-socket "$S" -d '{"HostConfig":{"MaskedPaths":[],"ReadonlyPaths":[]}}' http://localhost/containers/create''')
        self.red('open-paths', "host = {'ReadonlyPaths': []}", 'a/b.py')
        self.red('open-paths', '{"HostConfig": {"Privileged": true}}', 'a/create.json')

    def test_python_argv(self):
        self.red('open-paths', "c = ['docker', 'run', '--security-opt', 'systempaths=unconfined', image]", 'a/b.py')
        self.red('cannot-judge', "c = ['docker', 'run', '--security-opt', option, image]", 'a/b.py')

    def test_a_page(self):
        self.red('open-paths', 'With Docker, use `--security-opt systempaths=unconfined`.', 'sparky-os/packages/x/README.md')
        self.green('A container that is never root takes `"${SPARKY_OPEN_ARGS[@]}"`.', 'sparky-os/packages/x/README.md')

    def test_the_open_array_is_an_ordinary_users(self):
        self.green(f'{REFUSES}docker run {ME} {OPEN} img bash -c true')
        self.green(f'docker run {OPEN} --user 1000:1000 img bash -c true')
        self.red('root', f'docker run {OPEN} img bash -c true')
        self.red('root', f'docker run --user 0:0 {OPEN} img bash -c true')
        self.red('root', f'docker run --user root {OPEN} img bash -c true')
        self.red('root', f'docker run {ME} --user 0 {OPEN} img bash -c true')         # the last one counts
        self.red('root', f'docker run --user "$who" {OPEN} img bash -c true')          # cannot be read here
        self.red('root', f"docker run {OPEN} img bash -c 'runuser --user 1000 x'")     # a user inside is not the container's
        self.red('root', f'open=({OPEN})\ndocker run "${{open[@]}}" img bash -c true')
        self.green(f'{REFUSES}open=({OPEN} {ME})\ndocker run "${{open[@]}}" img bash -c true')
        self.red('root', f'start {OPEN} img')
        self.red('root', 'SPARKY_OPEN_ARGS+=(--user 0)')

    def test_capability(self):
        self.red('capability', 'docker run --cap-add SYS_ADMIN img true')
        self.red('capability', 'docker run --cap-add=CAP_SYS_ADMIN img true')
        self.red('capability', 'docker run --cap-add ALL img true')
        self.red('capability', 'more+=(--cap-add SYS_ADMIN)\ndocker run "${more[@]}" img true')
        self.red('capability', "c = ['docker', 'run', '--cap-add', 'SYS_ADMIN', image]", 'a/b.py')
        self.green(f'{REFUSES}docker run {ME} --cap-add SYS_ADMIN img true')
        self.green('docker run --cap-add SYS_NICE --cap-drop ALL img true')

    def test_the_hosts_own_proc(self):
        self.red('host-mount', 'docker run -v /proc:/host/proc img true')
        self.red('host-mount', 'docker run --mount type=bind,src=/proc/sys,dst=/x img true')
        self.red('host-mount', 'docker run -v "/sys:/sys" img true')
        self.green('docker run -v /srv/sysroot:/proc-notes img true')

    # the second reader's plants and their neighbours, one per form
    def test_the_hosts_namespaces(self):
        for name in ('pid', 'ipc', 'uts', 'userns', 'cgroupns'):
            self.red('host-namespace', f'docker run --rm --{name}=host img true')
            self.red('host-namespace', f'docker run --rm {ME} --{name} host img true')      # an ordinary user's too
            self.red('host-namespace', f'mode=host\ndocker run --rm --{name} "$mode" img true')
            self.red('host-namespace', f"c = ['docker', 'run', '--{name}=host', 'img']", 'a/b.py')
            self.red('host-namespace', f"c = ['docker', 'run']\nc += ['--{name}',\n      'host']", 'a/b.py')
            self.red('cannot-judge', f'docker run --rm --{name} "$2" img true')
        self.red('host-namespace', 'services:\n  a:\n    pid: host', 'a/compose.yaml')
        self.red('host-namespace', "client.containers.run(image, pid_mode='host')", 'a/b.py')
        self.red('host-namespace', '{"HostConfig": {"PidMode": "host"}}', 'a/create.json')
        self.green('docker run --cgroupns=private --pid "container:$1" img true')

    def test_the_hosts_folders_and_socket(self):
        for source in ('/', '/proc', '/proc/sys', '/sys', '/sys/fs/cgroup', '/var/run/docker.sock', '/run/docker.sock'):
            self.red('host-mount', f'docker run -v {source}:/host img true')
            self.red('host-mount', f'docker run --volume="{source}:/host:ro" img true')
            self.red('host-mount', f'docker run --mount type=bind,source={source},target=/host img true')
            self.red('host-mount', f'docker run --mount "type=bind,src={source},dst=/host" img true')
            self.red('host-mount', f'from={source}\ndocker run -v "$from":/host img true')
            self.red('host-mount', f"c = ['docker', 'run', '--rm', '-v', '{source}:/host', 'img']", 'a/b.py')
            self.red('host-mount', f"c = ['docker', 'run']\nc += ['--mount',\n      'type=bind,src={source},dst=/host']", 'a/b.py')
            self.red('host-mount', f'services:\n  a:\n    volumes:\n      - {source}:/host', 'a/compose.yaml')
        self.red('host-mount', 'docker run -v "$XDG_RUNTIME_DIR/docker.sock":/s img true')
        self.red('host-mount', 'docker run --use-api-socket img true')
        self.green('docker run -v /srv:/host -v "$PWD":/ -v /system:/sys2 --mount type=bind,src=/procedure,dst=/x img true')

    def test_a_block_device(self):
        for device in ('/dev/nvme0n1', '/dev/sda', '/dev/sdb1', '/dev/loop0', '/dev/mapper/root', '/dev/disk/by-id/x', '/dev/dm-0', '/dev/mmcblk0', '/dev/md0', '/dev/vda'):
            self.red('host-device', f'docker run --device {device} img true')
            self.red('host-device', f'docker run --device="{device}:/dev/x" img true')
            self.red('host-device', f"c = ['docker', 'run', '--device', '{device}', 'img']", 'a/b.py')
        self.red('host-device', 'd=/dev/sda\ndocker run --device "$d" img true')
        self.red('cannot-judge', 'docker run --device "$1" img true')
        self.red('cannot-judge', "c = ['docker', 'run', '--device', name]", 'a/b.py')
        self.green('docker run --device /dev/kvm --device nvidia.com/gpu=0 --device /dev/dri/renderD128 img true')

    def test_capabilities_in_every_spelling(self):
        for name in ('SYS_ADMIN', 'SYS_MODULE', 'SYS_RAWIO', 'SYS_PTRACE', 'ALL', 'CAP_SYS_MODULE', 'all'):
            self.red('capability', f'docker run --cap-add {name} img true')
            self.red('capability', f'docker run --cap-add="{name}" img true')
            self.red('capability', f'docker run --cap-add \\\n\t{name} img true')
            self.red('capability', f'C={name}\ndocker run --cap-add $C img true')
            self.red('capability', f"c = ['docker', 'run']\nc += ['--cap-add', '{name}']", 'a/b.py')
            self.red('capability', f"c = ['docker', 'run']\nc += ['--cap-add',\n      '{name}']", 'a/b.py')
            self.red('capability', f"c = ['docker', 'run', '--cap-add={name}']", 'a/b.py')
            self.red('capability', f'services:\n  a:\n    cap_add:\n      - NET_ADMIN\n      - {name}', 'a/compose.yaml')
        self.red('cannot-judge', 'docker run --cap-add "$1" img true')
        self.red('cannot-judge', "c = ['docker', 'run', '--cap-add', name]", 'a/b.py')
        self.red('cannot-judge', "c = ['docker', 'run', '--cap-add=' + name]", 'a/b.py')
        self.red('cannot-judge', "c = ['docker', 'run', f'--cap-add={name}']", 'a/b.py')

    def test_the_option_word_in_a_variable(self):
        self.red('open-paths', 'F=--security-opt; k=system; v=paths\ndocker run --rm $F "${k}${v}=unconfined" img true')
        self.red('open-paths', 'k=system; k+=paths\ndocker run --security-opt "$k=unconfined" img true')
        self.red('capability', 'o="--rm --cap-add SYS_ADMIN"\ndocker run $o img true')
        self.red('open-paths', 'o=--rm\n[ -z "$2" ] || o=--privileged\ndocker run $o img true')
        self.red('host-namespace', 'docker run ${DEBUG:+--pid=host} img true')
        self.red('cannot-judge', 'docker run $MORE img true')
        self.red('cannot-judge', 'docker run "${more[@]}" img true')
        self.red('cannot-judge', 'docker run --rm "$@"')
        self.red('cannot-judge', 'docker run $(options) img true')
        self.red('open-paths', "o = 'system' + 'paths=unconfined'\nc = ['docker', 'run']\nc += ['--security-opt', o]", 'a/b.py')
        self.red('open-paths', "o = 'system' + 'paths=unconfined'\nc = ['docker', 'run']\nc += ['--security-opt',\n      o]", 'a/b.py')
        self.red('cannot-judge', "def go(more):\n    run(['docker', 'run', *more, 'img'])", 'a/b.py')
        self.red('cannot-judge', "def go(more):\n    run(['docker', 'run'] + more + ['img'])", 'a/b.py')
        self.green('more=(--rm --cpus 4)\ndocker run "${more[@]}" "$IMAGE" true')
        self.green('docker run ${CPUS:+--cpus "$CPUS"} "$IMAGE" true')
        self.green("more = ['--rm']\nmore += ['--cpus', n]\nrun(['docker', 'run', *more, 'img'])", 'a/b.py')

    def test_the_user_is_read_before_the_image(self):
        self.red('root', f'docker run {ME} -uroot {OPEN} img bash -c true')
        self.red('root', f'docker run {ME} -u0 {OPEN} img bash -c true')
        self.red('root', f'docker run {ME} -itu 0 {OPEN} img bash -c true')
        self.red('root', f'docker run {OPEN} img python3 x.py --user 1000')
        self.red('root', f'docker run {OPEN} img true # --user 1000')
        self.red('root', f'docker run {OPEN} "$IMAGE" env --user 1000 true')
        self.green(f'docker run -u1000:1000 {OPEN} img true')

    def test_root_goes_into_a_running_container(self):
        for form in ('-u 0', '-u0', '--user root', '--user=0:0', '-itu root'):
            self.red('root-exec', f'docker exec {form} "$user" bash -c true')
        self.red('root-exec', "run(['docker', 'exec', '-u', '0', name, 'true'])", 'a/b.py')
        self.red('cannot-judge', 'docker exec -u "$1" "$user" true')
        self.green('docker exec "$name" runuser -u root true')
        self.green('docker exec -u 1000 "$name" true')

    def test_known_and_inert_forms(self):
        self.green('# docker run --privileged was the old form')
        self.green('docker run --security-opt no-new-privileges --security-opt writable-cgroups=true img /lib/systemd/systemd')
        self.green('grep -q "^ReadOnlyPaths=" "$UNIT"')
        self.green(f'sparky_build_serve docker run --ulimit core=1 "${{SPARKY_PROV_ARGS[@]}}" img bash /tools/build-in-container.sh')

    # forms of the family that once passed without a word, one planted red per form
    def test_a_launch_that_may_ask_a_registry(self):
        for form in ('docker run img true', 'docker run --pull missing img true', 'docker run --pull=always img true', 'docker create --name x img',
                     'docker run --pull="${PULL:-missing}" img true', 'docker run img sh -c "echo --pull=never"', 'D=docker\n$D run img true'):
            self.assertEqual(self.kinds(form), ['pull'], form)
        self.red('pull', "run(['docker', 'run', '--rm', 'img'])", 'a/b.py')
        self.red('pull', "c = ['docker', 'run', '--rm']\nc += ['img', '--pull=never']", 'a/b.py')
        self.red('cannot-judge', 'docker run --pull="$1" img true')
        for form in ('docker run --pull=never img true', 'docker run --pull never img true', 'docker run "${SPARKY_PROV_ARGS[@]}" img true',
                     'p=(--pull=never)\ndocker run "${p[@]}" img true', 'docker run --pull="${PULL:-never}" img true', 'docker exec "$n" true'):
            self.assertEqual(self.kinds(form), [], form)
        self.assertEqual(self.kinds("run(['docker', 'run', '--pull=never', 'img'])", 'a/b.py'), [])
        self.assertEqual(self.kinds("run(['docker', 'run', *provenance_args(IMAGE), IMAGE])", 'a/b.py'), [])
        self.assertEqual(self.kinds("c = ['docker', 'run', '--rm']\nc += ['--pull=never', 'img']", 'a/b.py'), [])

    # The third round: the second reader's silent spellings, and docker pull and docker build, one planted red per form
    def test_a_program_or_a_verb_in_quotes_or_in_a_variable(self):
        for form in ('"docker" run img true', "'docker' run img true", 'docker "run" img true', "docker 'create' img", 'r=run\ndocker $r img true',
                     'r=run\ndocker "$r" img true', 'r=run\ndocker "${r}" img true', 'case $1 in a) v=run;; b) v=create;; esac\ndocker "$v" img true',
                     'case $1 in a)v=run;; b)v=create;; esac\ndocker $v img true', '/usr/bin/docker "run" img true', '"docker" "run" img true',
                     'sudo "docker" run img true', 'docker container "run" img true', 'docker -H "$H" "run" img true', '"docker" \\\n\t"run" --rm img true'):
            self.assertEqual(self.kinds(form), ['pull'], form)
            self.assertEqual(self.kinds(form.replace(' img', ' --pull=never img')), [], form)
        self.red('pull', "v = 'run'\nrun(['docker', v, 'img'])", 'a/b.py')
        self.red('root', f'docker "run" {OPEN} img true')
        self.red('host-mount', 'r=run; m=/proc\ndocker $r -v "$m:/h" img true')
        self.red('cannot-judge', '"docker" run "$@"')
        self.green('docker "run" --rm "$IMAGE" true')

    def test_docker_pull_and_docker_build(self):
        for form in ('docker pull img', 'docker image pull img', 'docker "pull" img', 'v=pull\ndocker $v img', 'docker pull --platform linux/amd64 "$IMAGE"', 'podman pull img',
                     'docker image inspect "$IMAGE" > /dev/null || docker pull "$IMAGE"', 'sudo docker pull img', 'c=(docker pull)\n"${c[@]}" img', 'echo "docker pull img" | sh',
                     'docker build .', 'docker build -t x "$HERE"', 'docker image build .', 'docker buildx build .', 'docker builder build .', 'DOCKER_BUILDKIT=1 exec docker build "$@"',
                     'docker "build" .', 'v=build\ndocker "$v" .', 'docker build --pull=false .', 'docker build - < Dockerfile'):
            self.assertEqual(self.kinds(form), ['pull'], form)
        self.red('pull', "run(['docker', 'pull', image])", 'a/b.py')
        self.red('pull', "run(['docker', 'build', '-t', 'x', d])", 'a/b.py')
        self.red('pull', "run('docker pull img', shell=True)", 'a/b.py')
        self.red('pull', "#!/usr/bin/env python3\nrun(['docker', 'pull', image])", 'tools/no-suffix')      # a Python file is known by its first line too
        for form in ('docker image inspect img', 'echo "docker pull img brings it"', 'docker image prune', 'docker images', 'docker builder prune', '# docker pull img'):
            self.assertEqual(self.kinds(form), [], form)
        self.assertEqual(self.kinds("print('run docker pull img yourself')", 'a/b.py'), [])

    def test_the_one_docker_build_checks_its_images_first(self):
        script = (Path(__file__).resolve().parents[3] / hostproc.BUILDER).read_text()
        self.assertEqual(self.kinds(script, hostproc.BUILDER), [])
        check = next(line for line in script.splitlines() if 'dockerfile-images.py" "$@"' in line)
        for broken in (script.replace(check, ''), script.replace(check, check + ' || true'), script.replace(check, '# ' + check), script.replace(check, '') + check + '\n'):
            self.assertEqual(self.kinds(broken, hostproc.BUILDER), ['pull'], broken[-300:])
        self.assertEqual(self.kinds(script, 'tools/another-build.sh'), ['pull'])

    def test_a_variable_is_not_the_image_because_of_its_name(self):
        for word in ('"$BASE_OPTS"', '$IMAGE_OPTS', '"${IMAGE_ARGS[@]}"', '$BASE_FLAGS', '"$IMAGE_EXTRA"'):
            self.red('cannot-judge', f'docker run {word} img true')
        self.red('cannot-judge', 'docker run "$more" img true')
        for word in ('"$IMAGE"', '"$BASE_IMAGE"', '"${IMAGE:?}"', '"$SPARKY_BUILD_IMAGE"', '$IMAGE_ID'):
            self.green(f'docker run --rm {word} true')

    def test_a_command_in_an_array_or_a_variable(self):
        self.red('host-namespace', 'cmd=(docker run)\ncmd+=(--pid)\ncmd+=(host img)\n"${cmd[@]}"')
        self.red('capability', 'cmd=(docker run)\nc=SYS_ADMIN\ncmd+=(--cap-add "$c" img)\n"${cmd[@]}"')
        self.red('root', f'cmd=(docker run {OPEN} img)\n"${{cmd[@]}}"')
        self.red('host-mount', 'r=/\ncmd=(sudo docker run -v "$r:/host" img)\nexec "${cmd[@]}"')
        self.red('host-namespace', 'cmd=(docker)\nm=host\n"${cmd[@]}" run --pid "$m" img')
        self.red('host-namespace', 'c="docker run"; m=host; c="$c --pid"; c="$c $m img"; eval "$c"')
        self.red('host-mount', 'D=docker; r=/proc\n$D run -v $r:/host img true')
        self.red('cannot-judge', 'cmd=(docker run)\ncmd+=("$@")\n"${cmd[@]}"')
        self.green('cmd=(docker run --rm)\ncmd+=("$IMAGE" true)\n"${cmd[@]}"')

    def test_the_first_line_says_what_a_script_is(self):
        # the word in a comment under the first line does not make a shell script Python, and its launches are still judged
        shell = '#!/bin/bash\n# python3-example, installed for the rows\ndocker run --pull=never '
        self.green(shell + f'{ME} img true')
        self.red('cannot-judge', shell + '"$more" img true')
        # an interpreter named late in a long first line is still the interpreter
        self.red('cannot-judge', "#!/usr/bin/env -S --unset=PYTHONPATH --unset=PYTHONSTARTUP --unset=HOME python3\nc = ['docker', 'run', '--device', name]", 'a/b')

    def test_python_builds_its_command(self):
        self.red('cannot-judge', "def f(more):\n    cmd = ['docker', 'run']\n    cmd += more\n    run(cmd)", 'a/b.py')
        self.red('cannot-judge', "def f(more):\n    cmd = ['docker', 'run']\n    cmd.extend(more)\n    run(cmd)", 'a/b.py')
        self.red('cannot-judge', "def f(more):\n    cmd = ['docker', 'run']\n    cmd.append(more)\n    cmd.append('img')\n    run(cmd)", 'a/b.py')
        self.red('host-namespace', "o = '--pid'\nrun(['docker', 'run', o, 'host', 'img'])", 'a/b.py')
        self.red('capability', "o = '--cap-add'\ncap = 'SYS_ADMIN'\nrun(['docker', 'run', o, cap, 'img'])", 'a/b.py')
        self.red('host-namespace', "cmd = ['docker', 'run']\ncmd.append('--pid=' + 'host')\nrun(cmd)", 'a/b.py')
        self.red('open-paths', "run(['docker', 'run', '--privi' + 'leged', 'img'])", 'a/b.py')
        self.red('cannot-judge', "import os\nmore = os.environ['X'].split()\nrun(['docker', 'run', *more, 'img'])", 'a/b.py')
        self.red('host-namespace', "run('docker run --pid=%s img' % 'host', shell=True)", 'a/b.py')
        self.red('host-mount', "s = '/proc'\nrun(['docker', 'run', '--mount', f'type=bind,src={s},dst=/h', 'img'])", 'a/b.py')
        self.green("def f(image, name):\n    cmd = ['docker', 'run', '--name', name]\n    cmd += ['-v', f'{name}:/work', image, 'true']\n    run(cmd)", 'a/b.py')

    def test_every_value_of_the_user(self):
        self.red('root', f'who=0\n[ -z "$1" ] || who=1000\ndocker run {OPEN} --user "$who" img true')
        self.red('root', f'who=1000\n[ -z "$1" ] || who=0\ndocker run {OPEN} --user "$who" img true')
        self.red('root', f'docker run {OPEN} --user "${{WHO:-0}}" img true')
        self.red('root', f'docker run {OPEN} --user 1000:0 img true')
        self.red('root', f'docker run {OPEN} --user 1000 --group-add 0 img true')
        self.red('root-exec', 'who=1000\n[ -z "$1" ] || who=root\ndocker exec -u "$who" "$name" true')
        self.green(f'who=1000\n[ -z "$1" ] || who=1001:1001\ndocker run {OPEN} --user "$who" img true')

    def test_the_starters_own_id_is_root_when_root_starts_it(self):
        for line in (f'docker run {ME} {OPEN} img true', f'docker run --user "$(id -u)" {OPEN} img true', f'docker run {ME} --cap-add SYS_ADMIN img true',
                     f'docker run {ME} {OPEN} img true\nsparky_never_root'):                 # a refusal after the launch is none
            self.red('cannot-judge', line)
        self.red('cannot-judge', f'# sparky_never_root\ndocker run {ME} {OPEN} img true')
        for refusal in ('sparky_never_root', '[ "$(id -u)" != 0 ] || { echo "not as root" >&2; exit 1; }'):
            self.green(f'{refusal}\ndocker run {ME} {OPEN} img true')

    def test_dockers_own_options_before_the_command(self):
        for own in ('-H unix:///x', '-H "$SOCKET"', '--context c', '--context "$CONTEXT"', '--host="$H" --log-level error', '--config $D', '$DOCKER_FLAGS'):
            self.red('host-namespace', f'm=host\ndocker {own} run --pid "$m" img true')
            self.red('capability', f'c=SYS_ADMIN\ndocker {own} run --cap-add $c img true')
            self.red('host-mount', f'r=/proc\ndocker {own} run -v $r:/h img true')
            self.red('cannot-judge', f'docker {own} run "$@"')
            self.red('pull', f'docker {own} run img true')

    def test_a_mount_source_in_any_spelling(self):
        for source in ('//proc', '/.', '/srv/../proc', '/proc/', '/./sys', '/run', '/run/', '/var/run', '/var/lib/docker', '/var/lib/docker/volumes', '/var/lib', '/var',
                       '/run/containerd/containerd.sock', '/run/podman/podman.sock', '//'):
            self.red('host-mount', f'docker run -v {source}:/h img true')
            self.red('host-mount', f'docker run --mount type=bind,src={source},dst=/h img true')
            self.red('host-mount', f'docker run --mount "type=bind,source={source},dst=/h" img true')
            self.red('host-mount', f"run(['docker', 'run', '-v', '{source}:/h', 'img'])", 'a/b.py')
            self.red('host-mount', f'services:\n  a:\n    volumes:\n      - {source}:/h', 'a/compose.yaml')
            self.red('host-mount', f'services:\n  a:\n    volumes:\n      - type: bind\n        source: {source}\n        target: /h', 'a/compose.yaml')
        self.red('host-mount', 'docker run --mount type=volume,dst=/h,volume-opt=type=none,volume-opt=o=bind,volume-opt=device=/ img true')
        self.red('host-mount', 'docker run --mount type=volume,dst=/h,volume-opt=type=none,volume-opt=o=bind,volume-opt=device=//proc img true')
        self.red('host-mount', 'docker run --mount type=volume,dst=/h,volume-opt=type=proc,volume-opt=device=proc img true')
        self.red('host-mount', 'docker volume create -o type=none -o o=bind -o device=/ hostroot')
        self.red('host-mount', 'docker volume create --opt type=proc --opt device=proc p')
        self.green('docker run -v /run/user/1000/pipewire-0:/s -v /srv/a/../b:/h -v /var/tmp/x:/x --mount type=volume,dst=/w,volume-opt=type=tmpfs,volume-opt=device=tmpfs img true')

    def test_the_kernels_memory_and_every_device(self):
        for device in ('/dev/mem', '/dev/kmem', '/dev/port', '/dev/sg0', '/dev', '/dev/'):
            self.red('host-device', f'docker run --device {device} img true')
            self.red('host-device', f'docker run --device={device}:/dev/x img true')
        self.red('host-device', 'docker run --device-cgroup-rule "b *:* rwm" img true')
        self.red('host-device', "run(['docker', 'run', '--device-cgroup-rule=c 1:1 rwm', 'img'])", 'a/b.py')
        self.red('host-device', 'services:\n  a:\n    device_cgroup_rules:\n      - "c 1:1 rwm"', 'a/compose.yaml')
        self.red('host-device', 'services:\n  a:\n    devices:\n      - /dev/sda:/dev/sda', 'a/compose.yaml')

    def test_kernel_settings_by_option(self):
        self.red('sysctl', 'docker run --sysctl kernel.core_pattern=x img true')
        self.red('sysctl', 'docker run --sysctl=net.ipv4.ip_forward=1 img true')
        self.red('sysctl', "run(['docker', 'run', '--sysctl', 'kernel.core_pattern=x', 'img'])", 'a/b.py')
        self.red('sysctl', 'services:\n  a:\n    sysctls:\n      - kernel.core_pattern=x', 'a/compose.yaml')

    def test_privileged_in_every_yaml_word(self):
        for word in ('true', 'yes', 'on', 'True', 'YES', '"true"', 'y'):
            self.red('open-paths', f'services:\n  a:\n    privileged: {word}', 'a/compose.yaml')
        self.green('services:\n  a:\n    privileged: no', 'a/compose.yaml')

    def test_nsenter(self):
        self.red('host-namespace', 'docker run --rm --pull=never img true\nsudo nsenter -t 1 -a sysctl -w kernel.core_pattern=core')
        self.red('host-namespace', 'nsenter -t "$(docker inspect -f {{.State.Pid}} c)" -m -p true')
        self.red('host-namespace', "run(['nsenter', '-t', '1', '-m'])", 'a/b.py')
        self.green('echo "no program enters another namespace"')

    def test_every_exception_has_a_reason(self):
        for reason in hostproc.EXCEPTIONS.values():
            self.assertGreater(len(reason.split()), 5)


if __name__ == '__main__':
    unittest.main()
