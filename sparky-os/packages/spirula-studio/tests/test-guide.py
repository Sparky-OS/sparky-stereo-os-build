#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""The guide's build step and its check, each failure proved: python3 tests/test-guide.py [Guide.h of the program]."""
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
TOOL = HERE / 'debian/guide.py'
SOURCES = HERE / 'debian/guide'
CATALOG = sys.argv[1] if len(sys.argv) > 1 else None
LABELS = str(Path(CATALOG).parent) if CATALOG else None
failures = []


def run(*args):
    return subprocess.run([sys.executable, '-I', str(TOOL), *args], capture_output=True, text=True)


def expect_ok(name, p):
    print(('PASS ' if p.returncode == 0 else 'FAIL ') + name)
    if p.returncode:
        failures.append(name)
        print(p.stderr)


def expect_fail(name, p, words):
    ok = p.returncode != 0 and words in p.stderr
    print(('PASS ' if ok else 'FAIL ') + name + (' (' + words + ')' if ok else ''))
    if not ok:
        failures.append(name)
        print('exit', p.returncode, p.stderr)


def luminance(hexcolour):
    c = [int(hexcolour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [v / 12.92 if v <= .03928 else ((v + .055) / 1.055) ** 2.4 for v in c]
    return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]


def ratio(a, b):
    x, y = sorted((luminance(a), luminance(b)), reverse=True)
    return (x + .05) / (y + .05)


with tempfile.TemporaryDirectory(prefix='sg907c-guide-') as tmp:
    tmp = Path(tmp)
    good = tmp / 'good'
    expect_ok('render: ten pages from the ten sources', run('render', str(SOURCES), str(good)))
    check = ['check', str(SOURCES), str(good)] + (['--catalog', CATALOG, '--labels', LABELS] if CATALOG else [])
    expect_ok('check: the ten pages pass' + (' with the program catalog' if CATALOG else ' (no catalog given: titles not compared)'), run(*check))
    pages = sorted(good.glob('guide.*.html'))
    print('PASS ten pages' if len(pages) == 10 else 'FAIL ten pages')
    if len(pages) != 10:
        failures.append('ten pages')

    def mutated(name, change, words, source=None):
        d = tmp / name
        shutil.copytree(good, d)
        s = source or SOURCES
        if source is None:
            change(d)
        else:
            change(s)
        args = ['check', str(s), str(d)] + (['--catalog', CATALOG, '--labels', LABELS] if CATALOG else [])
        expect_fail(name, run(*args), words)

    def drop(d): (d / 'guide.ko.html').unlink()
    def empty(d): (d / 'guide.fr.html').write_text('')
    def foreign(d):
        f = d / 'guide.de.html'
        f.write_text(f.read_text().replace('</main>', '<p><a href="https://example.org/x">x</a></p></main>'))
    def plain(d):
        f = d / 'guide.es.html'
        f.write_text(f.read_text().replace('</main>', '<p>see https://example.org/guide</p></main>'))
    def script(d):
        f = d / 'guide.ja.html'
        f.write_text(f.read_text().replace('</main>', '<script>1</script></main>'))
    def picture(d):
        f = d / 'guide.pl.html'
        f.write_text(f.read_text().replace('</main>', '<img src="x.png"></main>'))
    def font(d):
        f = d / 'guide.en.html'
        f.write_text(f.read_text().replace('</style>', '@import url(x.css);</style>'))
    def nocredit(d):
        f = d / 'guide.zh-CN.html'
        f.write_text(f.read_text().replace('QW8ec3qquHA', 'AAAAAAAAAAA'))
    def extra(d): shutil.copy(d / 'guide.en.html', d / 'guide.it.html')
    mutated('missing page', drop, 'guide.ko.html: the page is missing')
    mutated('empty page', empty, 'guide.fr.html: the page is empty')
    mutated('foreign link', foreign, 'example.org')
    mutated('foreign address in the text', plain, 'example.org')
    mutated('script', script, 'script')
    mutated('a picture the guide does not have', picture, '<img src="x.png"> is not a figure of the guide')
    mutated('style that loads', font, 'the style loads something')
    mutated('credit link replaced', nocredit, 'the credit link https://www.youtube.com/watch?v=QW8ec3qquHA is not there')
    mutated('page of a language not listed', extra, 'guide.it.html')
    def edit(code, old, new, count=1):
        def change(d):
            f = d / f'guide.{code}.html'
            text = f.read_text()
            assert old in text, (code, old)
            f.write_text(text.replace(old, new, count))
        return change

    credit = {'Lebrov': 'QW8ec3qquHA', 'Huttunen part 1': 'VeHQKk8t67o', 'Huttunen part 2': 'iUB1Fcrrpeg', 'Huttunen part 3': 'YavvhW2p7cI'}
    for who, ident in credit.items():
        def unlink(d, ident=ident):
            f = d / 'guide.en.html'
            text, n = re.subn(r'<a href="https://www\.youtube\.com/watch\?v=' + ident + r'"[^>]*>', '<a>', f.read_text())
            assert n == 1
            f.write_text(text)
        mutated(f'credit link of {who} removed (the name stays as text)', unlink, f'the credit link https://www.youtube.com/watch?v={ident} is not there')
    mutated('Lebrov not named beside his link', edit('de', "Andrey Lebrov", "Andrey L."), 'Lebrov is not named in the list item')
    mutated('Huttunen not named beside his links', edit('fr', "Olli Huttunen", "Olli H."), 'Huttunen is not named in the list item')
    mutated('bold that does not close', edit('ko', '</main>', '<p>**3D 사용</p></main>'), 'bold that does not close')
    mutated('a list item lost', edit('es', '<li>', '', 1), 'list items on the page')
    mutated('a heading turned into a paragraph', edit('pt-BR', '<h2>', '<p>', 1), 'headings on the page')
    def cut(d):
        f = d / 'guide.zh-TW.html'
        text = f.read_text()
        f.write_text(text[: int(len(text) * 0.6)])
        assert len(f.read_bytes()) > 4000
    mutated('a page cut short above 4000 bytes', cut, 'in its Markdown source')
    mutated('wrong language declared', edit('de', '<html lang="de">', '<html lang="en">'), 'the language is declared as "en", not "de"')
    mutated('Content-Security-Policy removed', edit('ja', '<meta http-equiv="Content-Security-Policy"', '<meta name="x"'), 'Content-Security-Policy is missing or changed')
    mutated('Content-Security-Policy loosened', edit('fr', "default-src 'none'", "default-src *"), 'Content-Security-Policy is missing or changed')
    mutated('an on... attribute', edit('en', '<p>', '<p onclick="x">', 1), 'would load or run something')
    for tag, snippet in (('iframe', '<iframe></iframe>'), ('object', '<object></object>'), ('form', '<form></form>'), ('base', '<base>'), ('svg', '<svg></svg>'),
                         ('embed', '<embed>'), ('video', '<video></video>'), ('audio', '<audio></audio>'), ('link', '<link>'), ('source', '<source>')):
        mutated(f'a <{tag}>', edit('pl', '</main>', snippet + '</main>'), f'a <{tag}> would load or run something')
    mutated('a src attribute', edit('tr' if False else 'ko', '<p>', '<p src="x">', 1), 'would load or run something')
    mutated('a srcset attribute', edit('ja', '<p>', '<p srcset="x">', 1), 'would load or run something')
    mutated('a url( in the style', edit('de', '</style>', 'p{background:url(x.png)}</style>'), 'the style loads something')
    mutated('an @font-face in the style', edit('es', '</style>', '@font-face{font-family:x}</style>'), 'the style loads something')
    # the figures: each page has every one, in the English page's order, with its caption and alternative text
    def figure(code, name, change):
        def edit_page(d):
            f = d / f'guide.{code}.html'
            text = f.read_text()
            m = re.search(r'<figure><img src="[^"]*' + re.escape(name) + r'".*?</figure>', text, re.S)
            assert m, (code, name)
            f.write_text(text.replace(m[0], change(m[0])))
        return edit_page
    mutated('a drawing removed from one page', figure('ko', '04-orbit-three-rings.svg', lambda x: ''), 'guide.ko.html: the figure graphics/04-orbit-three-rings.svg is not on the page')
    mutated('a picture removed from one page', figure('en', '06-images-comparison.png', lambda x: ''), 'guide.en.html: the figure pictures/06-images-comparison.png is not on the page')
    mutated('a caption removed', figure('ja', '08-splats-and-sh-balance.svg', lambda x: re.sub(r'<figcaption>.*?</figcaption>', '<figcaption></figcaption>', x, flags=re.S)),
            'guide.ja.html: the figure graphics/08-splats-and-sh-balance.svg has no caption')
    mutated('an alternative text removed', figure('de', '01-workflow-six-steps.svg', lambda x: re.sub(r' alt="[^"]*"', '', x)),
            'guide.de.html: the figure graphics/01-workflow-six-steps.svg has no alternative text')
    mutated('a caption in another language', figure('pl', '09-compare-and-floaters.svg', lambda x: re.sub(r'<figcaption>.*?</figcaption>', '<figcaption>1: Photograph.</figcaption>', x, flags=re.S)),
            'guide.pl.html: the caption of graphics/09-compare-and-floaters.svg is not the one its data file holds')
    def swapped(d):
        f = d / 'guide.fr.html'
        text = f.read_text()
        a, b = '02-lighting-even-vs-hard.svg', '03-shutter-sharp-vs-blur.svg'
        f.write_text(text.replace(a, '@').replace(b, a).replace('@', b))
    mutated('two figures in each other\'s place', swapped, 'guide.fr.html: the figures are not in the order of the English page')
    mutated('a figure from an address', edit('es', 'src="graphics/01-', 'src="https://example.org/01-'), 'example.org')
    mutated('a figure file the package lacks', lambda d: (d / 'graphics/05-parallax-and-overlap.svg').unlink(), 'graphics/05-parallax-and-overlap.svg: the figure is not beside the pages')
    mutated('a figure file changed', lambda d: (d / 'pictures/01-first-window.png').write_bytes(b'x'), 'pictures/01-first-window.png: the figure is not beside the pages, or differs')
    def unrendered(name, code, old, new, words):
        src = tmp / ('render-' + name.replace(' ', '-'))
        shutil.copytree(SOURCES, src)
        f = src / f'guide.{code}.md'
        text = f.read_text()
        assert old in text, (code, old)
        f.write_text(text.replace(old, new, 1))
        expect_fail(name, run('render', str(src), str(tmp / 'never')), words)
    unrendered('a page names a file the sources lack', 'zh-CN', '(graphics/02-', '(graphics/99-', 'guide.zh-CN.md: the figure graphics/99-lighting-even-vs-hard.svg is not in the sources')
    unrendered('an image line without a caption line', 'pt-BR', '.svg)\n*', '.svg)\n', 'guide.pt-BR.md: an image line without its caption line')
    # the program's own control names, as the session language of the page shows them
    def source_edit(code, old, new):
        def change(src):
            f = src / f'guide.{code}.md'
            text = f.read_text()
            assert old in text, (code, old)
            f.write_text(text.replace(old, new))
        return change
    def with_source(name, change, words):
        src = tmp / ('src-' + name.replace(' ', '-'))
        shutil.copytree(SOURCES, src)
        change(src)
        if CATALOG:
            expect_fail(name, run('check', str(src), str(good), '--labels', LABELS), words)
        else:
            print('NOT RUN ' + name + ': no catalog given')
    with_source('Polish page names a control a Polish session does not show', source_edit('pl', 'Włącz 3D', 'Enable 3D'), 'guide.pl.md: the control "Włącz 3D" (enable)')
    with_source('Polish page keeps the English control', source_edit('pl', 'Ustawienia ekranu', 'Display Settings'), 'which a Polish session does not show')
    with_source('Japanese page names another label', source_edit('ja', 'ディスプレイ設定', '画面設定'), 'guide.ja.md: the control "ディスプレイ設定" (display_settings)')
    with_source('Polish page names a menu entry in English that the session shows in Polish', source_edit('pl', 'Otwórz przykład...', 'Open an example...'), 'guide.pl.md line 8: "Open an example..." is not a name')
    with_source('a bolded name outside the six', source_edit('en', '**Floater suppression**', '**Floater removal**'), '"Floater removal" is not a name a session in its language shows')
    with_source('one step of a menu path', source_edit('fr', '**Affichage > ', '**Vue > '), '"Vue" is not a name')
    with_source('a preset named otherwise', source_edit('ko', '(centered-object)**', '(centered-object)x**'), 'is not a name a session in its language shows')
    with_source('a phrase that is no control and is not listed', source_edit('es', '**Versión corta:**', '**Resumen breve:**'), '"Resumen breve:" is not a name')
    with_source('German page names another label', source_edit('de', 'Anzeigeeinstellungen', 'Bildschirmeinstellungen'), 'guide.de.md: the control "Anzeigeeinstellungen"')
    if CATALOG:
        bad = tmp / 'Guide.h'
        bad.write_text(Path(CATALOG).read_text().replace('Eine Szene für Spirula Studio aufnehmen', 'Eine andere Überschrift'))
        d = tmp / 'title'
        shutil.copytree(good, d)
        expect_fail('title differs from the entry label', run('check', str(SOURCES), str(d), '--catalog', str(bad)), 'is not the program entry label')
    else:
        print('NOT RUN title differs from the entry label: no catalog given')
    # a source edited after the sums were taken
    src = tmp / 'src'
    shutil.copytree(SOURCES, src)
    (src / 'guide.en.md').write_text((src / 'guide.en.md').read_text() + '\nA changed sentence.\n')
    expect_fail('source differs from SHA256SUMS', run('check', str(src), str(good)), 'guide.en.md: the source differs')

    # readable on a light and on a dark desktop: measured contrast of the page's own colours
    css = pages[0].read_text()
    light = dict(re.findall(r'--(\w+): (#[0-9a-f]{6})', css.split('@media')[0]))
    dark = dict(re.findall(r'--(\w+): (#[0-9a-f]{6})', css.split('@media')[1].split('}')[0]))
    for scheme, v in (('light', light), ('dark', dark)):
        for fg, bg, floor in (('fg', 'bg', 7.0), ('link', 'bg', 4.5), ('fg', 'code', 4.5), ('muted', 'bg', 4.5)):
            r = ratio(v[fg], v[bg])
            ok = r >= floor
            print(('PASS ' if ok else 'FAIL ') + f'contrast {scheme} {fg} on {bg}: {r:.1f} (floor {floor})')
            if not ok:
                failures.append(f'contrast {scheme} {fg}/{bg}')

if failures:
    print(f'{len(failures)} failed: ' + ', '.join(failures))
    sys.exit(1)
print('all rows passed')
