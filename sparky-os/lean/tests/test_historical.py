"""A moving signed archive cannot excuse a candidate regression or an unverifiable baseline."""
import json
from pathlib import Path
import subprocess

import pytest

from lean import archive, historical, linkcheck, package, release
from lean.tests.archive_fixtures import deb, signed_archive


def fixture(tmp_path, broken_old=False, late=False):
    old_ext = deb(tmp_path / 'ext1', 'external-framework', '1', depends='edition-icons (>= 1)')
    new_ext = deb(tmp_path / 'ext2', 'external-framework', '2', depends='edition-icons (>= 2)')
    def keep(version):
        def transform(text):
            return '\n\n'.join(p for p in text.split('\n\n') if not p.startswith('Package: external-framework\n')
                               or f'\nVersion: {version}\n' in '\n'+p+'\n')
        return transform
    old = signed_archive(tmp_path / 'archive', additional=[old_ext, new_ext],
                         transform=keep('2' if broken_old else '1'),
                         variants=[('current', keep('2'), 'Wed, 28 Oct 2026 00:00:00 UTC'),
                                   ('later', keep('1'), 'Fri, 30 Oct 2026 00:00:00 UTC')])
    current = old.parent / 'current/archive.json'
    before = deb(tmp_path / 'before', 'edition-app', '1', depends='external-framework')
    after = deb(tmp_path / 'after', 'edition-app', '2', depends='external-framework')
    icons1 = deb(tmp_path / 'icons1', 'edition-icons', '1')
    icons2 = deb(tmp_path / 'icons2', 'edition-icons', '2')
    return current, old.parent/'later/archive.json' if late else old, before, after, icons1, icons2


def test_current_red_dated_green_and_cli_counts(tmp_path, capsys):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    args = dict(archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                previous_siblings=[before, icons1])
    with pytest.raises(package.Invalid, match='previous edition dependency qualification failed'):
        release.check_link([after], **args)
    release.check_link([after], **args, previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z')
    output = capsys.readouterr().out
    assert 'predecessor view=dated' in output
    assert 'dated predecessor baselines: 1 of 1' in output
    evidence = list((tmp_path/'scratch').glob('link-*/predecessor-views.json'))
    assert evidence
    rows = json.loads(evidence[0].read_text())
    assert rows['dated'][0]['date'] == '2026-10-26T00:00:00+00:00'
    assert rows['dated'][0]['Packages_sha256'] != rows['candidate'][0]['Packages_sha256']


@pytest.mark.parametrize('broken_old,late,expected', [(True,False,'previous edition dependency qualification failed'),
                                                    (False,True,'later than predecessor publication')])
def test_invalid_baseline_stays_red(tmp_path, broken_old, late, expected):
    current, old, before, after, icons1, icons2 = fixture(tmp_path, broken_old, late)
    with pytest.raises(package.Invalid, match=expected):
        release.check_link([after], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                           previous_siblings=[before, icons1], previous_archive_config=old,
                           previous_published_at='2026-10-27T00:00:00Z')


def test_dated_mode_does_not_admit_candidate_in_previous_snapshot(tmp_path):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    with pytest.raises(package.Invalid, match='candidate packages in previous edition snapshot'):
        release.check_link([after, icons2], archive_config=current, scratch=tmp_path/'scratch',
                           previous_siblings=[before, icons2], previous_archive_config=old,
                           previous_published_at='2026-10-27T00:00:00Z')


def test_candidate_owned_solver_failure_is_not_eligible(tmp_path):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    external_successor = deb(tmp_path/'ext3', 'external-framework', '3', depends='edition-icons (>= 2)')
    with pytest.raises(package.Invalid, match='not exclusively outside the candidate set'):
        release.check_link([after, external_successor], archive_config=current, scratch=tmp_path/'scratch',
                           siblings=[icons2], previous_siblings=[before, icons1], previous_archive_config=old,
                           previous_published_at='2026-10-27T00:00:00Z')


def test_candidate_owned_exact_pin_on_a_moved_outside_package_takes_the_dated_view(tmp_path, capsys):
    """Round r1127a: the published AAC codec pins Debian's libspa-0.2-bluetooth (= 1.6.9-2), Debian moved
    to 1.6.11-2, and the codec's successor is in the candidate set. The owner's name is a candidate's; the cause
    is the outside archive alone, so the publication view decides whether the predecessor is a baseline."""
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    pinned1 = deb(tmp_path/'pin1', 'edition-codec', '1', depends='external-framework (= 1)')
    pinned2 = deb(tmp_path/'pin2', 'edition-codec', '2', depends='external-framework (= 2)')
    release.check_link([pinned2], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                       previous_siblings=[pinned1, icons1], previous_archive_config=old,
                       previous_published_at='2026-10-27T00:00:00Z')
    output = capsys.readouterr().out
    assert 'predecessor view=dated' in output
    assert 'dated predecessor baselines: 1 of 1' in output
    record = json.loads(list((tmp_path/'scratch').glob('link-*/**/dated-predecessor-eligibility.json'))[0].read_text())
    moved = record['failure_in_candidate_view'][0]['moved_outside_relations']
    assert moved == [{'name': 'external-framework', 'relation': '= 1', 'candidate_view': ['2'], 'publication_view': ['1']}]


def test_candidate_owned_exact_pin_neither_view_meets_is_never_a_dated_baseline(tmp_path, capsys):
    """A pin the view of the previous round's publication never met gives no baseline: the predecessor could not be installed at that publication or now."""
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    pinned1 = deb(tmp_path/'pin1', 'edition-codec', '1', depends='external-framework (= 9)')
    pinned2 = deb(tmp_path/'pin2', 'edition-codec', '2', depends='external-framework (= 2)')
    release.check_link([pinned2], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                       previous_siblings=[pinned1, icons1], previous_archive_config=old,
                       previous_published_at='2026-10-27T00:00:00Z', collect_predecessor_stops=True)
    output = capsys.readouterr().out
    assert 'predecessor view=uninstallable-at-publication' in output
    assert 'dated predecessor baselines: 0 of 1' in output
    row = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())[0]['missing_relations'][0]
    assert (row['name'], row['relation']) == ('external-framework', '= 9')
    assert row['offered_versions'] == {'candidate-archives': ['2'], 'dated-archives': ['1']}


