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
    check = ['check', str(SOURCES), str(good)] + (['--catalog', CATALOG] if CATALOG else [])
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
        args = ['check', str(s), str(d)] + (['--catalog', CATALOG] if CATALOG else [])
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
    mutated('picture', picture, 'img')
    mutated('style that loads', font, 'the style loads something')
    mutated('credit link replaced', nocredit, "credit and link")
    mutated('page of a language not listed', extra, 'guide.it.html')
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
