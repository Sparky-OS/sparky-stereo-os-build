#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/11/29
# Copyright 2026 under the GNU GPL3 License
"""translations-parity-test.py: red and green for translations-parity.py on fixture packages built here.

Builds, in a temporary folder, an edition package (lang/ files, a gettext catalogue, a Qt catalogue, a desktop file)
and a rebuilt KDE-like package (Original-Maintainer, a source whose patch adds one string beside an upstream one),
complete in every language; then breaks one thing at a time and requires the checker to exit 1 and name it, and to exit
0 again on the complete set. Needs dpkg-deb, msgfmt and Qt 6's lconvert (qt6-l10n-tools)."""
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
CHECKER = HERE / 'translations-parity.py'
LANGS = ['pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW']
LCONVERT = next((p for p in ('/usr/lib/qt6/bin/lconvert', shutil.which('lconvert') or '') if p and os.path.exists(p)),
                None)

# (English, translation per language); %1 and & are kept in each
TEXT = {
    'Enable 3D': {'pl': 'Włącz 3D', 'pt_BR': 'Ativar 3D', 'fr': 'Activer la 3D', 'de': '3D aktivieren',
                  'es': 'Activar 3D', 'ja': '3D を有効にする', 'ko': '3D 사용', 'zh_CN': '启用 3D', 'zh_TW': '啟用 3D'},
    'Depth of %1 pixels': {'pl': 'Głębia %1 pikseli', 'pt_BR': 'Profundidade de %1 pixels',
                           'fr': 'Profondeur de %1 pixels', 'de': 'Tiefe von %1 Pixeln',
                           'es': 'Profundidad de %1 píxeles', 'ja': '%1 ピクセルの奥行き', 'ko': '%1 픽셀 깊이',
                           'zh_CN': '%1 像素深度', 'zh_TW': '%1 像素深度'},
    '&Swap left and right eyes': {'pl': '&Zamień lewe i prawe oko', 'pt_BR': '&Trocar os olhos esquerdo e direito',
                                  'fr': '&Échanger les yeux gauche et droit', 'de': 'Linkes und rechtes Auge &tauschen',
                                  'es': '&Intercambiar los ojos izquierdo y derecho', 'ja': '左右の目を入れ替える(&S)',
                                  'ko': '왼쪽과 오른쪽 눈 바꾸기(&S)', 'zh_CN': '交换左右眼(&S)', 'zh_TW': '交換左右眼(&S)'},
}
UPSTREAM = {'Open File': {'pl': 'Otwórz plik', 'pt_BR': 'Abrir arquivo', 'fr': 'Ouvrir un fichier',
                          'de': 'Datei öffnen', 'ja': 'ファイルを開く', 'ko': '파일 열기', 'zh_CN': '打开文件',
                          'zh_TW': '開啟檔案'}}


def po(entries, lang):
    out = ['msgid ""', 'msgstr ""', '"Content-Type: text/plain; charset=UTF-8\\n"', '']
    for en, tr in entries.items():
        if lang in tr:
            out += [f'msgid "{en}"', f'msgstr "{tr[lang]}"', '']
    return '\n'.join(out) + '\n'


def ts(entries, lang):
    msgs = ''.join(f'<message><source>{en.replace("&", "&amp;")}</source><translation>'
                   f'{tr[lang].replace("&", "&amp;")}</translation></message>' for en, tr in entries.items() if lang in tr)
    return (f'<?xml version="1.0" encoding="utf-8"?><!DOCTYPE TS><TS version="2.1" language="{lang}">'
            f'<context><name>Stereo</name>{msgs}</context></TS>')


def build(root, name, version, files, control_extra=''):
    tree = root / f'{name}-tree'
    shutil.rmtree(tree, ignore_errors=True)
    for rel, data in files.items():
        p = tree / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data if isinstance(data, bytes) else data.encode('utf-8'))
    (tree / 'DEBIAN').mkdir(parents=True, exist_ok=True)
    (tree / 'DEBIAN/control').write_text(
        f'Package: {name}\nVersion: {version}\nArchitecture: all\nMaintainer: Daniel Ramos (Capitain Jack) '
        f'<Capitain_Jack@yahoo.com>\n{control_extra}Description: fixture\n fixture\n', encoding='utf-8')
    deb = root / 'stage' / f'{name}_{version}_all.deb'
    deb.parent.mkdir(exist_ok=True)
    subprocess.run(['dpkg-deb', '--root-owner-group', '-Zxz', '-b', str(tree), str(deb)], check=True,
                   capture_output=True)
    return deb