def test_candidate_owned_pin_on_a_name_the_edition_carries_stays_red(tmp_path):
    """The moved package is one the round itself supplies: that is not an outside cause."""
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    pinned1 = deb(tmp_path/'pin1', 'edition-codec', '1', depends='external-framework (= 1)')
    pinned2 = deb(tmp_path/'pin2', 'edition-codec', '2', depends='external-framework (= 3)')
    own = deb(tmp_path/'ext3', 'external-framework', '3', depends='edition-icons (>= 2)')
    with pytest.raises(package.Invalid, match='not exclusively outside the candidate set'):
        release.check_link([pinned2, own], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                           previous_siblings=[pinned1, icons1], previous_archive_config=old,
                           previous_published_at='2026-10-27T00:00:00Z')


def virtual_abi_fixture(tmp_path, before="Provides: engine-private-abi (= 6.11)\n", now="Provides: engine-private-abi (= 6.140)\n"):
    """An outside engine whose private ABI is a versioned virtual name, moved between publication and the candidate view."""
    engine1 = deb(tmp_path/'engine1', 'external-engine', '1', extra=before)
    engine2 = deb(tmp_path/'engine2', 'external-engine', '2', extra=now)
    def keep(version):
        def transform(text):
            return '\n\n'.join(p for p in text.split('\n\n') if not p.startswith('Package: external-engine\n')
                               or f'\nVersion: {version}\n' in '\n'+p+'\n')
        return transform
    old = signed_archive(tmp_path/'archive', additional=[engine1, engine2], transform=keep('1'),
                         variants=[('current', keep('2'), 'Wed, 28 Oct 2026 00:00:00 UTC')])
    map1 = deb(tmp_path/'map1', 'edition-map', '1', depends='external-engine, engine-private-abi (= 6.11)')
    map2 = deb(tmp_path/'map2', 'edition-map', '2', depends='external-engine, engine-private-abi (= 6.140)')
    return old.parent/'current/archive.json', old, map1, map2


