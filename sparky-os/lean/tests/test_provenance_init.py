# SPDX-License-Identifier: MIT
"""A build script that never called sparky_provenance_init is a stated failure, never a silent "NOT complete" (ORDER 412)."""
from contextlib import redirect_stderr
from pathlib import Path
import io
import json
import os
import subprocess
import sys
from tempfile import TemporaryDirectory
from unittest import TestCase, mock

from lean import buildrecord, release
from lean.tests.test_buildrecord import HOST, make_deb

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'release'))
import supply_chain
import provenance_args

FACTS = ('recipeCommit', 'builderImage', 'invocationId', 'startedOn')


class NeverCalled(TestCase):
    def test_no_host_fact_at_all_stops_and_names_the_call(self):
        with TemporaryDirectory() as d:
            deb = make_deb(d)
            with self.assertRaises(buildrecord.Incomplete) as ctx:
                buildrecord.record([deb], environ={})
            message = str(ctx.exception)
            for part in ('sparky_provenance_init', 'build-provenance.sh', 'SPARKY_PROV_ARGS', 'SPARKY_PROVENANCE_OPTOUT'):
                self.assertIn(part, message)
            self.assertEqual(list(Path(d).glob('*.sparky-build.json')), [])      # no record is written

    def test_the_gate_exits_1_with_the_message(self):
        with TemporaryDirectory() as d:
            deb = make_deb(d)
            err = io.StringIO()
            with mock.patch.object(release, 'check_debs'), mock.patch.dict('os.environ', clear=True), \
                    mock.patch.object(sys, 'argv', ['release', 'check-debs', str(deb)]), \
                    redirect_stderr(err), self.assertRaises(SystemExit) as ctx:
                release.main()
            self.assertEqual(ctx.exception.code, 1)
            self.assertIn('release blocked', err.getvalue())
            self.assertIn('sparky_provenance_init', err.getvalue())
            self.assertEqual(list(Path(d).glob('*.sparky-build.json')), [])

    def test_the_init_call_makes_it_complete(self):
        with TemporaryDirectory() as d:
            (Path(d) / 'demo_1.0-1+lc1_amd64.buildinfo').write_text('Format: 1.0\n')
            (path,) = buildrecord.record([make_deb(d)], environ=HOST)
            obj = json.loads(path.read_text())
            self.assertEqual(obj['unrecorded'], [])
            self.assertNotIn('provenanceOptOut', obj)

    def test_the_source_date_and_its_basis_are_in_the_record(self):
        # ORDER 421b: the record says which recipe date the source used, so a reader can make the source again
        with TemporaryDirectory() as d:
            (Path(d) / 'demo_1.0-1+lc1_amd64.buildinfo').write_text('Format: 1.0\n')
            environ = dict(HOST, SOURCE_DATE_EPOCH='1793974631', SPARKY_SOURCE_DATE_BASIS='the last commit touching packages/demo')
            (path,) = buildrecord.record([make_deb(d)], environ=environ)
            obj = json.loads(path.read_text())
            self.assertEqual(obj['sourceDateEpoch'], 1793974631)
            self.assertEqual(obj['sourceDateBasis'], 'the last commit touching packages/demo')
            self.assertEqual(supply_chain.read_build_record(path)['sourceDateEpoch'], 1793974631)
        with TemporaryDirectory() as d:
            (path,) = buildrecord.record([make_deb(d)], environ=dict(HOST))
            self.assertNotIn('sourceDateEpoch', json.loads(path.read_text()))

    def test_one_fact_alone_is_the_init_path_not_the_missing_call(self):
        with TemporaryDirectory() as d:
            (path,) = buildrecord.record([make_deb(d)], environ={'SPARKY_BUILD_STARTED': HOST['SPARKY_BUILD_STARTED']})
            self.assertIn('recipeCommit', json.loads(path.read_text())['unrecorded'])