def own_package(root, break_what=None):
    files = {'usr/share/doc/sparky-stereo-fixture/copyright':
             'Files: *\nCopyright: 2026 Daniel Ramos (Capitain Jack)\nLicense: GPL-3+\n'}
    en_lang = 'LOCAL1="Enable 3D"\nLOCAL2="Depth of %s pixels"\n'
    files['usr/share/sparky/sparky-stereo-fixture/en'] = en_lang
    for lg in LANGS:
        text = (f'LOCAL1="{TEXT["Enable 3D"][lg]}"\n'
                f'LOCAL2="{TEXT["Depth of %1 pixels"][lg].replace("%1", "%s")}"\n')
        if break_what == 'lang-es' and lg == 'es':
            text = text.split('\n')[0] + '\n'
        files[f'usr/share/sparky/sparky-stereo-fixture/{lg}'] = text
    entries = {k: dict(v) for k, v in TEXT.items()}
    if break_what == 'mo-es':
        del entries['Enable 3D']['es']
    if break_what == 'placeholder':
        entries['Depth of %1 pixels']['fr'] = 'Profondeur de pixels'
    if break_what == 'accelerator':
        entries['&Swap left and right eyes']['es'] = 'Intercambiar los ojos izquierdo y derecho'
    if break_what == 'english':
        entries['&Swap left and right eyes']['pl'] = '&Swap left and right eyes'
    tmp = root / 'po'
    tmp.mkdir(exist_ok=True)
    for lg in LANGS:
        (tmp / f'{lg}.po').write_text(po(entries, lg), encoding='utf-8')
        mo = tmp / f'{lg}.mo'
        subprocess.run(['msgfmt', '-o', str(mo), str(tmp / f'{lg}.po')], check=True)
        files[f'usr/share/locale/{lg}/LC_MESSAGES/sparky-stereo-fixture.mo'] = mo.read_bytes()
        qentries = {k: dict(v) for k, v in TEXT.items()}
        if break_what == 'qm-es' and lg == 'es':
            del qentries['Enable 3D']['es']
        (tmp / f'{lg}.ts').write_text(ts(qentries, lg), encoding='utf-8')
        qm = tmp / f'fixture_{lg}.qm'
        subprocess.run([LCONVERT, '-i', str(tmp / f'{lg}.ts'), '-o', str(qm)], check=True)
        files[f'usr/share/sparky-stereo-fixture/translations/fixture_{lg}.qm'] = qm.read_bytes()
    region = {'en': 'en-US', 'pl': 'pl-PL', 'pt_BR': 'pt-BR', 'fr': 'fr-FR', 'de': 'de-DE', 'es': 'es-ES', 'ja': 'ja-JP',
              'ko': 'ko-KR', 'zh_CN': 'zh-CN', 'zh_TW': 'zh-TW'}
    for lg, code in region.items():
        text = 'Menu="Enable 3D"\n' if lg == 'en' else f'Menu="{TEXT["Enable 3D"][lg]}"\n'
        if not (break_what == 'region-es' and lg == 'es'):
            text += 'Help="Depth"\n'
        files[f'usr/share/obs/plugins/fixture/locale/{code}.ini'] = text
    desktop = '[Desktop Entry]\nType=Application\nName=Stereo Fixture\nComment=Enable 3D\n'
    for lg in LANGS:
        if not (break_what == 'desktop-es' and lg == 'es'):
            desktop += f'Comment[{lg}]={TEXT["Enable 3D"][lg]}\nName[{lg}]=Stereo Fixture\n'
    files['usr/share/applications/sparky-stereo-fixture.desktop'] = desktop
    return build(root, 'sparky-stereo-fixture', '1.0', files)


