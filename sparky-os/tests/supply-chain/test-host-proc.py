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
        self.red('open-paths', f'docker run --ulimit core=1 \\\n\t{THREE} \\\n\t"${{SPARKY_PROV_ARGS[@]}}" img bash -c "apt-get install x"')
        self.red('open-paths', f'docker run {ME} {THREE} img true')      # also for an ordinary user: the array is the one form

    def test_any_quoting(self):
        for form in ("--security-opt 'systempaths=unconfined'", '--security-opt="systempaths=unconfined"', '--security-opt system"paths"=unconfined',
                     "--security-opt system''paths=unconfined", '--security-opt system\\paths=unconfined', '--security-opt SystemPaths=unconfined'):
            self.red('open-paths', f'docker run {form} img true')

    def test_in_a_variable(self):
        self.red('open-paths', 'gate=(--security-opt systempaths=unconfined)\ndocker run "${gate[@]}" img true')
        self.red('open-paths', 'opt=systempaths=unconfined\ndocker run --security-opt $opt img true')
        self.red('unknown', 'docker run --security-opt "$opt" img true')
        self.red('unknown', 'docker run --security-opt ${a}paths=unconfined img true')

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
        self.red('unknown', "c = ['docker', 'run', '--security-opt', option, image]", 'a/b.py')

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