def test_candidate_owned_pin_on_a_moved_versioned_virtual_takes_the_dated_view(tmp_path, capsys):
    """The published marble-maps pins qt6-webengine-private-abi (= 6.11.2), which no package is named;
    Debian's Qt WebEngine provides it, at 6.11.2 when marble-maps was published and at 6.140.0 now."""
    current, old, map1, map2 = virtual_abi_fixture(tmp_path)
    release.check_link([map2], archive_config=current, scratch=tmp_path/'scratch', previous_siblings=[map1],
                       previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z')
    output = capsys.readouterr().out
    assert 'predecessor view=dated' in output
    assert 'dated predecessor baselines: 1 of 1' in output
    record = json.loads(list((tmp_path/'scratch').glob('link-*/**/dated-predecessor-eligibility.json'))[0].read_text())
    moved = record['failure_in_candidate_view'][0]['moved_outside_relations']
    assert moved == [{'name': 'engine-private-abi', 'relation': '= 6.11', 'candidate_view': ['6.140'], 'publication_view': ['6.11']}]


@pytest.mark.parametrize('before,then', [('Provides: engine-private-abi (= 6.10)\n', ['6.10']),
                                         ('Provides: engine-private-abi\n', []),
                                         ('Provides: engine-private-abi (= 6.140)\n', ['6.140'])])
def test_candidate_owned_pin_on_a_virtual_neither_view_provides_has_no_baseline(tmp_path, capsys, before, then):
    """A provided version other than the pin's, and a provide with no version, never met a versioned relation (Policy 7.5).

    Round r1229a met the third form: the published marble-maps pins qt6-webengine-private-abi (= 6.140.0), and Debian's
    Qt WebEngine provided 6.140.1 both when the previous round was published and in the candidate view."""
    current, old, map1, map2 = virtual_abi_fixture(tmp_path, before=before)
    release.check_link([map2], archive_config=current, scratch=tmp_path/'scratch', previous_siblings=[map1],
                       previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z',
                       collect_predecessor_stops=True)
    output = capsys.readouterr().out
    assert 'predecessor view=uninstallable-at-publication' in output
    assert 'dated predecessor baselines: 0 of 1' in output
    assert f'missing engine-private-abi (= 6.11); offered when the previous round was published {then}, now [\'6.140\']' in output
    row = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())[0]['missing_relations'][0]
    assert (row['name'], row['relation']) == ('engine-private-abi', '= 6.11')
    assert row['offered_versions'] == {'candidate-archives': ['6.140'], 'dated-archives': then}
    assert [p['identity'][0] for p in row['providers']['dated-archives']] == ['external-engine']