def rebuilt_package(root, break_what=None):
    """A KDE-like source: upstream's catalogue has 'Open File' in every language but Spanish (KDE's business, not
    counted), and the edition's patch adds 'Enable 3D' in every language."""
    entries = dict(UPSTREAM)
    ours = {'Enable 3D': dict(TEXT['Enable 3D'])}
    if break_what == 'rebuilt-es':
        del ours['Enable 3D']['es']
    files = {'usr/share/doc/fixtureplayer/copyright': 'Files: *\nCopyright: 2026 KDE\nLicense: GPL-2+\n'}
    tmp = root / 'po2'
    tmp.mkdir(exist_ok=True)
    patch = []
    for lg in LANGS:
        both = {**entries, **ours}
        (tmp / f'{lg}.po').write_text(po(both, lg), encoding='utf-8')
        mo = tmp / f'{lg}.mo'
        subprocess.run(['msgfmt', '-o', str(mo), str(tmp / f'{lg}.po')], check=True)
        files[f'usr/share/locale/{lg}/LC_MESSAGES/fixtureplayer.mo'] = mo.read_bytes()
        if lg in TEXT['Enable 3D']:
            patch += [f'--- a/po/{lg}/fixtureplayer.po', f'+++ b/po/{lg}/fixtureplayer.po', '@@ -10,0 +11,3 @@',
                      '+', '+msgid "Enable 3D"', f'+msgstr "{TEXT["Enable 3D"][lg]}"']
    deb = build(root, 'fixtureplayer', '1.0-1+stereo3d1', files, 'Source: fixtureplayer\n'
                'Original-Maintainer: Debian Qt/KDE Maintainers <debian-qt-kde@lists.debian.org>\n')
    src = root / 'src'
    shutil.rmtree(src, ignore_errors=True)
    (src / 'debian/patches').mkdir(parents=True)
    (src / 'debian/patches/series').write_text('fixtureplayer-stereo.po.patch\n')
    (src / 'debian/patches/fixtureplayer-stereo.po.patch').write_text('\n'.join(patch) + '\n', encoding='utf-8')
    tar = root / 'stage' / 'fixtureplayer_1.0-1+stereo3d1.debian.tar.xz'
    with tarfile.open(tar, 'w:xz') as t:
        t.add(src / 'debian', arcname='debian')
    (root / 'stage' / 'fixtureplayer_1.0-1+stereo3d1.dsc').write_text(
        'Format: 3.0 (quilt)\nSource: fixtureplayer\nVersion: 1.0-1+stereo3d1\nFiles:\n'
        ' 00000000000000000000000000000000 1 fixtureplayer_1.0-1+stereo3d1.debian.tar.xz\n', encoding='utf-8')
    return deb


def run(root, expect, must_name=()):
    tree = root / 'no-tree'
    tree.mkdir(exist_ok=True)
    out = subprocess.run([sys.executable, '-I', str(CHECKER), '--stage', str(root / 'stage'), '--tree', str(tree),
                          '--recipes', str(tree), '--faults', str(root / 'faults.tsv')], capture_output=True, text=True)
    faults = (root / 'faults.tsv').read_text(encoding='utf-8') if (root / 'faults.tsv').exists() else ''
    text = out.stdout + out.stderr + faults
    ok = out.returncode == expect and all(n in text for n in must_name)
    return ok, out.returncode, text


def main():
    if not LCONVERT:
        print('ERROR: Qt 6 lconvert is needed (qt6-l10n-tools)')
        return 2
    cases = [
        (None, 0, ()),
        ('lang-es', 1, ('es\tsparky-stereo-fixture', 'LOCAL2', 'lang:usr/share/sparky/sparky-stereo-fixture/*')),
        ('mo-es', 1, ('mo:sparky-stereo-fixture', 'es lacks 1')),
        ('qm-es', 1, ('qm:usr/share/sparky-stereo-fixture/translations/fixture', 'es lacks 1')),
        ('desktop-es', 1, ('desktop:usr/share/applications/sparky-stereo-fixture.desktop', 'es lacks')),
        ('placeholder', 1, ('fr\tsparky-stereo-fixture', 'placeholders')),
        ('accelerator', 1, ('es\tsparky-stereo-fixture', 'accelerator')),
        ('english', 1, ('pl\tsparky-stereo-fixture', 'left in English')),
        ('rebuilt-es', 1, ('mo:fixtureplayer', 'es lacks 1')),
        ('region-es', 1, ('lang:usr/share/obs/plugins/fixture/locale/*.ini', 'es lacks 1')),
    ]
    failed = 0
    with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR')) as t:
        for what, expect, names in cases:
            root = Path(t, what or 'complete')
            root.mkdir()
            own_package(root, what)
            rebuilt_package(root, what)
            ok, rc, text = run(root, expect, names)
            print(f'{"PASS" if ok else "FAIL"} {what or "complete set"}: exit {rc} (expected {expect})')
            if not ok:
                failed += 1
                print(text[-3000:])
            if what is None and 'Open File' in text:
                print('FAIL complete set: an upstream string was counted as ours')
                failed += 1
    print(f'{len(cases) - failed} of {len(cases)} cases pass')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
