import pytest
from lean import historical, release
from lean.tests.archive_fixtures import deb, signed_archive

TEXT = '''E: Unable to satisfy dependencies. Reached two conflicting assignments:
   1. edition-app:amd64=1+edition3 is selected for install because:
      1. edition-app-dbgsym:amd64=1+edition3 is selected for install
      2. edition-app-dbgsym:amd64 Depends edition-app (= 1+edition3)
   2. edition-app:amd64=1+edition3 Depends external-library-old (>= 1)
      but none of the choices are installable:
      [no choices]
'''

def test_versioned_terminal_owner():
    assert historical.failure_owners(TEXT) == ['edition-app']

def test_nested_chain_is_not_terminal_assignment():
    assert historical.failure_terminal(TEXT).startswith('   2. edition-app:amd64=')
    assert 'edition-app-dbgsym' not in historical.failure_terminal(TEXT)

@pytest.mark.parametrize('debug', [False, True])
def test_concrete_archive_abi_move_uses_real_dated_baseline(tmp_path, capsys, debug):
    oldlib = deb(tmp_path/'oldlib', 'external-library-old', '1')
    newlib = deb(tmp_path/'newlib', 'external-library-new', '1')
    def keep(name):
        return lambda text: '\n\n'.join(p for p in text.split('\n\n') if not p.startswith('Package: external-library-') or p.startswith('Package: '+name+'\n'))
    old = signed_archive(tmp_path/'archive', additional=[oldlib,newlib], transform=keep('external-library-old'), variants=[('current',keep('external-library-new'),'Wed, 28 Oct 2026 00:00:00 UTC')])
    before = deb(tmp_path/'before','edition-app','1+edition3',depends='external-library-old (>= 1)')
    after = deb(tmp_path/'after','edition-app','1+edition4',depends='external-library-new (>= 1)')
    prior=[before]; candidates=[after]
    if debug:
        prior.append(deb(tmp_path/'olddebug','edition-app-dbgsym','1+edition3',depends='edition-app (= 1+edition3)'))
        candidates.append(deb(tmp_path/'newdebug','edition-app-dbgsym','1+edition4',depends='edition-app (= 1+edition4)'))
    release.check_link(candidates,archive_config=old.parent/'current/archive.json',previous_archive_config=old,previous_published_at='2026-10-27T00:00:00Z',previous_siblings=prior,scratch=tmp_path/'scratch',collect_predecessor_stops=True)
    text=capsys.readouterr().out
    assert f'dated predecessor baselines: {len(candidates)} of {len(candidates)}' in text
    assert 'published predecessor not installable at its publication: 0 inputs' in text


CLASSIC = '''The following packages have unmet dependencies:
 edition-studio : Depends: edition-plugins (= 1:33.0.1) but it is not going to be installed
                  Depends: libc6 (>= 2.43) but it is not going to be installed
                  Depends: external-channel0.24 (>= 1:0.24.6) but it is not installable
                  Depends: external-lua (>= 2.0.4) but it is not going to be installed or
                           external-luajit (>= 2.1.0) but it is not installable
                  Recommends: external-extra but it is not installable
 edition-lock : Conflicts: edition-legacy-lock but 580-1 is to be installed
E: Unable to satisfy dependencies. Reached two conflicting assignments:
   1. edition-lock:amd64=615-2 is selected for install
                  Depends: external-after-the-block (>= 1) but it is not installable
'''

def test_r1208a_a_classic_block_names_its_owner_once():
    # round r1208a: the published OBS Studio needed a library no archive had any more, named on the ninth row of
    # its block; only a block's first row was read, so the absence rule never saw it and the round stopped
    rows = historical.classic_rows(CLASSIC)
    assert [owner for owner, _, _ in rows] == ['edition-studio'] * 5 + ['edition-lock']
    assert historical.names_missing(CLASSIC, 'edition-studio', 'external-channel0.24')
    assert historical.names_missing(CLASSIC, 'edition-studio', 'edition-plugins')

@pytest.mark.parametrize('owner,name', [
    ('edition-studio', 'libc6'),                     # unmet because of something else: not a missing provider
    ('edition-studio', 'external-channel0'),         # a prefix of the name
    ('edition-studio', 'external-luajit'),           # a further alternative, never a mandatory relation
    ('edition-studio', 'external-extra'),            # a recommendation
    ('edition-studio', 'external-after-the-block'),  # the block ended before it
    ('edition-lock', 'external-channel0.24'),        # another package's row
])
def test_r1208a_later_rows_do_not_widen_the_absence_rule(owner, name):
    assert not historical.names_missing(CLASSIC, owner, name)