def test_candidate_owned_pin_on_a_virtual_the_candidate_set_provides_stays_red(tmp_path):
    """The provider that moved is one the round itself supplies: that is not an outside cause."""
    current, old, map1, map2 = virtual_abi_fixture(tmp_path)
    own = deb(tmp_path/'own', 'edition-engine', '3', extra='Provides: engine-private-abi (= 7)\n')
    with pytest.raises(package.Invalid, match='not exclusively outside the candidate set'):
        release.check_link([map2, own], archive_config=current, scratch=tmp_path/'scratch', previous_siblings=[map1],
                           previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z')


def test_existing_missing_library_regression_stays_red_in_dated_view(tmp_path):
    from lean.tests.test_linkcheck import _runpath_case
    _, built = _runpath_case(tmp_path)
    before, after = built('1', 'lib/x86_64-linux-gnu'), built('1+lc1', 'share/own/x86_64-linux-gnu')
    current, old, _, _, icons1, icons2 = fixture(tmp_path/'views')
    # Same real ELF regression fixture; only add the external dependency that requires dated qualification.
    for path in (before, after):
        root = tmp_path / ('unpack-' + path.name)
        subprocess.run(['dpkg-deb', '-R', str(path), str(root)], check=True, stdout=subprocess.DEVNULL)
        control = root/'DEBIAN/control'
        control.write_text(control.read_text().replace('Depends: libc6', 'Depends: libc6, external-framework'))
        subprocess.run(['dpkg-deb', '-b', str(root), str(path)], check=True, stdout=subprocess.DEVNULL)
    with pytest.raises(package.Invalid, match='1 new not found: libdemoown.so'):
        release.check_link([after], archive_config=current, scratch=tmp_path/'new-scratch', siblings=[icons2],
                           previous_siblings=[before, icons1], previous_archive_config=old,
                           previous_published_at='2026-10-27T00:00:00Z')


def test_solvable_predecessor_stays_in_candidate_view(tmp_path, capsys):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    release.check_link([after], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                       previous_siblings=[before, icons2], previous_archive_config=old,
                       previous_published_at='2026-10-27T00:00:00Z')
    output = capsys.readouterr().out
    assert 'predecessor view=candidate' in output
    assert 'dated predecessor baselines: 0 of 1' in output


def test_different_archive_key_is_not_the_same_view(tmp_path):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    other = signed_archive(tmp_path/'other')
    with pytest.raises(package.Invalid, match='same archives, components and signing keys'):
        release.check_link([after], archive_config=current, scratch=tmp_path/'scratch', siblings=[icons2],
                           previous_siblings=[before, icons1], previous_archive_config=other,
                           previous_published_at='2026-10-27T00:00:00Z')


def test_signed_metadata_cannot_change_after_update(tmp_path):
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    context = archive.Archive(old, tmp_path/'scratch', 'amd64')
    index = next((context.base/'state/lists').glob('*_Packages'))
    index.write_bytes(index.read_bytes() + b'\n')
    with pytest.raises(package.Invalid, match='authenticated metadata missing or changed'):
        historical.authenticated_view(context, historical.instant('2026-10-27T00:00:00Z'))


def test_terminal_conflict_owner_excludes_the_request_chain():
    text = '''The following packages have unmet dependencies:
 edition-app : Depends: external-framework but it is not going to be installed
 policy-a : Conflicts: policy-b but 1 is to be installed
E: Unable to satisfy dependencies. Reached two conflicting assignments:
   1. policy-a:amd64=1 is selected for install
   2. policy-a:amd64 is not selected for install because:
      1. policy-b:amd64=1 is selected for install
      2. policy-a:amd64 Conflicts policy-b
'''
    assert historical.failure_owners(text) == ['policy-a']


def mixed_fixture(tmp_path, implicated=False, different=False):
    import hashlib
    current, old, before, after, icons1, icons2 = fixture(tmp_path)
    extra = []
    if implicated:
        extra.append(deb(tmp_path/'third-ext', 'external-framework', '2', depends='edition-icons (>= 2)'))
    third = signed_archive(tmp_path/'third', additional=extra,
        variants=[('current', lambda x: x, 'Wed, 28 Oct 2026 00:00:00 UTC'),
                  ('changed', lambda x: x+'\n', 'Wed, 28 Oct 2026 00:00:00 UTC')])
    third_now = json.loads((third.parent/'current/archive.json').read_text())[0]
    third_old = json.loads((third.parent/('changed' if different else 'current')/'archive.json').read_text())[0]
    candidate = json.loads(current.read_text()) + [third_now]
    previous = json.loads(old.read_text()) + [third_old]
    (tmp_path/'current.json').write_text(json.dumps(candidate))
    (tmp_path/'previous.json').write_text(json.dumps(previous))
    proof = tmp_path/'search.json';proof.write_text(json.dumps({'fixture': 'no retained older third-party indexes'}))
    policy = {'publication': '2026-10-27T00:00:00Z', 'candidate_frozen': {'2': {
        'uri': third_now['uri'], 'suite': third_now['suite'], 'searches': [
            {'method': method, 'result': 'no-dated-signed-copy', 'summary': 'isolated synthetic archive search',
             'files': [{'path': str(proof), 'sha256': hashlib.sha256(proof.read_bytes()).hexdigest()}]}
            for method in ['official-mirrors', 'retained-baseline', 'archive-search']]}}}
    (tmp_path/'policy.json').write_text(json.dumps(policy))
    return dict(debs=[after], archive_config=tmp_path/'current.json', scratch=tmp_path/'scratch',
                siblings=[icons2], previous_siblings=[before, icons1],
                previous_archive_config=tmp_path/'previous.json', previous_archive_policy=tmp_path/'policy.json',
                previous_published_at=policy['publication'], archive_evidence=tmp_path/'round-evidence')


def test_unrelated_current_archive_with_search_proof_is_allowed(tmp_path, capsys):
    args = mixed_fixture(tmp_path)
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=mixed' in output
    assert 'no dated signed copy; bound search evidence; absent from solver failure' in output
    assert 'mixed dated/current: 1' in output
    saved = tmp_path/'round-evidence/amd64'
    assert (saved/'archive-view.json').is_file()
    subprocess.run(['sha256sum', '-c', 'SHA256SUMS'], cwd=saved, check=True, stdout=subprocess.DEVNULL)
    assert len(list((saved/'state/lists').glob('*InRelease'))) == 2


def test_implicated_archive_with_only_a_later_index_still_blocks(tmp_path):
    args = mixed_fixture(tmp_path, implicated=True)
    with pytest.raises(package.Invalid, match='solver failure names an archive with only a later index'):
        release.check_link(**args)


def test_reused_archive_must_equal_the_candidate_index(tmp_path):
    args = mixed_fixture(tmp_path, different=True)
    with pytest.raises(package.Invalid, match='differs from candidate frozen index'):
        release.check_link(**args)


def test_missing_or_changed_search_evidence_blocks(tmp_path):
    args = mixed_fixture(tmp_path)
    (tmp_path/'search.json').write_text('{}')
    with pytest.raises(package.Invalid, match='search evidence missing or changed'):
        release.check_link(**args)


def absent_fixture(tmp_path, provider_in=None, dated_available=False, first=''):
    provider = deb(tmp_path/'provider', 'external-runtime', '2', extra='Provides: runtime-abi-2\n')
    old_provider = deb(tmp_path/'old-provider', 'external-runtime', '1', extra='Provides: runtime-abi-1\n')
    def keep_old(text):
        return '\n\n'.join(p for p in text.split('\n\n') if not p.startswith('Package: external-runtime\n')
                           or '\nVersion: 1\n' in '\n'+p+'\n')
    def keep_new(text):
        return '\n\n'.join(p for p in text.split('\n\n') if not p.startswith('Package: external-runtime\n')
                           or '\nVersion: 2\n' in '\n'+p+'\n')
    old = signed_archive(tmp_path/'archive', additional=[provider, old_provider],
                         transform=keep_old if dated_available else keep_new,
                         variants=[('current', keep_new, 'Wed, 28 Oct 2026 00:00:00 UTC')])
    before = deb(tmp_path/'before', 'edition-binding', '1', depends=first + 'runtime-abi-1')
    after = deb(tmp_path/'after', 'edition-binding', '2', depends='runtime-abi-2')
    previous, candidates = [before], [after]
    if provider_in:
        blocked = deb(tmp_path/'edition-provider', 'edition-runtime', '1', depends='also-missing',
                      extra='Provides: runtime-abi-1\n')
        if provider_in == 'candidate':
            candidates.append(blocked)
        else:
            previous.append(blocked)
    return dict(debs=candidates, archive_config=old.parent/'current/archive.json',
                previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z',
                previous_siblings=previous, scratch=tmp_path/'scratch', collect_predecessor_stops=True)


def test_published_missing_external_provider_has_no_baseline(tmp_path, capsys):
    args = absent_fixture(tmp_path)
    unchanged = {k: v for k, v in args.items() if k not in ('previous_archive_config', 'previous_published_at', 'collect_predecessor_stops')}
    with pytest.raises(package.Invalid, match='previous edition dependency qualification failed'):
        release.check_link(**unchanged)
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=uninstallable-at-publication' in output
    assert 'published predecessor not installable at its publication: 1 inputs' in output
    records = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())
    absent = records[0]['missing_relations'][0]
    assert absent['name'] == 'runtime-abi-1'
    assert absent['successor_dependencies']['runtime-abi-2'][0]['identity'] == ['external-runtime', '2', 'amd64']
    assert records[0]['failure_in_candidate_view'][0]['lines']
    assert records[0]['failure_in_publication_view'][0]['lines']


