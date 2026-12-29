"""The link gate must reject the torcs failure (a library dropped from NEEDED that a sibling still uses)."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from lean import archive, linkcheck, package, release
from lean.tests.archive_fixtures import signed_archive

LIBDIR = 'usr/lib/x86_64-linux-gnu/demo/lib'


@unittest.skipUnless(shutil.which('gcc') and shutil.which('dpkg-deb') and shutil.which('ldd'), 'needs gcc, dpkg-deb, ldd')
class LinkGate(unittest.TestCase):
    def setUp(self):
        self.work = tempfile.TemporaryDirectory(prefix='test-link-')
        self.addCleanup(self.work.cleanup)
        self.base = Path(self.work.name)
        self.context = archive.Archive(signed_archive(self.base / 'archive'), self.base / 'scratch', 'amd64')
        src = self.base / 'src'
        src.mkdir()
        (src / 'b.c').write_text('int xrr_current(void) { return 7; }\n')
        (src / 'a.c').write_text('int xrr_current(void);\nint client_size(void) { return xrr_current(); }\n')
        (src / 'm.c').write_text('int client_size(void);\nint main(void) { return client_size() == 7 ? 0 : 1; }\n')
        self.src = src
        # libb stands for libXrandr, liba for libtgfclient (uses it, does not list it), m for torcs-bin.
        self.run_cc(['-shared', '-fPIC', '-o', 'libb.so.1', '-Wl,-soname,libb.so.1', 'b.c'])
        self.run_cc(['-shared', '-fPIC', '-o', 'liba.so', 'a.c'])

    def check(self, *args, **kwargs):
        return linkcheck.check(*args, archive_context=self.context, **kwargs)

    def run_cc(self, args):
        subprocess.run(['gcc'] + args, cwd=self.src, check=True)

    def deb(self, name, version, as_needed, listed=True, broken_depends=False):
        root = self.base / f'pkg-{version}'
        (root / LIBDIR).mkdir(parents=True)
        (root / 'usr/games').mkdir()
        (root / 'DEBIAN').mkdir()
        shutil.copy(self.src / 'libb.so.1', root / LIBDIR / 'libb.so.1')
        shutil.copy(self.src / 'liba.so', root / LIBDIR / 'liba.so')
        flag = '-Wl,--as-needed' if as_needed else '-Wl,--no-as-needed'
        # --as-needed with the unused library listed before its only user drops it from NEEDED,
        # which is the situation of libXrandr in torcs-bin (its user, libtgfclient, does not list it).
        order = ['-l:libb.so.1', '-la'] if as_needed else ['-la', '-l:libb.so.1']
        self.run_cc(['-o', str(root / 'usr/games/demo'), 'm.c', f'-L{root / LIBDIR}', flag] + order +
                    ['-Wl,--allow-shlib-undefined', f'-Wl,-rpath-link,{root / LIBDIR}'])
        depends = 'libc6' + (', libxrandr2' if listed else '') + (', libb' if broken_depends else '')
        (root / 'DEBIAN/control').write_text(
            f'Package: {name}\nVersion: {version}\nArchitecture: amd64\nMaintainer: t <t@example.org>\n'
            f'Description: t\nDepends: {depends}\n')
        out = self.base / f'{name}_{version}_amd64.deb'
        subprocess.run(['dpkg-deb', '--build', str(root), str(out)], check=True, stdout=subprocess.DEVNULL)
        return out

    def test_loader_error_is_rejected(self):
        # A needed library that the loader cannot use (not an ELF file: masked, truncated, the wrong class)
        # is neither "not found" nor an undefined symbol; it is still a program that does not start.
        deb = self.deb('demo', '5+lc1', as_needed=False)
        root = self.base / 'pkg-5+lc1'
        (root / LIBDIR / 'libb.so.1').write_bytes(b'not an ELF file\n')
        subprocess.run(['dpkg-deb', '--build', str(root), str(deb)], check=True, stdout=subprocess.DEVNULL)
        with self.assertRaises(package.Invalid) as raised:
            self.check(deb)
        self.assertIn('loader error', str(raised.exception))
        self.assertIn('libb.so.1', str(raised.exception))

    def test_dropped_needed_is_rejected(self):
        before = self.deb('demo', '1', as_needed=False)
        after = self.deb('demo', '1+lc1', as_needed=True, listed=False)
        exe = self.base / 'pkg-1+lc1/usr/games/demo'
        if 'libb.so.1' in linkcheck.needed(exe):
            self.skipTest('this linker kept the library; nothing to reproduce')
        # Without a previous build the library's own undefined symbol is a finding, with one it is known noise.
        self.assertEqual(self.check(before, previous_deb=before), [])
        with self.assertRaises(package.Invalid) as raised:
            self.check(after, previous_deb=before)
        self.assertIn('xrr_current', str(raised.exception))

    def test_smoke_start_catches_loader_error(self):
        after = self.deb('demo', '2+lc1', as_needed=True, listed=False)
        exe = self.base / 'pkg-2+lc1/usr/games/demo'
        if 'libb.so.1' in linkcheck.needed(exe):
            self.skipTest('this linker kept the library; nothing to reproduce')
        table = self.base / 'smoke.tsv'
        table.write_text('demo\t/usr/games/demo\t--version\n')
        findings = linkcheck.smoke(after, table, qualified=self.context.qualify(after))
        self.assertTrue(findings and 'xrr_current' in findings[0], findings)

    def test_lost_stereo_feature_is_rejected(self):
        (self.src / 'a.c').write_text('int xrr_current(void);\nint stereo_declare_x11(void) { return 0; }\n'
                                      'int client_size(void) { return xrr_current(); }\n')
        (self.src / 'sd.c').write_text('int stereo_declare_x11(void) { return 1; }\n')
        self.run_cc(['-shared', '-fPIC', '-o', 'libstereo-declare.so.1', '-Wl,-soname,libstereo-declare.so.1', 'sd.c'])
        # previous: the program calls into libstereo-declare; rebuilt: the call was compiled out
        (self.src / 'm1.c').write_text('int client_size(void);\nint stereo_declare_x11(void);\n'
                                       'int main(void) { return stereo_declare_x11() + client_size() == 7 ? 0 : 1; }\n')
        (self.src / 'm2.c').write_text('int client_size(void);\nint main(void) { return client_size() == 7 ? 0 : 1; }\n')
        def pack(version, main_c):
            root = self.base / f'pkg-s{version}'
            (root / LIBDIR).mkdir(parents=True)
            (root / 'usr/games').mkdir()
            (root / 'DEBIAN').mkdir()
            for lib in ('libb.so.1', 'liba.so', 'libstereo-declare.so.1'):
                shutil.copy(self.src / lib, root / LIBDIR / lib)
            self.run_cc(['-o', str(root / 'usr/games/demo'), main_c, f'-L{root / LIBDIR}', '-la', '-l:libb.so.1',
                         '-l:libstereo-declare.so.1', f'-Wl,-rpath-link,{root / LIBDIR}'])
            (root / 'DEBIAN/control').write_text(f'Package: sdemo\nVersion: {version}\nArchitecture: amd64\n'
                                                 'Maintainer: t <t@example.org>\nDescription: t\nDepends: libc6\n')
            out = self.base / f'sdemo_{version}_amd64.deb'
            subprocess.run(['dpkg-deb', '--build', str(root), str(out)], check=True, stdout=subprocess.DEVNULL)
            return out
        before, after = pack('1', 'm1.c'), pack('1+lc1', 'm2.c')
        self.assertEqual(self.check(before, previous_deb=before), [])
        with self.assertRaises(package.Invalid) as raised:
            self.check(after, previous_deb=before)
        self.assertIn('stereo imports lost', str(raised.exception))

    def test_same_link_passes(self):
        before = self.deb('demo', '3', as_needed=False)
        after = self.deb('demo', '3+lc1', as_needed=False)
        table = self.base / 'smoke.tsv'
        table.write_text('demo\t/usr/games/demo\t--version\n')
        self.assertEqual(self.check(after, previous_deb=before, smoke_table=table), [])

    def test_sibling_library_is_found_and_previous_build_is_chosen(self):
        """A plugin links the library a sibling package ships; the newest older build is the baseline."""
        client = self.deb('demo', '4+lc1', as_needed=False, broken_depends=True)
        sibling = self.base / 'libb-pkg'
        (sibling / 'usr/lib/x86_64-linux-gnu').mkdir(parents=True)
        (sibling / 'DEBIAN').mkdir()
        shutil.copy(self.src / 'libb.so.1', sibling / 'usr/lib/x86_64-linux-gnu/libb.so.1')
        (sibling / 'DEBIAN/control').write_text('Package: libb\nVersion: 4\nArchitecture: amd64\n'
                                                'Maintainer: t <t@example.org>\nDescription: t\n')
        libb = self.base / 'libb_4_amd64.deb'
        subprocess.run(['dpkg-deb', '--build', str(sibling), str(libb)], check=True, stdout=subprocess.DEVNULL)
        (self.base / 'pkg-4+lc1' / LIBDIR / 'libb.so.1').unlink()
        subprocess.run(['dpkg-deb', '--build', str(self.base / 'pkg-4+lc1'), str(client)], check=True, stdout=subprocess.DEVNULL)
        with self.assertRaises(package.Invalid):
            self.check(client)
        self.check(client, siblings=[libb])
        older, newer = self.deb('demo', '3', as_needed=False), self.deb('demo', '3.5', as_needed=False)
        previous = self.base / 'previous'
        previous.mkdir()
        for deb in (older, newer, self.deb('demo', '9', as_needed=False)):
            shutil.copy(deb, previous)
        self.assertEqual(release.previous_build(client, previous).name, newer.name)


if __name__ == '__main__':
    unittest.main()


def test_static_elf_passes_in_any_locale(tmp_path, monkeypatch):
    """A static ELF (a kernel's vmlinux, a static tool) is not a loader error, whatever the host's language."""
    import shutil, subprocess
    cc = shutil.which('cc') or shutil.which('gcc')
    if not cc:
        import pytest; pytest.skip('no C compiler')
    src = tmp_path / 's.c'; src.write_text('int main(void){return 0;}\n')
    root = tmp_path / 'root'; (root / 'usr/bin').mkdir(parents=True)
    exe = root / 'usr/bin/static-tool'
    if subprocess.run([cc, '-static', '-o', str(exe), str(src)], capture_output=True).returncode != 0:
        import pytest; pytest.skip('no static libc')
    monkeypatch.setenv('LC_ALL', 'pt_BR.UTF-8'); monkeypatch.setenv('LANG', 'pt_BR.UTF-8')
    from lean import linkcheck
    from lean import archive
    from lean.tests.archive_fixtures import signed_archive, deb
    binary = deb(tmp_path / 'pkg', 'static-fixture', files={'usr/bin/static-tool': exe})
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    assert linkcheck.resolve(root, qualified=context.qualify(binary)) == {}


# An ELF file the host's dynamic loader never loads. qemu-system-data (Architecture: all) ships
# QEMU's guest firmware in /usr/share/qemu, and QEMU's machine models read it with load_elf() into the guest
# (hw/hppa/machine.c, hw/ppc/mac_newworld.c, hw/sparc/sun4m.c, hw/sparc64/sun4u.c). Each shape below is the
# readelf -h -l -d of one such file in qemu-system-data 1:11.1.2+ds-3+stereo3d6+lc1 and +stereo3d7+lc1: its
# class, byte order, e_type, e_machine, and PT_INTERP and PT_DYNAMIC where it has them.
GUEST_FIRMWARE = {
    'hppa-firmware.img': dict(machine=15),
    'hppa-firmware64.img': dict(machine=15, bits=64, interp='/usr/lib/pa20_64/dld.sl', dynamic=True),
    'openbios-ppc': dict(machine=20),
    'openbios-sparc32': dict(machine=2),
    'openbios-sparc64': dict(machine=43, bits=64),
    'palcode-clipper': dict(machine=0x9026, bits=64, big=False),
    's390-ccw.img': dict(machine=22, bits=64, kind=3, dynamic=True),
    'u-boot.e500': dict(machine=20),
}


def foreign_elf(machine, bits=32, big=True, kind=2, interp=None, dynamic=False):
    """A minimal ELF file: its header, and a PT_INTERP and a PT_DYNAMIC segment when asked for."""
    import struct
    e, word = ('>' if big else '<'), ('Q' if bits == 64 else 'I')
    ehsize, phentsize = (64, 56) if bits == 64 else (52, 32)
    count = bool(interp) + bool(dynamic)
    segments, payload, base = [], b'', ehsize + phentsize * count
    for kind_, data in ((3, (interp or '').encode() + b'\0'), (2, struct.pack(e + word * 2, 0, 0))):
        if (kind_ == 3 and interp) or (kind_ == 2 and dynamic):
            segments.append((kind_, base + len(payload), len(data)))
            payload += data
    header = b'\x7fELF' + bytes([2 if bits == 64 else 1, 2 if big else 1, 1]) + bytes(9)
    header += struct.pack(e + 'HHI' + word * 3 + 'IHHHHHH', kind, machine, 1, 0x10000, ehsize if count else 0, 0,
                          0, ehsize, phentsize, count, 0, 0, 0)
    for kind_, offset, size in segments:
        header += (struct.pack(e + 'IIQQQQQQ', kind_, 4, offset, offset, offset, size, size, 1) if bits == 64 else
                   struct.pack(e + 'IIIIIIII', kind_, offset, offset, offset, size, size, 4, 1))
    return header + payload


def with_machine(path, machine):
    """The bytes of an ELF file built here, with another e_machine (the foreign-dynamic negative)."""
    import struct
    data = bytearray(Path(path).read_bytes())
    struct.pack_into('<H' if data[5] == 1 else '>H', data, 18, machine)
    return bytes(data)


def gate_resolve(tmp_path, context, deb, notes=None):
    root = tmp_path / ('root-' + deb.name)
    root.mkdir()
    linkcheck.extract(deb, root)
    qualified = context.qualify(deb)
    try:
        return linkcheck.resolve(root, qualified=qualified, **({} if notes is None else {'notes': notes}))
    finally:
        qualified.close()


needs_tools = pytest.mark.skipif(not (shutil.which('gcc') and shutil.which('dpkg-deb') and shutil.which('bwrap')),
                                 reason='needs gcc, dpkg-deb, bwrap')


@needs_tools
def test_guest_firmware_is_data_not_a_host_object(tmp_path):
    """The published and the rebuilt qemu-system-data pass: their guest firmware is noted, never loaded."""
    from lean.tests.archive_fixtures import signed_archive, deb
    files = {f'usr/share/qemu/{name}': foreign_elf(**shape) for name, shape in GUEST_FIRMWARE.items()}
    old = deb(tmp_path / 'old', 'qemu-system-data', '1:11.1.2+ds-3+stereo3d6+lc1', arch='all', files=files)
    new = deb(tmp_path / 'new', 'qemu-system-data', '1:11.1.2+ds-3+stereo3d7+lc1', arch='all', files=files)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    noted = linkcheck.check(new, previous_deb=old, archive_context=context)
    assert len([note for note in noted if 'another consumer' in note]) == len(GUEST_FIRMWARE), noted
    assert any(note.startswith('/usr/share/qemu/hppa-firmware64.img: HPPA ELF') for note in noted), noted
    notes = []
    assert gate_resolve(tmp_path, context, old, notes) == {}
    assert sorted(note.split(':', 1)[0] for note in notes) == sorted(f'/{path}' for path in files)
    assert all('another consumer' in note for note in notes), notes


@needs_tools
def test_foreign_elf_the_host_may_load_still_fails(tmp_path):
    """A foreign library in a library directory, a foreign module, a foreign program, or guest firmware in an
    architecture-dependent package is the host's: each still fails the machine check."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'lib.c').write_text('int foreign(void) { return 1; }\n')
    (tmp_path / 'main.c').write_text('int main(void) { return 0; }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / 'libforeign.so.1'), str(tmp_path / 'lib.c')], check=True)
    subprocess.run(['gcc', '-o', str(tmp_path / 'tool'), str(tmp_path / 'main.c')], check=True)
    library = with_machine(tmp_path / 'libforeign.so.1', 183)
    program = with_machine(tmp_path / 'tool', 40)
    firmware = foreign_elf(**GUEST_FIRMWARE['hppa-firmware64.img'])
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    independent = deb(tmp_path / 'all', 'foreign-all', arch='all', files={
        'usr/lib/x86_64-linux-gnu/libforeign.so.1': library,
        'usr/lib/x86_64-linux-gnu/qemu/block-foreign.so': library,
        'usr/bin/foreign-tool': program,
        'usr/share/qemu/hppa-firmware64.img': firmware})
    dependent = deb(tmp_path / 'any', 'foreign-any', arch='amd64', files={
        'usr/lib/x86_64-linux-gnu/libforeign.so.1': library,
        'usr/share/qemu/hppa-firmware64.img': firmware,
        'usr/share/qemu/openbios-ppc': foreign_elf(**GUEST_FIRMWARE['openbios-ppc'])})
    refused = ('loader error', 'ELF machine does not match amd64')
    assert gate_resolve(tmp_path, context, independent) == {
        ('/usr/bin/foreign-tool',) + refused: True,
        ('/usr/lib/x86_64-linux-gnu/libforeign.so.1',) + refused: True,
        ('/usr/lib/x86_64-linux-gnu/qemu/block-foreign.so',) + refused: True}
    assert gate_resolve(tmp_path, context, dependent) == {
        ('/usr/lib/x86_64-linux-gnu/libforeign.so.1',) + refused: True,
        ('/usr/share/qemu/hppa-firmware64.img',) + refused: True,
        ('/usr/share/qemu/openbios-ppc',) + refused: True}
    for candidate in (independent, dependent):
        with pytest.raises(package.Invalid, match='ELF machine does not match amd64'):
            linkcheck.check(candidate, archive_context=context)


@needs_tools
def test_usr_share_is_no_blanket_skip(tmp_path):
    """Under /usr/share of an Architecture: all package, an ELF of the host's machine is still traced, and a
    file that only starts like ELF is still unusable: the rule is the foreign machine, not the place."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'missing.c').write_text('int missing(void) { return 1; }\n')
    (tmp_path / 'main.c').write_text('int missing(void);\nint main(void) { return missing(); }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / 'libmissing.so.1'), '-Wl,-soname,libmissing.so.1',
                    str(tmp_path / 'missing.c')], check=True)
    subprocess.run(['gcc', '-o', str(tmp_path / 'tool'), str(tmp_path / 'main.c'), str(tmp_path / 'libmissing.so.1')],
                   check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    candidate = deb(tmp_path / 'all', 'share-all', arch='all', depends='libc6', files={
        'usr/share/demo/tool': tmp_path / 'tool',
        'usr/share/qemu/truncated.img': b'\x7fELF\x01\x02\x01' + bytes(9)})
    found = gate_resolve(tmp_path, context, candidate)
    assert found.pop(('/usr/share/demo/tool', 'not found', 'libmissing.so.1')) is True
    assert found.pop(('/usr/share/demo/tool', 'undefined', 'missing')) is True
    assert [key[:2] for key in found] == [('/usr/share/qemu/truncated.img', 'loader error')], found
    assert next(iter(found))[2].startswith('unusable ELF: ')


def test_lane_255_probe_controls_unchanged(tmp_path):
    """The probe with a static program: loader_command accepts a native static program as static and refuses a foreign dynamic one."""
    import types
    cc = shutil.which('gcc')
    if not cc:
        pytest.skip('no C compiler')
    (tmp_path / 'control.c').write_text('int main(void) { return 0; }\n')
    exe = tmp_path / 'native-static'
    if subprocess.run([cc, '-static', '-O2', '-o', str(exe), str(tmp_path / 'control.c')]).returncode:
        pytest.skip('no static libc')
    qualified = types.SimpleNamespace(arch='amd64', root=tmp_path)
    command, static = linkcheck.loader_command(exe, tmp_path, qualified)
    assert static and command == ['/native-static']
    mutant = tmp_path / 'foreign-dynamic-negative'
    mutant.write_bytes(with_machine('/usr/bin/true', 40))
    with pytest.raises(package.Invalid, match='^ELF machine does not match amd64$'):
        linkcheck.loader_command(mutant, tmp_path, qualified)


@needs_tools
def test_static_pie_program_needs_no_loader(tmp_path):
    """qemu-user's programs are static-pie (ET_DYN, DF_1_PIE, no interpreter, no NEEDED) and its package depends
    on no libc: they start with no loader, like any static program. A library without NEEDED is still traced."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'main.c').write_text('int main(void) { return 0; }\n')
    (tmp_path / 'lib.c').write_text('int ext(void);\nint f(void) { return ext(); }\n')
    if subprocess.run(['gcc', '-static-pie', '-o', str(tmp_path / 'qemu-demo'), str(tmp_path / 'main.c')]).returncode:
        pytest.skip('no static-pie libc')
    subprocess.run(['gcc', '-shared', '-fPIC', '-nostdlib', '-o', str(tmp_path / 'libnoneeded.so'),
                    str(tmp_path / 'lib.c')], check=True)
    assert 'Flags: PIE' in subprocess.run(['readelf', '-d', '-W', str(tmp_path / 'qemu-demo')], capture_output=True,
                                          text=True, env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'}).stdout
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    static = deb(tmp_path / 'user', 'qemu-user-demo', files={'usr/bin/qemu-demo': tmp_path / 'qemu-demo'})
    library = deb(tmp_path / 'lib', 'noneeded-demo', depends='libc6',
                  files={'usr/lib/x86_64-linux-gnu/libnoneeded.so': tmp_path / 'libnoneeded.so'})
    assert gate_resolve(tmp_path, context, static) == {}
    assert linkcheck.check(static, previous_deb=static, archive_context=context) == []
    assert gate_resolve(tmp_path, context, library) == {('/usr/lib/x86_64-linux-gnu/libnoneeded.so', 'undefined', 'ext'): True}


def _recommends_case(tmp_path):
    """fltk1.4-games' shape: a game links a library its package only Recommends (Debian's rules send
    flpuzzle's GL libraries to Recommends with dpkg-shlibdeps -dRecommends); the library's package is in the archive."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'gl.c').write_text('int gl_window(void) { return 0; }\n')
    (tmp_path / 'puzzle.c').write_text('int gl_window(void);\nint main(void) { return gl_window(); }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / 'libdemo_gl.so.1'), '-Wl,-soname,libdemo_gl.so.1',
                    str(tmp_path / 'gl.c')], check=True)
    subprocess.run(['gcc', '-o', str(tmp_path / 'puzzle'), str(tmp_path / 'puzzle.c'), f'-L{tmp_path}', '-l:libdemo_gl.so.1'],
                   check=True)
    lib = deb(tmp_path / 'archive-debs', 'libdemo-gl1', depends='libc6',
              files={'usr/lib/x86_64-linux-gnu/libdemo_gl.so.1': tmp_path / 'libdemo_gl.so.1'})
    context = archive.Archive(signed_archive(tmp_path / 'archive', additional=[lib]), tmp_path / 'scratch', 'amd64')

    def game(version, recommends):
        return deb(tmp_path / f'games-{version}', 'demo-games', version, depends='libc6',
                   extra=f'Recommends: {recommends}\n' if recommends else '', files={'usr/games/puzzle': tmp_path / 'puzzle'})
    return context, game


def test_a_library_its_own_recommends_ships_resolves_with_a_note(tmp_path, capsys):
    context, game = _recommends_case(tmp_path)
    before, after = game('1', 'libdemo-gl1'), game('1+lc1', 'libdemo-gl1')
    notes = linkcheck.check(after, previous_deb=before, archive_context=context)
    assert any('resolved with its Recommends installed' in n and 'libdemo_gl.so.1 from libdemo-gl1' in n
               and '(this build)' in n for n in notes), notes
    assert any('(the previous build)' in n for n in notes), notes
    assert linkcheck.check(after, archive_context=context)        # no predecessor: the same narrow case


def test_a_library_no_relation_names_still_fails(tmp_path):
    context, game = _recommends_case(tmp_path)
    after = game('1+lc1', '')
    with pytest.raises(package.Invalid, match='not found libdemo_gl.so.1'):
        linkcheck.check(after, archive_context=context)
    before = game('1', '')
    with pytest.raises(package.Invalid, match='predecessor failed archive-qualified resolution'):
        linkcheck.check(after, previous_deb=before, archive_context=context)


def test_a_recommends_that_ships_another_library_does_not_help(tmp_path):
    """The Recommends must name the package that ships the missing library itself."""
    from lean.tests.archive_fixtures import deb
    context, game = _recommends_case(tmp_path)
    after = game('1+lc1', 'libxrandr2')
    with pytest.raises(package.Invalid, match='not found libdemo_gl.so.1'):
        linkcheck.check(after, archive_context=context)


def _runpath_case(tmp_path):
    """qt6-declarative-examples' shape : a plugin needs a library of its own package; the previous
    build could not find it (its library is in a directory its run path does not reach), the new build ships it where
    the run path reaches. `built(version, libdir)`: the package with the library in /usr/LIBDIR (a directory the loader searches only when it is a system library directory)."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'lib.c').write_text('int own_value(void) { return 7; }\n')
    (tmp_path / 'prog.c').write_text('int own_value(void);\nint main(void) { return own_value() == 7 ? 0 : 1; }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / 'libdemoown.so'), '-Wl,-soname,libdemoown.so',
                    str(tmp_path / 'lib.c')], check=True)
    (tmp_path / 'prog.c').write_text('int own_value(void);\nint plugin_value(void) { return own_value(); }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / 'libplug.so'), str(tmp_path / 'prog.c'),
                    f'-L{tmp_path}', '-ldemoown', '-Wl,-rpath,$ORIGIN/../lib'], check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')

    def built(version, libdir):
        return deb(tmp_path / f'own-{version}', 'demo-own', version, depends='libc6',
                   files={'usr/bin/libplug.so': tmp_path / 'libplug.so', f'usr/{libdir}/libdemoown.so': tmp_path / 'libdemoown.so'})
    return context, built


def test_a_library_the_previous_build_could_not_find_and_this_one_finds_is_a_note(tmp_path):
    context, built = _runpath_case(tmp_path)
    before, after = built('1', 'share/own/x86_64-linux-gnu'), built('1+lc1', 'lib/x86_64-linux-gnu')
    notes = linkcheck.check(after, previous_deb=before, archive_context=context)
    assert any('/usr/bin/libplug.so: the previous build could not find libdemoown.so; this build finds it' in n
               for n in notes), notes


def test_a_library_missing_in_both_builds_still_blocks(tmp_path):
    context, built = _runpath_case(tmp_path)
    before, after = built('1', 'share/own/x86_64-linux-gnu'), built('1+lc1', 'share/own/x86_64-linux-gnu')
    with pytest.raises(package.Invalid, match='predecessor failed archive-qualified resolution'):
        linkcheck.check(after, previous_deb=before, archive_context=context)
    with pytest.raises(package.Invalid, match='not found libdemoown.so'):
        linkcheck.check(after, archive_context=context)


def test_a_library_found_before_and_missing_now_still_blocks(tmp_path):
    context, built = _runpath_case(tmp_path)
    before, after = built('1', 'lib/x86_64-linux-gnu'), built('1+lc1', 'share/own/x86_64-linux-gnu')
    assert linkcheck.check(before, previous_deb=before, archive_context=context) == []
    with pytest.raises(package.Invalid, match='1 new not found: libdemoown.so'):
        linkcheck.check(after, previous_deb=before, archive_context=context)


def test_a_file_the_new_build_no_longer_ships_is_said_so_not_found(tmp_path):
    """The key of the predecessor's "not found" is also absent when the ELF file is gone: the note must not say the new
    build finds the library."""
    from lean.tests.archive_fixtures import deb
    context, built = _runpath_case(tmp_path)
    before = built('1', 'share/own/x86_64-linux-gnu')
    after = deb(tmp_path / 'own-gone', 'demo-own', '1+lc1', depends='libc6',
                files={'usr/lib/x86_64-linux-gnu/libdemoown.so': tmp_path / 'libdemoown.so'})
    notes = linkcheck.check(after, previous_deb=before, archive_context=context)
    assert any('/usr/bin/libplug.so: the previous build could not find libdemoown.so; this build no longer ships the file'
               in n for n in notes), notes
    assert not any('this build finds it' in n for n in notes), notes


def _plugin_case(tmp_path):
    """QEMU's shape: ui-gtk.so, a module in a private directory, calls QEMU functions that the
    qemu-system program loading it exports (--export-dynamic) and functions of ui-opengl.so, a module of another
    package in the same directory that QEMU loads first; the new build calls one more function of the program."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'host.c').write_text('int host_old(void) { return 1; }\nint host_new(void) { return 2; }\n'
                                     'int main(void) { return 0; }\n')
    (tmp_path / 'host-old.c').write_text('int host_old(void) { return 1; }\nint main(void) { return 0; }\n')
    (tmp_path / 'gl.c').write_text('int gl_old(void) { return 3; }\n')
    (tmp_path / 'ui1.c').write_text('int host_old(void);\nint gl_old(void);\nint ui(void) { return host_old() + gl_old(); }\n')
    (tmp_path / 'ui2.c').write_text('int host_old(void);\nint host_new(void);\nint gl_old(void);\n'
                                    'int ui(void) { return host_old() + host_new() + gl_old(); }\n')
    for out, src, flags in (('host', 'host.c', ['-rdynamic']), ('host-old', 'host-old.c', ['-rdynamic']),
                            ('ui1.so', 'ui1.c', ['-shared', '-fPIC']), ('ui2.so', 'ui2.c', ['-shared', '-fPIC']),
                            ('gl.so', 'gl.c', ['-shared', '-fPIC'])):
        subprocess.run(['gcc'] + flags + ['-o', str(tmp_path / out), str(tmp_path / src)], check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')

    def gui(version, module, where='usr/lib/x86_64-linux-gnu/demo/ui-gtk.so'):
        return deb(tmp_path / f'gui-{version}-{where.count("/")}', 'demo-gui', version, depends='libc6',
                   files={where: tmp_path / module})

    def host(version, program='host'):
        return deb(tmp_path / f'host-{version}-{program}', 'demo-system', version, depends='libc6',
                   files={'usr/bin/demo-system': tmp_path / program})

    def gl(version):
        return deb(tmp_path / f'gl-{version}', 'demo-modules-gl', version, depends='libc6',
                   files={'usr/lib/x86_64-linux-gnu/demo/ui-opengl.so': tmp_path / 'gl.so'})
    return context, gui, host, gl


def test_a_plugin_new_import_its_program_exports_is_a_note(tmp_path):
    context, gui, host, gl = _plugin_case(tmp_path)
    notes = linkcheck.check(gui('1+lc1', 'ui2.so'), previous_deb=gui('1', 'ui1.so'), archive_context=context,
                            siblings=[host('1+lc1'), gl('1+lc1')], previous_siblings=[gl('1')])
    assert any('/usr/lib/x86_64-linux-gnu/demo/ui-gtk.so: 1 new symbols left to the programs that load it' in n
               and 'host_new' in n and '/usr/bin/demo-system' in n for n in notes), notes


def test_a_plugin_new_import_without_its_program_still_blocks(tmp_path):
    context, gui, host, gl = _plugin_case(tmp_path)
    with pytest.raises(package.Invalid, match='1 new undefined: host_new'):
        linkcheck.check(gui('1+lc1', 'ui2.so'), previous_deb=gui('1', 'ui1.so'), archive_context=context)


def test_a_plugin_new_import_its_program_does_not_export_still_blocks(tmp_path):
    context, gui, host, gl = _plugin_case(tmp_path)
    with pytest.raises(package.Invalid, match='1 new undefined: host_new'):
        linkcheck.check(gui('1+lc1', 'ui2.so'), previous_deb=gui('1', 'ui1.so'), archive_context=context,
                        siblings=[host('1+lc1', 'host-old'), gl('1+lc1')], previous_siblings=[gl('1')])


def test_a_plugin_whose_old_imports_no_program_supplies_still_blocks(tmp_path):
    """Without the sibling module the program does not supply the plugin's earlier imports: it is not their host."""
    context, gui, host, gl = _plugin_case(tmp_path)
    with pytest.raises(package.Invalid, match='1 new undefined: host_new'):
        linkcheck.check(gui('1+lc1', 'ui2.so'), previous_deb=gui('1', 'ui1.so'), archive_context=context,
                        siblings=[host('1+lc1')])


def test_a_system_library_new_import_still_blocks_with_a_program(tmp_path):
    context, gui, host, gl = _plugin_case(tmp_path)
    where = 'usr/lib/x86_64-linux-gnu/libdemoui.so'
    with pytest.raises(package.Invalid, match='1 new undefined: host_new'):
        linkcheck.check(gui('1+lc1', 'ui2.so', where), previous_deb=gui('1', 'ui1.so', where), archive_context=context,
                        siblings=[host('1+lc1'), gl('1+lc1')], previous_siblings=[gl('1')])


def _plugin_library_case(tmp_path, linked=True):
    """The shape of QEMU's hw-usb-host.so: a module that names no library calls a function of a library (GLib's
    g_free) that the program loading it names, and the new build calls one more function of the program."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'lib.c').write_text('int lib_free(void) { return 4; }\n')
    (tmp_path / 'host.c').write_text('int lib_free(void);\nint host_old(void) { return 1; }\nint host_new(void) { return 2; }\n'
                                     'int main(void) { return %s; }\n' % ('lib_free() - 4' if linked else '0'))
    (tmp_path / 'usb1.c').write_text('int host_old(void);\nint lib_free(void);\nint usb(void) { return host_old() + lib_free(); }\n')
    (tmp_path / 'usb2.c').write_text('int host_old(void);\nint host_new(void);\nint lib_free(void);\n'
                                     'int usb(void) { return host_old() + host_new() + lib_free(); }\n')
    subprocess.run(['gcc', '-shared', '-fPIC', '-Wl,-soname,libdemofree.so.1', '-o', str(tmp_path / 'libdemofree.so.1'),
                    str(tmp_path / 'lib.c')], check=True)
    subprocess.run(['gcc', '-rdynamic', '-o', str(tmp_path / 'host'), str(tmp_path / 'host.c'), '-Wl,--as-needed',
                    str(tmp_path / 'libdemofree.so.1')], check=True)
    for out in ('usb1', 'usb2'):
        subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / f'{out}.so'), str(tmp_path / f'{out}.c')], check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')

    def common(version, module):
        return deb(tmp_path / f'common-{version}', 'demo-common', version, depends='libc6, demo-libfree',
                   files={'usr/lib/x86_64-linux-gnu/demo/hw-usb-host.so': tmp_path / module})
    library = deb(tmp_path / 'libfree', 'demo-libfree', '1', depends='libc6',
                  files={'usr/lib/x86_64-linux-gnu/libdemofree.so.1': tmp_path / 'libdemofree.so.1'})
    host = deb(tmp_path / 'host-deb', 'demo-system', '1+lc1', depends='libc6, demo-libfree',
               files={'usr/bin/demo-system': tmp_path / 'host'})
    return context, common, library, host


def test_a_plugin_whose_old_imports_come_from_a_library_its_program_names_is_a_note(tmp_path):
    context, common, library, host = _plugin_library_case(tmp_path)
    notes = linkcheck.check(common('1+lc1', 'usb2.so'), previous_deb=common('1', 'usb1.so'), archive_context=context,
                            siblings=[host, library], previous_siblings=[library])
    assert any('hw-usb-host.so: 1 new symbols left to the programs that load it' in n and 'host_new' in n for n in notes), notes


def test_a_plugin_whose_program_does_not_name_the_library_still_blocks(tmp_path):
    context, common, library, host = _plugin_library_case(tmp_path, linked=False)
    with pytest.raises(package.Invalid, match='1 new undefined: host_new'):
        linkcheck.check(common('1+lc1', 'usb2.so'), previous_deb=common('1', 'usb1.so'), archive_context=context,
                        siblings=[host, library], previous_siblings=[library])


def _second_interpreter_case(tmp_path, extra=''):
    """The shape of VTK for a second Python version: the new build adds a module that the previous one had for one
    interpreter only, and both leave the interpreter's functions to the process that loads them."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'one.c').write_text('int Py_Demo(void);\nint one(void) { return Py_Demo(); }\n')
    (tmp_path / 'two.c').write_text(f'int Py_Demo(void);\n{extra and f"int {extra}(void);"}\n'
                                    f'int two(void) {{ return Py_Demo(){extra and f" + {extra}()"}; }}\n')
    for name in ('one', 'two'):
        subprocess.run(['gcc', '-shared', '-fPIC', '-o', str(tmp_path / f'{name}.so'), str(tmp_path / f'{name}.c')], check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    where = 'usr/lib/x86_64-linux-gnu/'
    first = {where + 'libdemoPython3.14.so.1': tmp_path / 'one.so'}
    previous = deb(tmp_path / 'old', 'demo-python', '1', depends='libc6', files=first)
    new = deb(tmp_path / 'new', 'demo-python', '1+lc1', depends='libc6',
              files={**first, where + 'libdemoPython3.15.so.1': tmp_path / 'two.so'})
    return context, previous, new


def test_a_new_library_that_leaves_only_what_the_previous_ones_left_is_a_note(tmp_path):
    context, previous, new = _second_interpreter_case(tmp_path)
    notes = linkcheck.check(new, previous_deb=previous, archive_context=context)
    assert any('libdemoPython3.15.so.1: new in this build; 1 symbols left' in n and 'Py_Demo' in n for n in notes), notes


def test_a_new_library_with_an_open_symbol_of_its_own_still_blocks(tmp_path):
    context, previous, new = _second_interpreter_case(tmp_path, extra='forgotten')
    with pytest.raises(package.Invalid, match='new undefined: .*forgotten.*did not ship this file'):
        linkcheck.check(new, previous_deb=previous, archive_context=context)


def _octave_case(tmp_path):
    """Octave's shape: its functions are shared objects named `*.oct` in Octave's own directory (which ends in
    `-linux-gnu` without being a system library directory), built without Octave's libraries in NEEDED (Debian's octave
    11.3.0-1 too), so each leaves the program's symbols undefined; the program that loads them with dlopen() exports
    them. The control: a program under a name without `.so` that leaves a symbol undefined (linked against a library
    that defines it, shipped with one of the same name that does not) stays a program."""
    from lean.tests.archive_fixtures import signed_archive, deb
    (tmp_path / 'host.c').write_text('int host_old(void) { return 1; }\nint host_new(void) { return 2; }\n'
                                     'int main(void) { return 0; }\n')
    (tmp_path / 'f1.c').write_text('int host_old(void);\nint f(void) { return host_old(); }\n')
    (tmp_path / 'f2.c').write_text('int host_old(void);\nint host_new(void);\nint f(void) { return host_old() + host_new(); }\n')
    (tmp_path / 'full.c').write_text('int host_old(void) { return 1; }\n')
    (tmp_path / 'empty.c').write_text('int other(void) { return 0; }\n')
    (tmp_path / 'tool.c').write_text('int host_old(void);\nint main(void) { return host_old(); }\n')
    (tmp_path / 'full').mkdir()
    for out, src, flags in (('host', 'host.c', ['-rdynamic']), ('f1.oct', 'f1.c', ['-shared', '-fPIC']),
                            ('f2.oct', 'f2.c', ['-shared', '-fPIC']),
                            ('full/libtooldemo.so.1', 'full.c', ['-shared', '-fPIC', '-Wl,-soname,libtooldemo.so.1']),
                            ('libtooldemo.so.1', 'empty.c', ['-shared', '-fPIC', '-Wl,-soname,libtooldemo.so.1']),
                            ('tool', 'tool.c', [str(tmp_path / 'full/libtooldemo.so.1')])):
        subprocess.run(['gcc', '-o', str(tmp_path / out), str(tmp_path / src)] + flags, check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')
    where = 'usr/lib/x86_64-linux-gnu/octave/11.3.0/oct/x86_64-pc-linux-gnu/'
    made = {}

    def octave(version, function='f1.oct', tool=False):
        if (version, function, tool) not in made:
            files = {where + '__demo__.oct': tmp_path / function, 'usr/bin/octave-demo': tmp_path / 'host'}
            if tool:
                files['usr/bin/octave-tool'] = tmp_path / 'tool'
                files['usr/lib/x86_64-linux-gnu/libtooldemo.so.1'] = tmp_path / 'libtooldemo.so.1'
            made[(version, function, tool)] = deb(tmp_path / f'octave-{version}-{function}-{tool}', 'octave-demo', version,
                                                  depends='libc6', files=files)
        return made[(version, function, tool)]
    return context, octave, where + '__demo__.oct'


def test_an_octave_function_leaves_its_program_symbols_as_a_library_does(tmp_path):
    context, octave, function = _octave_case(tmp_path)
    assert linkcheck.shared_object(tmp_path / 'f1.oct')
    assert not linkcheck.shared_object(tmp_path / 'host') and not linkcheck.shared_object(tmp_path / 'tool')
    assert not linkcheck.system_library_dir('/' + function.rsplit('/', 1)[0])
    assert linkcheck.system_library_dir('/usr/lib/x86_64-linux-gnu') and linkcheck.system_library_dir('/lib64')
    notes = linkcheck.check(octave('1+lc1'), previous_deb=octave('1'), archive_context=context)
    assert not any('predecessor' in n for n in notes), notes
    notes = linkcheck.check(octave('1+lc1'), archive_context=context)
    assert any(f'/{function}: 1 symbols left to its program (no previous build to compare)' in n for n in notes), notes


def test_an_octave_function_new_import_its_program_exports_is_a_note(tmp_path):
    context, octave, function = _octave_case(tmp_path)
    notes = linkcheck.check(octave('1+lc1', 'f2.oct'), previous_deb=octave('1'), archive_context=context)
    assert any(f'/{function}: 1 new symbols left to the programs that load it' in n and 'host_new' in n
               and '/usr/bin/octave-demo' in n for n in notes), notes


def test_a_program_without_so_in_its_name_leaving_symbols_still_blocks(tmp_path):
    context, octave, function = _octave_case(tmp_path)
    with pytest.raises(package.Invalid, match='predecessor failed archive-qualified resolution: /usr/bin/octave-tool'):
        linkcheck.check(octave('1+lc1', tool=True), previous_deb=octave('1', tool=True), archive_context=context)
    with pytest.raises(package.Invalid, match='/usr/bin/octave-tool: undefined host_old'):
        linkcheck.check(octave('1+lc1', tool=True), archive_context=context)


def _program_symbol_case(tmp_path):
    """An installed program loads a same-SONAME library without its extension.

    Like PipeWire's JACK examples, it linked successfully against an implementation
    exporting the extension; its installed search path selects another one.
    """
    from lean.tests.archive_fixtures import deb
    for variant, symbols in [('full', ('old_extension', 'new_extension')),
                             ('old', ('old_extension',)), ('new', ('new_extension',))]:
        source = tmp_path / (variant + '.c')
        source.write_text(''.join('int ' + name + '(void) { return 7; }\n' for name in symbols))
        subprocess.run(['gcc', '-shared', '-fPIC', '-Wl,-soname,libextension.so',
                        '-o', str(tmp_path / (variant + '.so')), str(source)], check=True)
    for symbol in ('old_extension', 'new_extension'):
        source = tmp_path / (symbol + '.c')
        source.write_text(f'int {symbol}(void);\nint main(void) {{ return {symbol}() == 7 ? 0 : 1; }}\n')
        subprocess.run(['gcc', '-o', str(tmp_path / symbol), str(source), str(tmp_path / 'full.so'),
                        '-Wl,-rpath,$ORIGIN/../lib', '-Wl,-z,now'], check=True)
    context = archive.Archive(signed_archive(tmp_path / 'archive'), tmp_path / 'scratch', 'amd64')

    def built(version, library, symbol='old_extension'):
        files = {'usr/lib/libextension.so': tmp_path / (library + '.so')}
        if symbol:
            files['usr/bin/example'] = tmp_path / symbol
        return deb(tmp_path / ('symbol-' + version), 'demo-extension', version, depends='libc6', files=files)
    return context, built


def test_predecessor_program_undefined_symbol_resolved_is_a_note(tmp_path):
    context, built = _program_symbol_case(tmp_path)
    before, after = built('1', 'new'), built('1+lc1', 'full')
    notes = linkcheck.check(after, previous_deb=before, archive_context=context)
    assert '/usr/bin/example: the previous build left old_extension undefined; this build resolves it' in notes


def test_predecessor_program_symbol_undefined_in_both_still_blocks(tmp_path):
    context, built = _program_symbol_case(tmp_path)
    before, after = built('1', 'new'), built('1+lc1', 'new')
    with pytest.raises(package.Invalid) as caught:
        linkcheck.check(after, previous_deb=before, archive_context=context)
    assert str(caught.value) == ('predecessor failed archive-qualified resolution: '
                                '/usr/bin/example: undefined old_extension')


def test_resolved_predecessor_symbol_does_not_excuse_new_undefined_symbol(tmp_path):
    context, built = _program_symbol_case(tmp_path)
    before, after = built('1', 'new'), built('1+lc1', 'old', 'new_extension')
    with pytest.raises(package.Invalid, match='1 new undefined: new_extension'):
        linkcheck.check(after, previous_deb=before, archive_context=context)


def test_predecessor_undefined_symbol_in_removed_program_is_said_so(tmp_path):
    context, built = _program_symbol_case(tmp_path)
    before, after = built('1', 'new'), built('1+lc1', 'full', None)
    notes = linkcheck.check(after, previous_deb=before, archive_context=context)
    assert ('/usr/bin/example: the previous build left old_extension undefined; '
            'this build no longer ships the file') in notes
    assert not any('this build resolves it' in note for note in notes)


def test_a_program_whose_old_symbol_is_resolved_is_never_excused_as_a_plugin(tmp_path):
    """Another program of the package exports both the old and the new symbol (built with -rdynamic): the program that
    left the old one undefined is still a program, so its new undefined symbol blocks."""
    from lean.tests.archive_fixtures import deb
    context, built = _program_symbol_case(tmp_path)
    (tmp_path / 'host.c').write_text('int old_extension(void) { return 7; }\nint new_extension(void) { return 7; }\n'
                                     'int main(void) { return 0; }\n')
    subprocess.run(['gcc', '-rdynamic', '-o', str(tmp_path / 'host'), str(tmp_path / 'host.c')], check=True)
    before = built('1', 'new')
    after = deb(tmp_path / 'symbol-host', 'demo-extension', '1+lc1', depends='libc6',
                files={'usr/lib/libextension.so': tmp_path / 'old.so', 'usr/bin/example': tmp_path / 'new_extension',
                       'usr/bin/host': tmp_path / 'host'})
    with pytest.raises(package.Invalid, match='1 new undefined: new_extension'):
        linkcheck.check(after, previous_deb=before, archive_context=context)