class OptOut(TestCase):
    def test_the_reason_is_in_the_record_and_the_gaps_stay_listed(self):
        with TemporaryDirectory() as d:
            (path,) = buildrecord.record([make_deb(d)], environ={'SPARKY_PROVENANCE_OPTOUT': 'built inside a VM, no docker image'})
            obj = json.loads(path.read_text())
            self.assertEqual(obj['provenanceOptOut'], 'built inside a VM, no docker image')
            for fact in FACTS:
                self.assertIn(fact, obj['unrecorded'])
            self.assertEqual(supply_chain.read_build_record(path)['provenanceOptOut'], obj['provenanceOptOut'])

    def test_an_empty_reason_stops(self):
        with TemporaryDirectory() as d:
            deb = make_deb(d)
            for reason in ('', '   '):
                with self.assertRaisesRegex(buildrecord.Incomplete, 'empty'):
                    buildrecord.record([deb], environ={'SPARKY_PROVENANCE_OPTOUT': reason})

    def test_opt_out_beside_the_init_call_stops(self):
        with TemporaryDirectory() as d:
            with self.assertRaisesRegex(buildrecord.Incomplete, 'also called'):
                buildrecord.record([make_deb(d)], environ=dict(HOST, SPARKY_PROVENANCE_OPTOUT='x'))

    def test_required_still_stops_an_opt_out(self):
        with TemporaryDirectory() as d:
            with self.assertRaisesRegex(buildrecord.Incomplete, 'provenance required'):
                buildrecord.record([make_deb(d)], environ={'SPARKY_PROVENANCE_OPTOUT': 'x', 'SPARKY_PROVENANCE_REQUIRED': '1'})


class PythonDrivers(TestCase):
    """release/provenance_args.py hands the shell function's arguments to the Python build drivers."""
    def run_helper(self, body):
        with TemporaryDirectory() as d:
            stub = Path(d) / 'stub.sh'
            stub.write_text(body)
            with mock.patch.object(provenance_args, 'SCRIPT', stub):
                return provenance_args.provenance_args('img:1')

    def test_arguments_come_back_as_docker_run_words(self):
        words = self.run_helper('sparky_provenance_init() { SPARKY_PROV_ARGS=(-e "A=1 2" -e B=3 "$1"); }\n')
        self.assertEqual(words, ['-e', 'A=1 2', '-e', 'B=3', 'img:1'])

    def test_a_stopped_init_stops_the_driver(self):
        with self.assertRaisesRegex(SystemExit, 'stopped'):
            self.run_helper('sparky_provenance_init() { return 1; }\n')


class DeclaresTheContainer(TestCase):
    """ORDER 1358: every launcher that takes the shared arguments tells the programs inside that this is a container."""
    def test_the_real_init_passes_container_docker(self):
        with TemporaryDirectory() as d:
            stub = Path(d) / 'docker'                                # Docker away: the image's id is then "unrecorded"
            stub.write_text('#!/bin/sh\nexit 1\n')
            stub.chmod(0o755)
            environ = dict(os.environ, PATH=f'{d}:{os.environ["PATH"]}', SOURCE_DATE_EPOCH='1793974631')
            environ.pop('SPARKY_PROVENANCE_REQUIRED', None)
            with mock.patch.dict('os.environ', environ, clear=True):
                words = provenance_args.provenance_args('img:1', d)
        self.assertIn(('-e', 'container=docker'), list(zip(words, words[1:])))
        self.assertIn('--pull=never', words)