def test_r1208a_missing_external_provider_named_on_a_later_row_has_no_baseline(tmp_path, capsys):
    # round r1208a (obs-studio 33.0.1 and libdatachannel0.24): the relation nothing provides is not the predecessor's
    # first one. (Which of its two diagnostics APT prints is its own choice; the classic block, where only the first
    # row names the owner, is read in test_historical_terminal.py from the form the round met.)
    args = absent_fixture(tmp_path, first='external-runtime (>= 1), ')
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=uninstallable-at-publication' in output
    assert 'published predecessor not installable at its publication: 1 inputs' in output
    records = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())
    assert [row['name'] for row in records[0]['missing_relations']] == ['runtime-abi-1']
    assert any(historical.names_missing(row['lines'], 'edition-binding', 'runtime-abi-1')
               for row in records[0]['failure_in_candidate_view'])


@pytest.mark.parametrize('which', ['candidate', 'previous'])
def test_missing_provider_owned_by_either_edition_still_blocks(tmp_path, which):
    args = absent_fixture(tmp_path, provider_in=which)
    # The extra broken candidate's own check need not run: absence classification
    # itself must refuse the first predecessor, not erase its edition provider.
    args['collect_predecessor_stops'] = False
    with pytest.raises(package.Invalid, match='previous edition dependency qualification failed'):
        release.check_link(**args)


def test_external_name_available_at_publication_uses_real_baseline(tmp_path, capsys):
    args = absent_fixture(tmp_path, dated_available=True)
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=dated' in output
    assert 'published predecessor not installable at its publication: 0 inputs' in output


