#!/usr/bin/python3
"""The removal scripts with the installer's helper gone: test-removal.py, as root in a disposable container without sparky-stereo-apt.
Every script ends 0 and deletes nothing, and says one sentence only where a model is left, in the language the helper would choose."""
import importlib.util, json, os, subprocess, sys, tempfile
from pathlib import Path
sys.dont_write_bytecode = True
if os.geteuid() or not Path('/.dockerenv').exists() or Path('/usr/lib/sparky-stereo-apt').exists(): raise SystemExit('Run only as root in a disposable container without sparky-stereo-apt')
P = Path(__file__).resolve().parent.parent; D = P / 'debian'; H = P.parent / 'sparky-stereo-apt/install-downloads'
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
removal = load('removal', D / 'removal.py'); words = json.loads((H / 'models/messages.json').read_text())
os.environ['SPARKY_INSTALL_DOWNLOADS_LANG'] = str(H / 'lang'); helper = load('helper', H / 'sparky_install_downloads.py')
FOLDER = '/var/lib/spirula-studio/models'; MODEL = 'spirula-studio-model-romav2-0-1'; STATE = Path('/var/lib/sparky-install-models'); VARIABLES = ('LANGUAGE', 'LC_ALL', 'LC_MESSAGES', 'LANG')
temp = Path(tempfile.mkdtemp())
scripts = {name: temp / name for name in (MODEL, 'spirula-studio')}
for name, path in scripts.items(): path.write_text(removal.script(name, FOLDER, words, name == 'spirula-studio')); path.chmod(0o755)
def run(name, *args, **variables):
    env = {k: v for k, v in os.environ.items() if k not in VARIABLES}; env.update(variables, DPKG_MAINTSCRIPT_PACKAGE=name, DEBIAN_FRONTEND='noninteractive', PERL_BADLANG='0')
    r = subprocess.run([scripts[name], *args], env=env, capture_output=True, text=True); return r.returncode, r.stdout, r.stderr
for name in scripts: assert run(name, 'purge', LANG='C') == (0, '', ''), 'a purge with no model left says something: %s %r' % (name, run(name, 'purge', LANG='C'))
model = Path(FOLDER) / 'romav2.0.1.pt'; model.parent.mkdir(parents=True); model.write_bytes(b'x'); (STATE / 'receipts').mkdir(parents=True); (STATE / 'consents').mkdir()
receipt = STATE / 'receipts' / (MODEL + '.json'); receipt.write_text(json.dumps(dict(package=MODEL, group='spirula-studio', root=FOLDER, files=[model.name]), indent=2)); consent = STATE / 'consents' / (MODEL + '.json'); consent.write_text('{}')
cases = [dict(LANG=x) for x in ('C', 'C.UTF-8', 'POSIX', 'en_GB.UTF-8', 'pl_PL.UTF-8', 'pt_BR.UTF-8', 'pt_PT.UTF-8', 'fr_CA', 'de_AT.UTF-8@euro', 'es_MX.UTF-8', 'ja_JP.UTF-8', 'ko_KR.UTF-8', 'zh_CN.UTF-8', 'zh_SG', 'zh_TW.UTF-8', 'zh_HK.UTF-8', 'zh_MO', 'it_IT.UTF-8', 'de', 'zh', '')]
cases += [{}, dict(LANG='pl_PL.UTF-8', LC_MESSAGES='fr_FR.UTF-8'), dict(LANG='pl_PL.UTF-8', LC_ALL='de_DE.UTF-8', LC_MESSAGES='fr_FR.UTF-8'), dict(LANGUAGE='it:ko:de', LANG='pl_PL.UTF-8'), dict(LANGUAGE='it', LANG='es_ES.UTF-8'),
          dict(LANGUAGE='en:de', LANG='de_DE.UTF-8'), dict(LANGUAGE='it:ja_JP', LANG='C'), dict(LANGUAGE='*', LANG='fr_FR.UTF-8'), dict(LC_ALL='', LANG='ko_KR.UTF-8')]
seen = set()
for case in cases:
    for k in VARIABLES: os.environ.pop(k, None)
    os.environ.update(case); code = helper.language(); seen.add(code)
    for name in scripts:
        want = (0, '', words[code]['left'].format(package=name, folder=FOLDER) + '\n'); got = run(name, 'purge', **case); assert got == want, (case, code, got, want)
assert seen == set(words), 'a language without a row: %s' % (set(words) - seen)
for name in scripts:
    for action in ('remove', 'upgrade', 'abort-install'): assert run(name, action, LANG='C') == (0, '', ''), (name, action)
confmodule = Path('/usr/share/debconf/confmodule'); aside = confmodule.with_name('aside'); confmodule.rename(aside)
for name in scripts: assert run(name, 'purge', LANG='C') == (0, '', words['en']['left'].format(package=name, folder=FOLDER) + '\n'), 'without debconf: ' + name
aside.rename(confmodule)
assert model.read_bytes() == b'x' and receipt.is_file() and consent.is_file(), 'something was deleted'
print('removal scripts without the helper: 2 scripts, %d settings of the session, %d languages, exit 0, one sentence, nothing deleted' % (len(cases), len(seen)))