class TheImageIsHere(TestCase):
    """Row 1367: an image that is not on this machine stops the build before any docker run could ask a registry for it."""
    def init(self, body, **environ):
        with TemporaryDirectory() as d:
            stub = Path(d) / 'docker'
            stub.write_text('#!/bin/sh\n' + body)
            stub.chmod(0o755)
            return subprocess.run(['bash', '-c', '. "$1"; sparky_provenance_init img:1 "$2" && echo "${#SPARKY_PROV_ARGS[@]} words"', '-', provenance_args.SCRIPT, d],
                                  env=dict(os.environ, PATH=f'{d}:{os.environ["PATH"]}', SOURCE_DATE_EPOCH='1793974631', SPARKY_PROVENANCE_REQUIRED='', **environ),
                                  capture_output=True, text=True)

    def test_a_missing_image_stops_and_is_named(self):
        done = self.init('echo "Error response from daemon: No such image: img:1" >&2; exit 1\n')
        self.assertEqual((done.returncode, done.stdout), (1, ''), done.stderr)
        self.assertRegex(done.stderr, 'img:1.*not on this machine')
        self.assertIn('"docker pull img:1" yourself at a terminal', done.stderr)      # what a person does for a public image

    def test_docker_away_is_still_a_fact_not_recorded(self):
        done = self.init('echo "Cannot connect to the Docker daemon" >&2; exit 1\n')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertRegex(done.stderr, 'NOT recorded: .*img:1.*Cannot connect')

    def test_an_image_that_is_here_goes_on(self):
        done = self.init(f'echo sha256:{"a" * 64}\n')
        self.assertEqual((done.returncode, done.stderr), (0, ''))


# Docker as sparky_build_user_run meets it: the step's container runs for $LASTS seconds and ends with 7; what Docker reports of a
# running container is what the real one reports (ExitCode 0). FAIL names the command that gets no answer, TIMES how often.
# BLOCK makes the answer impossible to write from the step's start on, as a full TMPDIR does; KEPT is what an earlier build left.
DOCKER = r"""#!/bin/bash
d=$(dirname "$0"); all="$*"
echo "$all" >> $d/log
if [ -n "$FAIL" ] && [[ $all =~ $FAIL ]] && [ "$(cat $d/failed 2>/dev/null | wc -l)" -lt "${TIMES:-1}" ]; then
	echo x >> $d/failed; [ -n "$EMPTY" ] && exit 0
	echo 'Cannot connect to the Docker daemon' >&2; exit 1
fi
root=$(printf 'a%.0s' {1..64}) status=exited running=false code=7
if [ -e $d/started ] && [ $(($(date +%s%N) - $(cat $d/started))) -lt $((${LASTS:-1} * 1000000000)) ]; then status=running running=true code=0; fi
case $1 in
ps) if [[ $all == *label=sparky.build.recipe=* ]]; then [ -z "$KEPT" ] || echo "$KEPT"; else [[ $all == *label=sparky.build.* ]] || [ -e $d/gone ] || echo $root; fi ;;
create) echo user ;;
start) date +%s%N > $d/started; [ -z "$BLOCK" ] || mkdir "$(echo $d/sparky-build-user.*/answer)/abcdefgh.status" ;;
wait) while [ $(($(date +%s%N) - $(cat $d/started))) -lt $((${LASTS:-1} * 1000000000)) ]; do sleep 0.1; done; echo 7 ;;
diff) [ -z "$DIFF" ] || printf "$DIFF" ;;
inspect)
	[ "${@: -1}" = user ] || status=running running=true code=0
	case $3 in
	*NanoCpus*) sed 's/{{.Name}}/\/recipe/; s/{{.HostConfig.NanoCpus}}/4000000000/; s/{{.HostConfig.Memory}}/0/; s/{{.HostConfig.ShmSize}}/67108864/; s/{{.HostConfig.CpusetCpus}}/0-3/' <<< "$3" ;;
	*HostConfig*) echo '{"Tmpfs":null}' ;;
	*) sed "s/{{.State.Running}}/$running/; s/{{.State.Status}}/$status/; s/{{.State.ExitCode}}/$code/" <<< "$3" ;;
	esac ;;
esac
"""