def unmet_fixture(tmp_path, then='4.3-3', owned=None, through=False, shell=None):
    """An outside library the published plugin needs from a version with an epoch on.

    The archive that carried such a version dropped the library before the previous round's publication; another archive still had the
    name then, at a version below the epoch, and no archive has it in the candidate view. An outside archive carries a
    package named like the plugin as well, so APT prints the plugin's version in its refusal."""
    codec = deb(tmp_path/'codec', 'external-codec-217', then)
    following = deb(tmp_path/'following', 'external-codec-224', '4.4-4')
    namesake = deb(tmp_path/'namesake', 'edition-plugin', '0.5')
    outside = [codec, following, namesake]
    # shell: an outside package between the asked package and the plugin. 'sole': one version of it in both views;
    # 'moved': the views hold different versions of it; 'choice': it names the plugin beside an alternative
    if shell:
        needs = 'edition-plugin (>= 1)' + (' | external-other' if shell == 'choice' else '')
        outside += [deb(tmp_path/'shell3', 'external-shell', '3', depends=needs)]
        if shell == 'moved':
            outside += [deb(tmp_path/'shell4', 'external-shell', '4', depends=needs)]
    def view(shell_version):
        def transform(text):
            return '\n\n'.join(p for p in text.split('\n\n')
                               if not (p.startswith('Package: external-codec-217\n') and shell_version == '4')
                               and not (p.startswith('Package: external-shell\n') and shell == 'moved'
                                        and f'\nVersion: {shell_version}\n' not in '\n' + p + '\n'))
        return transform
    old = signed_archive(tmp_path/'archive', additional=outside, transform=view('3'),
                         variants=[('current', view('4'), 'Wed, 28 Oct 2026 00:00:00 UTC')])
    previous = [deb(tmp_path/'before', 'edition-plugin', '1', depends='external-codec-217 (>= 1:4.3)')]
    candidates = [deb(tmp_path/'after', 'edition-plugin', '2', depends='external-codec-224')]
    if shell:
        previous.insert(0, deb(tmp_path/'app1', 'edition-app', '1', depends='external-shell (>= 2)'))
        candidates.insert(0, deb(tmp_path/'app2', 'edition-app', '2', depends='external-shell (>= 2)'))
    if through:
        previous.insert(0, deb(tmp_path/'desk1', 'edition-desk', '1', depends='edition-plugin (>= 1)'))
        candidates.insert(0, deb(tmp_path/'desk2', 'edition-desk', '2', depends='edition-plugin (>= 2)'))
    if owned:
        carried = deb(tmp_path/'carried', 'edition-codec', '1', extra='Provides: external-codec-217 (= 4.3)\n')
        (candidates if owned == 'candidate' else previous).append(carried)
    return dict(debs=candidates, archive_config=old.parent/'current/archive.json',
                previous_archive_config=old, previous_published_at='2026-10-27T00:00:00Z',
                previous_siblings=previous, scratch=tmp_path/'scratch', collect_predecessor_stops=True)


def test_r1229a_versioned_relation_no_offered_version_meets_has_no_baseline(tmp_path, capsys):
    """Round r1229a: the published HEIF plugin needs libx265-217 (>= 1:4.3). deb-multimedia, which had 1:4.3, dropped
    the library before the previous round; Debian still had the name at 4.3-3 then, and no archive has it now."""
    args = unmet_fixture(tmp_path)
    unchanged = {k: v for k, v in args.items() if k not in ('previous_archive_config', 'previous_published_at', 'collect_predecessor_stops')}
    with pytest.raises(package.Invalid, match='previous edition dependency qualification failed'):
        release.check_link(**unchanged)
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=uninstallable-at-publication' in output
    assert 'published predecessor not installable at its publication: 1 inputs' in output
    assert "missing external-codec-217 (>= 1:4.3); offered when the previous round was published ['4.3-3'], now []" in output
    record = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())[0]
    row = record['missing_relations'][0]
    assert (row['name'], row['relation']) == ('external-codec-217', '>= 1:4.3')
    assert row['offered_versions'] == {'candidate-archives': [], 'dated-archives': ['4.3-3']}
    assert [p['identity'] for p in row['providers']['dated-archives']] == [['external-codec-217', '4.3-3', 'amd64']]
    assert row['successor_dependencies']['external-codec-224'][0]['identity'] == ['external-codec-224', '4.4-4', 'amd64']
    assert any(historical.names_unmet(a['lines'], 'edition-plugin', '1', 'external-codec-217', '>=', '1:4.3')
               for a in record['failure_in_publication_view'])


def test_r1229a_an_input_whose_required_path_reaches_the_unmet_relation_has_no_baseline(tmp_path, capsys):
    # the round's desktop packages reach the plugin through packages of the previous edition; APT's refusal then
    # names the plugin, at its version, and not the package that was asked for
    args = unmet_fixture(tmp_path, through=True)
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'published predecessor not installable at its publication: 2 inputs' in output
    records = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())
    desk = next(r for r in records if Path(r['input']).name.startswith('edition-desk_'))
    row = desk['missing_relations'][0]
    assert [edge['owner'][0] for edge in row['required_path']] == ['edition-desk', 'edition-plugin']
    assert row['candidate_relation_owner'] == ['edition-plugin', '2', 'amd64']


