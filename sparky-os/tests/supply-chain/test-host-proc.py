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


class HostProc(unittest.TestCase):
    def kinds(self, text, rel='sparky-os/packages/x/build.sh'):
        return sorted({kind for _, kind, _ in hostproc.findings(rel, text)})

    def red(self, kind, text, rel='sparky-os/packages/x/build.sh'):
        self.assertIn(kind, self.kinds(text, rel), text)

    def green(self, text, rel='sparky-os/packages/x/build.sh'):
        self.assertEqual(self.kinds(text, rel), [], text)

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
        self.green(f'docker run {ME} {OPEN} img bash -c true')
        self.green(f'docker run {OPEN} --user 1000:1000 img bash -c true')
        self.red('root', f'docker run {OPEN} img bash -c true')
        self.red('root', f'docker run --user 0:0 {OPEN} img bash -c true')
        self.red('root', f'docker run --user root {OPEN} img bash -c true')
        self.red('root', f'docker run {ME} --user 0 {OPEN} img bash -c true')         # the last one counts
        self.red('root', f'docker run --user "$who" {OPEN} img bash -c true')          # cannot be read here
        self.red('root', f"docker run {OPEN} img bash -c 'runuser --user 1000 x'")     # a user inside is not the container's
        self.red('root', f'open=({OPEN})\ndocker run "${{open[@]}}" img bash -c true')
        self.green(f'open=({OPEN} {ME})\ndocker run "${{open[@]}}" img bash -c true')
        self.red('root', f'start {OPEN} img')
        self.red('root', 'SPARKY_OPEN_ARGS+=(--user 0)')

    def test_capability(self):
        self.red('capability', 'docker run --cap-add SYS_ADMIN img true')
        self.red('capability', 'docker run --cap-add=CAP_SYS_ADMIN img true')
        self.red('capability', 'docker run --cap-add ALL img true')
        self.red('capability', 'more+=(--cap-add SYS_ADMIN)\ndocker run "${more[@]}" img true')
        self.red('capability', "c = ['docker', 'run', '--cap-add', 'SYS_ADMIN', image]", 'a/b.py')
        self.green(f'docker run {ME} --cap-add SYS_ADMIN img true')
        self.green('docker run --cap-add SYS_NICE --cap-drop ALL img true')

    def test_the_hosts_own_proc(self):
        self.red('host-mount', 'docker run -v /proc:/host/proc img true')
        self.red('host-mount', 'docker run --mount type=bind,src=/proc/sys,dst=/x img true')
        self.red('host-mount', 'docker run -v "/sys:/sys" img true')
        self.green('docker run -v /srv/sysroot:/proc-notes img true')

    # the second reader's plants (row 1358, F6) and their neighbours, one per form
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
        self.red('cannot-judge', "o = 'system' + 'paths=unconfined'\nc = ['docker', 'run']\nc += ['--security-opt', o]", 'a/b.py')
        self.red('cannot-judge', "o = 'system' + 'paths=unconfined'\nc = ['docker', 'run']\nc += ['--security-opt',\n      o]", 'a/b.py')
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

    def test_every_exception_has_a_reason(self):
        for reason in hostproc.EXCEPTIONS.values():
            self.assertGreater(len(reason.split()), 5)


if __name__ == '__main__':
    unittest.main()