class TheBuildUsersContainer(TestCase):
    """ORDER 1358: what sparky_build_serve starts for a request from the recipe's container, read from its docker commands."""
    def serve(self, request, **knobs):
        with TemporaryDirectory() as d:
            stub, log = Path(d) / 'docker', Path(d) / 'log'
            stub.write_text(DOCKER)
            stub.chmod(0o755)
            script = Path(provenance_args.SCRIPT)
            recipe = (f'echo "{request}" > "$0/ask/requests"; for ((i = 0; i < ${{TURNS:-150}}; i++)); do [ -e "$0/answer/abcdefgh" ] && break; sleep 0.1; done; '
                      'cat "$0/answer/abcdefgh"; cat "$0/answer/abcdefgh.said" >&2; touch "$TMPDIR/gone"; exit 3')
            done = subprocess.run(['bash', '-c', f'. {script}; SPARKY_PROV_ARGS=(); sparky_build_user_init; '
                                   'sparky_build_serve bash -c "$1" "$SPARKY_BUILD_USER_DIR"; s=$?; [ ! -e "$SPARKY_BUILD_USER_DIR" ] || echo left; exit $s', '-', recipe],
                                  env=dict(os.environ, PATH=f'{d}:{os.environ["PATH"]}', TMPDIR=d, **knobs), capture_output=True, text=True, timeout=60)
            return done, log.read_text() if log.exists() else ''

    def test_one_failed_question_while_the_step_runs_is_not_its_end(self):
        """The second reader's F1: one failed `docker inspect` ended the wait, and ExitCode of a running container reads 0."""
        done, _ = self.serve('abcdefgh 1000 1000', LASTS='3', FAIL='^inspect .*State.* user$')
        self.assertEqual(done.stdout, '7\n', done.stderr)

    def test_a_question_docker_does_not_answer_is_125_and_said(self):
        """Point by point: what sparky_build_step asks Docker, refused once or answered with nothing. Never 0, never silent."""
        for question, words in (('^commit', 'could not be committed'), ('^inspect .*NanoCpus', 'limits and mounts'), ('^inspect .*json', 'limits and mounts'),
                                ('^create', 'could not be created'), ('^start', 'could not be started'), ('^ps -q --no-trunc --filter label', 'container that asks could not be read')):
            for empty in ('', '1'):
                if empty and question in ('^commit', '^start'):      # these two answer with their status alone
                    continue
                done, _ = self.serve('abcdefgh 1000 1000', FAIL=question, EMPTY=empty)
                self.assertEqual((done.stdout, done.returncode), ('125\n', 3), question + done.stderr)
                self.assertIn(words, done.stderr, question)

    def test_the_end_of_the_step(self):
        # docker wait lost Docker: the end is read from a container that has exited, and only from one
        for lasts, status in (('0', '7\n'), ('4', '125\n')):
            for empty in ('', '1'):
                done, log = self.serve('abcdefgh 1000 1000', LASTS=lasts, FAIL='^wait', EMPTY=empty)
                self.assertEqual(done.stdout, status, done.stderr)
                self.assertEqual('counts as failed' in done.stderr, status != '7\n', done.stderr)
                self.assertEqual('kill user' in log, status != '7\n', log)
        done, _ = self.serve('abcdefgh 1000 1000', LASTS='3', FAIL='^(wait|inspect .*State)', TIMES='9')
        self.assertEqual(done.stdout, '125\n', done.stderr)
        # and what it wrote is still named (row 1367)
        done, _ = self.serve('abcdefgh 1000 1000', LASTS='3', FAIL='^(wait|inspect .*State)', TIMES='9', DIFF='A /opt/result.deb\n')
        self.assertIn('A /opt/result.deb', done.stderr)
        # the question whether the asking container lives, unanswered, does not stop the step
        done, log = self.serve('abcdefgh 1000 1000', LASTS='3', FAIL='^ps -q --no-trunc --filter id', TIMES='9')
        self.assertEqual((done.stdout, 'kill' in log), ('7\n', False), done.stderr)

    def test_an_answer_that_cannot_be_written_stops_the_build(self):
        """Row 1367, the second reader's F4: with TMPDIR full, the recipe waited for ever for a status that nobody could write."""
        done, log = self.serve('abcdefgh 1000 1000', BLOCK='1', TURNS='100')
        self.assertEqual((done.stdout, done.returncode), ('', 125), done.stderr)
        self.assertRegex(done.stderr, 'answer.*could not be written')
        self.assertIn('rm -f -v ', log)

    def test_a_finished_builds_own_container_is_named_and_left(self):
        for state, words in (('exited', 'left its container recipe-1'), ('running', 'removing its container recipe-1')):
            done, log = self.serve('abcdefgh 1000 1000', KEPT=f'cafe|other-boot/x/1/1||{state}|recipe-1')
            self.assertIn(words, done.stderr)
            self.assertEqual('rm -f -v cafe' in log, state == 'running', log)
            self.assertEqual(done.stdout, '7\n', done.stderr)

    def test_what_could_not_be_removed_is_said_and_the_status_stands(self):
        for question, words in (('^rm user', 'could not be removed yet (docker rm)'), ('^image rm', 'could not be removed yet (docker image rm)'), ('^diff', 'docker diff')):
            done, _ = self.serve('abcdefgh 1000 1000', FAIL=question)
            self.assertEqual(done.stdout, '7\n', done.stderr)
            self.assertIn(words, done.stderr)

    def test_what_the_step_left_outside_the_mounts_is_named(self):
        done, _ = self.serve('abcdefgh 1000 1000', DIFF='C /tmp\nA /tmp/kept\nA /tmp/kept/notes.txt\nC /home\nC /home/builder\nA /home/builder/.cache\nC /var\nC /var/tmp\nC /run\nA /run/x\nC /etc\nC /etc/hosts\n')
        named = [line for line in done.stderr.splitlines() if line[:2] in ('A ', 'C ', 'D ')]
        self.assertEqual(named, ['A /home/builder/.cache', 'A /run/x', 'A /tmp/kept/notes.txt', 'C /etc/hosts'], done.stderr)
        done, _ = self.serve('abcdefgh 1000 1000', DIFF='C /tmp\nC /var\nC /var/tmp\nC /usr\nC /usr/sbin\nA /usr/sbin/docker-init\n')
        self.assertNotIn('written outside', done.stderr)
        done, _ = self.serve('abcdefgh 1000 1000', DIFF=''.join(f'A /srv/{i}\n' for i in range(25)))
        self.assertIn('and 5 more', done.stderr)

    def test_the_build_user_gets_the_open_paths_and_nothing_else(self):
        done, log = self.serve('abcdefgh 1000 1000')
        self.assertEqual((done.stdout, done.returncode, done.stderr.count('sparky_build_serve')), ('7\n', 3, 0), done.stderr)     # the command's status, then the recipe's own
        (create,) = [line for line in log.splitlines() if line.startswith('create ')]
        for words in ('--user 1000:1000', '--cap-drop ALL', '--security-opt no-new-privileges', '--security-opt systempaths=unconfined',
                      '--volumes-from ' + 'a' * 64, '--cpus 4.000000000', '--cpuset-cpus 0-3', '--ulimit core=1', '--init', '--pull=never'):
            self.assertIn(words, create)
        self.assertIn('image rm ', log)

    def test_root_and_unknown_shapes_are_refused(self):
        for request in ('abcdefgh 0 0', 'abcdefgh 1000 0', 'abcdefgh 0 1000', '../../etc 1000 1000', 'abcdefgh 1000 1000 --privileged', 'abcdefgh 01 1'):
            done, log = self.serve(request, TURNS='15')
            self.assertNotRegex(log, 'commit|create|start', request)
            self.assertEqual(done.returncode, 3, request)
            self.assertIn('refused', done.stderr)