def test_r1229a_a_required_path_through_the_one_outside_package_has_no_baseline(tmp_path, capsys):
    # the round's map program reaches the plugin through an outside library that both views hold at one version
    args = unmet_fixture(tmp_path, shell='sole')
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'published predecessor not installable at its publication: 2 inputs' in output
    records = json.loads((tmp_path/'scratch/uninstallable-predecessors.json').read_text())
    app = next(r for r in records if Path(r['input']).name.startswith('edition-app_'))
    path = app['missing_relations'][0]['required_path']
    assert [edge['owner'][0] for edge in path] == ['edition-app', 'external-shell', 'edition-plugin']
    assert [edge.get('set') for edge in path] == [None, 'outside-archives', None]
    assert app['missing_relations'][0]['candidate_relation_owner'] == ['edition-plugin', '2', 'amd64']


@pytest.mark.parametrize('shell', ['moved', 'choice'])
def test_an_outside_package_the_solver_can_choose_about_is_not_a_required_path(tmp_path, capsys, shell):
    # two versions of the outside package between the views, or an alternative beside the plugin: the asked package
    # stays a stop, and the plugin itself still has no baseline
    args = unmet_fixture(tmp_path, shell=shell)
    with pytest.raises(package.Invalid, match='1 uncovered predecessor eligibility stops after 2 inputs'):
        release.check_link(**args)
    output = capsys.readouterr().out
    assert 'edition-plugin_2_amd64.deb: predecessor view=uninstallable-at-publication' in output
    stop = json.loads((tmp_path/'scratch/predecessor-stops.json').read_text())[0]
    assert Path(stop['input']).name == 'edition-app_2_amd64.deb'


def test_versioned_relation_with_an_archive_that_has_only_a_later_index_still_blocks(tmp_path):
    # such an archive cannot show what it offered when the previous round was published
    import hashlib
    args = unmet_fixture(tmp_path)
    third = signed_archive(tmp_path/'third', variants=[('current', lambda x: x, 'Wed, 28 Oct 2026 00:00:00 UTC')])
    later = json.loads((third.parent/'current/archive.json').read_text())[0]
    candidate = json.loads(Path(args['archive_config']).read_text())
    previous = json.loads(Path(args['previous_archive_config']).read_text())
    (tmp_path/'current.json').write_text(json.dumps(candidate + [later]))
    (tmp_path/'previous.json').write_text(json.dumps(previous + [later]))
    proof = tmp_path/'search.json'; proof.write_text(json.dumps({'fixture': 'no retained older third-party indexes'}))
    policy = {'publication': args['previous_published_at'], 'candidate_frozen': {str(len(candidate) + 1): {
        'uri': later['uri'], 'suite': later['suite'], 'searches': [
            {'method': method, 'result': 'no-dated-signed-copy', 'summary': 'isolated synthetic archive search',
             'files': [{'path': str(proof), 'sha256': hashlib.sha256(proof.read_bytes()).hexdigest()}]}
            for method in ['official-mirrors', 'retained-baseline', 'archive-search']]}}}
    (tmp_path/'policy.json').write_text(json.dumps(policy))
    args.update(archive_config=tmp_path/'current.json', previous_archive_config=tmp_path/'previous.json',
                previous_archive_policy=tmp_path/'policy.json', collect_predecessor_stops=False)
    with pytest.raises(package.Invalid, match='predecessor does not solve in the dated/mixed view'):
        release.check_link(**args)


def test_versioned_relation_a_version_met_at_publication_uses_real_baseline(tmp_path, capsys):
    args = unmet_fixture(tmp_path, then='1:4.3-1')
    release.check_link(**args)
    output = capsys.readouterr().out
    assert 'predecessor view=dated' in output
    assert 'published predecessor not installable at its publication: 0 inputs' in output


@pytest.mark.parametrize('which', ['candidate', 'previous'])
def test_versioned_relation_on_a_name_either_edition_carries_still_blocks(tmp_path, which):
    # an edition package provides the name at a version that does not meet the relation: the cause may be ours
    args = unmet_fixture(tmp_path, owned=which)
    args['collect_predecessor_stops'] = False
    with pytest.raises(package.Invalid, match='not exclusively outside the candidate set'):
        release.check_link(**args)


def test_collect_predecessor_stops_finishes_later_inputs_and_still_fails(tmp_path, capsys):
    args = absent_fixture(tmp_path, provider_in='previous')
    later = deb(tmp_path/'later', 'later-independent', '1')
    args['debs'].append(later)
    with pytest.raises(package.Invalid, match='1 uncovered predecessor eligibility stops after 2 inputs'):
        release.check_link(**args)
    output = capsys.readouterr().out
    assert 'later-independent_1_amd64.deb: predecessor view=none' in output
    assert len(json.loads((tmp_path/'scratch/predecessor-stops.json').read_text())) == 1


def test_uninstallable_predecessor_never_excuses_real_candidate_regression(tmp_path):
    from lean.tests.test_linkcheck import _runpath_case
    _, built = _runpath_case(tmp_path)
    before, after = built('1', 'lib/x86_64-linux-gnu'), built('1+lc1', 'share/own/x86_64-linux-gnu')
    args = absent_fixture(tmp_path/'views')
    for path, abi in ((before, 'runtime-abi-1'), (after, 'runtime-abi-2')):
        root = tmp_path / ('unpack-' + path.name)
        subprocess.run(['dpkg-deb', '-R', str(path), str(root)], check=True, stdout=subprocess.DEVNULL)
        control = root/'DEBIAN/control'
        control.write_text(control.read_text().replace('Depends: libc6', 'Depends: libc6, ' + abi))
        subprocess.run(['dpkg-deb', '-b', str(root), str(path)], check=True, stdout=subprocess.DEVNULL)
    args.update(debs=[after], previous_siblings=[before])
    with pytest.raises(package.Invalid, match='not found.*libdemoown.so.*no previous build'):
        release.check_link(**args)


def test_provider_presence_keeps_legacy_archive_aliases():
    obj = {'Package': 'office', 'Version': '1', 'Architecture': 'amd64',
           'Provides': 'openoffice-en-US, standard-name (= 1), compact-alias(= 2)'}
    found = historical.providers([(obj, 'archive')])
    assert set(found) == {'office', 'openoffice-en-US', 'standard-name', 'compact-alias'}


def test_unavailable_archive_is_explicit_and_has_no_baseline(tmp_path, capsys):
    args = mixed_fixture(tmp_path, implicated=True)
    release.check_link(**args, allow_unavailable_baseline=True, collect_predecessor_stops=True)
    assert 'predecessor view=no-baseline-available' in capsys.readouterr().out
    rows = json.loads((tmp_path/'scratch/unavailable-predecessors.json').read_text())
    assert len(rows) == 1
    assert rows[0]['unavailable_archives'][0]['source'] == '2'
    assert rows[0]['archive_evidence']['search_evidence']['2']['searches']
    assert rows[0]['failure_in_candidate_view']


@pytest.mark.parametrize('current_solves', [False, True])
def test_available_baseline_never_uses_unavailable_class(tmp_path, capsys, current_solves):
    args = mixed_fixture(tmp_path)
    if current_solves:
        args['previous_siblings'][1] = args['siblings'][0]
    release.check_link(**args, allow_unavailable_baseline=True)
    output = capsys.readouterr().out
    assert ('predecessor view=candidate' if current_solves else 'predecessor view=mixed') in output
    assert 'predecessor view=no-baseline-available' not in output


def test_unavailable_baseline_never_excuses_real_library_regression(tmp_path):
    from lean.tests.test_linkcheck import _runpath_case
    _, built = _runpath_case(tmp_path)
    before, after = built('1', 'lib/x86_64-linux-gnu'), built('1+lc1', 'share/own/x86_64-linux-gnu')
    args = mixed_fixture(tmp_path/'views', implicated=True)
    for path in (before, after):
        root=tmp_path/('unpack-'+path.name)
        subprocess.run(['dpkg-deb','-R',str(path),str(root)],check=True,stdout=subprocess.DEVNULL)
        c=root/'DEBIAN/control';c.write_text(c.read_text().replace('Depends: libc6','Depends: libc6, external-framework'))
        subprocess.run(['dpkg-deb','-b',str(root),str(path)],check=True,stdout=subprocess.DEVNULL)
    args['debs']=[after];args['previous_siblings'][0]=before
    with pytest.raises(package.Invalid, match='not found libdemoown.so'):
        release.check_link(**args, allow_unavailable_baseline=True)


def test_unavailable_baseline_does_not_classify_candidate_solver_failure(tmp_path):
    args=mixed_fixture(tmp_path,implicated=True)
    args['siblings']=[]
    with pytest.raises(package.Invalid):
        release.check_link(**args,allow_unavailable_baseline=True,collect_predecessor_stops=True)
    assert json.loads((tmp_path/'scratch/unavailable-predecessors.json').read_text()) == []
