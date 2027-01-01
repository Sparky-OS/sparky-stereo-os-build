#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""The scanning guide as local pages: render ten Markdown files with their figures, check the ten pages.

    guide.py render SOURCE_DIR OUT_DIR     guide.<code>.md -> guide.<code>.html, one per language, and the
                                           figure files once (graphics/*.svg, pictures/*), the same for all ten
    guide.py check  SOURCE_DIR OUT_DIR [--catalog Guide.h] [--labels CATALOG_DIR]

A page has its style inline and loads its own figures, from the two folders beside it, and nothing else: no
script, no font and no address fetched when it opens (its Content-Security-Policy says so too). A figure is an
image line and, on the next line, its caption in *emphasis*; captions.json and pictures.json hold every
figure's caption and alternative text in the ten languages, and the check fails on a page that lacks a figure,
its caption or its alternative text, on a text that differs from them, on a figure out of the English page's
order and on a file the pages name that is not beside them. The only outside addresses are the
credit links of allowed-links.txt, and the check fails the build on any other, on a page that is
missing or empty, on a page without one of the four credit links (each by its address) or whose credit
names are not in the list item of their link, on a page whose headings, list items, links, bold and code
differ in number from its Markdown source, on bold that does not close, on a wrong language or a missing or
changed Content-Security-Policy, on a source that differs from SHA256SUMS and, given the program's catalog,
on a page whose title is not the label of the program's entry and on a source that does not name the program's
controls as the session language the page is for shows them: every bolded name is looked up in the whole catalog
(all headers, and the edition's Polish forms), and a bolded phrase that is no control stands in bold-phrases.json.
Captions and alternative texts have no bold: figure-controls.json lists the program's names each figure's texts say,
every language's text must say them as its session shows them, and a name of two words or more that the English
text says and the list lacks is a fault.

A stereo picture (.pns, a full side-by-side pair marked by PNG's sTER chunk) is shown as one clean view, the left
one, which render cuts from the pair into <name>-left-view.png; the picture is a link to the marked pair, installed
beside it unchanged. A pair without the mark, with another eye order than left first or of an odd width stops the build.
"""
import argparse
import functools
import hashlib
import html
import io
import json
import re
import shutil
import struct
import sys
from html.parser import HTMLParser
from pathlib import Path

# The ten languages of the edition (required-languages), with the program's catalog slot for each.
LANGUAGES = {
    'en': 'EN', 'pl': None, 'pt-BR': 'PT', 'fr': 'FR', 'de': 'DE', 'es': 'ES',
    'ja': 'JA', 'ko': 'KO', 'zh-CN': 'ZH_HANS', 'zh-TW': 'ZH_HANT',
}
# Polish is not a language of the program (it has the edition's Polish additions over English): its title is
# the catalog's guide_title_pl text.
CREDIT = 'https://www.youtube.com/watch?v=QW8ec3qquHA'   # Andrey Lebrov's video
# Olli Huttunen's three parts: each is required by its address, and each sits in a list item that names him.
HUTTUNEN = ['https://www.youtube.com/watch?v=VeHQKk8t67o', 'https://www.youtube.com/watch?v=iUB1Fcrrpeg',
            'https://www.youtube.com/watch?v=YavvhW2p7cI']
REQUIRED_LINKS = [CREDIT] + HUTTUNEN
MIN_BYTES = 4000

STYLE = '''
:root { color-scheme: light dark; --fg: #1d1f23; --bg: #ffffff; --muted: #555b66; --rule: #d5d9e0; --code: #eef0f4; --link: #0b57b0; }
@media (prefers-color-scheme: dark) { :root { --fg: #e6e8ec; --bg: #17191d; --muted: #a3a9b5; --rule: #343842; --code: #23262d; --link: #8ab8ff; } }
html { background: var(--bg); }
body { margin: 0; color: var(--fg); background: var(--bg); font: 1.0625rem/1.65 system-ui, "Segoe UI", "Noto Sans", "Noto Sans CJK JP", "Noto Sans CJK KR", "Noto Sans CJK SC", "Noto Sans CJK TC", sans-serif; }
main { max-width: 46rem; margin: 0 auto; padding: 1.5rem 1.25rem 4rem; }
h1 { font-size: 1.8rem; line-height: 1.25; margin: 1rem 0 1.25rem; }
h2 { font-size: 1.3rem; line-height: 1.3; margin: 2.2rem 0 .6rem; padding-top: .8rem; border-top: 1px solid var(--rule); }
p, ul, ol { margin: .75rem 0; }
li { margin: .35rem 0; }
code { font: .95em ui-monospace, "DejaVu Sans Mono", Menlo, Consolas, monospace; background: var(--code); border-radius: .25rem; padding: .05em .3em; }
a { color: var(--link); }
a:visited { color: var(--link); }
figure { margin: 1.5rem 0; }
figure a { display: block; }
figure img { display: block; width: 100%; height: auto; }
figcaption { margin: .5rem 0 0; font-size: .95rem; line-height: 1.5; color: var(--muted); }
'''

CSP = "default-src 'none'; img-src 'self' file:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"


FIGURE = re.compile(r'<p><img src="([^"]+)" alt="([^"]*)" />\n<em>(.*?)</em></p>', re.S)
FIGURE_DONE = re.compile(r'<figure>.*?</figure>', re.S)
FIGURE_PATH = re.compile(r'(?:graphics|pictures)/[A-Za-z0-9.-]+')


def figure_texts(source):
    """{file name: {'alt': {code: text}, 'caption': {code: text}}}, drawings first, as the two data files hold them."""
    texts = {}
    for name in ('captions.json', 'pictures.json'):
        texts.update(json.loads((source / name).read_text(encoding='utf-8')))
    return texts


def png_size(data):
    return int.from_bytes(data[16:20], 'big'), int.from_bytes(data[20:24], 'big')


def size_of(path):
    """Width and height the page reserves for a figure, read from the file (a PNG header, or an SVG's viewBox)."""
    data = path.read_bytes()
    if data[:8] == b'\x89PNG\r\n\x1a\n':
        return png_size(data)
    box = re.search(rb'viewBox="0 0 (\d+) (\d+)"', data)
    if not box:
        raise SystemExit(f'{path}: neither a PNG nor an SVG with a viewBox')
    return int(box[1]), int(box[2])


def left_view(path):
    """The left-eye view of a marked pair, as PNG bytes. PNG Extensions 1.4.0, 3.6: sTER stands before the first IDAT;
    1 is "diverging-fuse layout", the left-eye image at the left; the right one starts on a column divisible by eight."""
    return cut_left(path.name, path.read_bytes())


@functools.lru_cache(maxsize=None)   # each of the ten pages asks for it
def cut_left(name, data):
    from PIL import Image
    at, modes = 8, []
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise SystemExit(f'{name}: not a PNG')
    while at + 8 <= len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        if kind == b'IDAT':
            break
        if kind == b'sTER':
            modes.append(data[at + 8:at + 8 + size])
        at += size + 12
    if not modes:
        raise SystemExit(f'{name}: no sTER chunk before the picture data: the pair is not marked, so no view is cut from it')
    if modes != [b'\x01']:
        raise SystemExit(f'{name}: the sTER chunk is {", ".join(m.hex() or "empty" for m in modes)}, not 01 (left eye at the left)')
    width, height = png_size(data)
    padding = 15 - (width - 1) % 16
    if width % 2 or padding > 7:
        raise SystemExit(f'{name}: {width} pixels wide: two views of one width with the second on a column divisible by eight do not fit')
    out = io.BytesIO()
    Image.open(io.BytesIO(data)).convert('RGB').crop((0, 0, (width - padding) // 2, height)).save(out, 'PNG', optimize=True)
    return out.getvalue()


def shown_path(path):
    """The file a page shows for a figure: the figure itself, or the one view cut from a stereo picture."""
    return path[:-4] + '-left-view.png' if path.endswith('.pns') else path


def markdown(text):
    from markdown_it import MarkdownIt
    # commonmark rules, raw HTML switched off: a stray tag in a translation is text, never markup
    return MarkdownIt('commonmark', {'html': False}).render(text)


def page(code, text, source):
    def figure(m):
        path = source / m[1]
        if not FIGURE_PATH.fullmatch(m[1]) or not path.is_file():
            raise SystemExit(f'guide.{code}.md: the figure {m[1]} is not in the sources')
        width, height = png_size(left_view(path)) if m[1].endswith('.pns') else size_of(path)
        image = f'<img src="{shown_path(m[1])}" alt="{m[2]}" width="{width}" height="{height}">'
        if m[1].endswith('.pns'):
            image = f'<a href="{m[1]}">{image}</a>'
        return f'<figure>{image}<figcaption>{m[3]}</figcaption></figure>'
    body = FIGURE.sub(figure, markdown(text))
    if '<img src="' in FIGURE_DONE.sub('', body):
        raise SystemExit(f'guide.{code}.md: an image line without its caption line under it')
    titles = re.findall(r'<h1>(.*?)</h1>', body, re.S)
    if len(titles) != 1:
        raise SystemExit(f'guide.{code}.md: expected one title, found {len(titles)}')
    title = html.unescape(re.sub(r'<[^>]+>', '', titles[0]))
    body = re.sub(r'<a href="(https://[^"]+)"', r'<a href="\1" rel="noopener noreferrer"', body)
    return (f'<!DOCTYPE html>\n<html lang="{code}">\n<head>\n<meta charset="utf-8">\n'
            f'<meta http-equiv="Content-Security-Policy" content="{CSP}">\n'
            '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
            '<meta name="color-scheme" content="light dark">\n'
            f'<title>{html.escape(title)}</title>\n<style>{STYLE}</style>\n</head>\n'
            f'<body>\n<main>\n{body}</main>\n</body>\n</html>\n')


def figure_paths(source):
    """The figures in the English page's order, as the paths a page names them by."""
    return re.findall(r'^!\[[^\]]*\]\(([^)]+)\)$', (source / 'guide.en.md').read_text(encoding='utf-8'), re.M)


def render(source, out):
    out.mkdir(parents=True, exist_ok=True)
    for code in LANGUAGES:
        md = source / f'guide.{code}.md'
        if not md.is_file():
            raise SystemExit(f'the guide source for {code} is missing: {md}')
        (out / f'guide.{code}.html').write_text(page(code, md.read_text(encoding='utf-8'), source), encoding='utf-8')
    for name in sorted(figure_paths(source)):
        (out / name).parent.mkdir(exist_ok=True)
        shutil.copyfile(source / name, out / name)
        (out / name).chmod(0o644)
        if name.endswith('.pns'):
            (out / shown_path(name)).write_bytes(left_view(source / name))
            (out / shown_path(name)).chmod(0o644)
    print(f'rendered {len(LANGUAGES)} pages and {len(figure_paths(source))} figure files into {out}')


class Walk(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.tags, self.links, self.h1, self.in_h1, self.bad = [], [], [], False, []
        self.items = []        # (text, links) of every list item, innermost last
        self._stack = []
        self.text = []         # text outside <code>
        self._code = 0
        self.html_lang = None
        self.csp = None
        self.figures = []      # [src, alt, caption, link around it] of every image, in the page's order
        self._link = ''
        self._caption = False

    def handle_starttag(self, tag, attrs):
        self.tags.append(tag)
        if tag == 'h1':
            self.in_h1 = True
        if tag == 'li':
            self._stack.append(([], []))
        if tag == 'code':
            self._code += 1
        values = dict(attrs)
        if tag == 'a':
            self._link = values.get('href') or ''
        if tag == 'img':
            self.figures.append([values.get('src') or '', values.get('alt') or '', '', self._link])
        if tag == 'figcaption':
            self._caption = True
        if tag == 'html':
            self.html_lang = values.get('lang')
        if tag == 'meta' and (values.get('http-equiv') or '').lower() == 'content-security-policy':
            self.csp = values.get('content')
        for name, value in attrs:
            if name == 'href' and tag == 'a':
                self.links.append(value or '')
                for _, links in self._stack:
                    links.append(value or '')
            elif tag == 'img' and name == 'src':
                continue       # compared with the figures the page must have
            elif name in ('src', 'srcset', 'action', 'data', 'poster', 'formaction', 'ping', 'background') or name.startswith('on'):
                self.bad.append(f'<{tag} {name}>')

    def handle_endtag(self, tag):
        if tag == 'a':
            self._link = ''
        if tag == 'h1':
            self.in_h1 = False
        if tag == 'figcaption':
            self._caption = False
        if tag == 'code' and self._code:
            self._code -= 1
        if tag == 'li' and self._stack:
            text, links = self._stack.pop()
            self.items.append((''.join(text), links))

    def handle_data(self, data):
        if self.in_h1:
            self.h1.append(data)
        if self._caption and self.figures:
            self.figures[-1][2] += data
        if not self._code:
            self.text.append(data)
        for text, _ in self._stack:
            text.append(data)


def source_counts(markdown_text):
    """Headings, list items, links, bold and code of a Markdown source, counted by the converter itself."""
    from markdown_it import MarkdownIt
    counts = {'headings': 0, 'list items': 0, 'links': 0, 'bold': 0, 'code': 0, 'figures': 0}

    def walk(tokens):
        for t in tokens:
            counts['headings'] += t.type == 'heading_open'
            counts['list items'] += t.type == 'list_item_open'
            counts['links'] += t.type == 'link_open'
            counts['bold'] += t.type == 'strong_open'
            counts['code'] += t.type == 'code_inline'
            counts['figures'] += t.type == 'image'
            counts['links'] += t.type == 'image' and t.attrs['src'].endswith('.pns')   # one view, linked to its pair
            if t.children:
                walk(t.children)
    walk(MarkdownIt('commonmark', {'html': False}).parse(markdown_text))
    return counts


def page_counts(walk):
    tags = walk.tags
    return {'headings': sum(tags.count(f'h{n}') for n in range(1, 7)), 'list items': tags.count('li'),
            'links': tags.count('a'), 'bold': tags.count('strong'), 'code': tags.count('code'), 'figures': tags.count('figure')}


def labels(catalog_dir):
    """The program's own control names: {name: {slot: text}} for the six the guide tells a person to find, and
    the edition's Polish forms (the program has no Polish: they stand over its English)."""
    catalog_dir = Path(catalog_dir)
    found = {}
    for name, header in (('enable', 'Stereo.h'), ('resolution', 'Stereo.h'), ('display_settings', 'Stereo.h'),
                         ('menu_file', 'Gui.h'), ('menu_view', 'Gui.h'), ('menu_open_splat', 'Gui.h')):
        text = (catalog_dir / header).read_text(encoding='utf-8')
        block = re.search(r'SS_MSG\(' + name + r',(.*?)\);', text, re.S)
        if not block:
            raise SystemExit(f'{header}: no {name} message')
        found[name] = dict(re.findall(r'\b([A-Z_]+)\("((?:[^"\\]|\\.)*)"\)', block.group(1)))
        polish = re.search(r'inline constexpr auto ' + name + r'_pl\s*=\s*\S*with_polish\(' + name + r',\s*"((?:[^"\\]|\\.)*)"\)', text)
        if polish:
            found[name]['PL'] = polish.group(1)
    return found


def control_problems(source, catalog_dir):
    """Each source must name the six controls as the session language of its page shows them. The Polish page is
    read in a Polish session: the program is English with the edition's Polish over three of its labels."""
    found, problems = labels(catalog_dir), []
    for code, slot in LANGUAGES.items():
        md = (source / f'guide.{code}.md').read_text(encoding='utf-8')
        for name, slots in found.items():
            expected = slots['PL'] if slot is None and 'PL' in slots else slots['EN' if slot is None else slot]
            expected = expected.rstrip('.…')
            if expected not in md:
                problems.append(f'guide.{code}.md: the control "{expected}" ({name}) is not named as the program shows it')
            if slot is None and 'PL' in slots and slots['EN'].rstrip('.…') in md:
                problems.append(f'guide.{code}.md: names "{slots["EN"]}" ({name}), which a Polish session does not show')
    return problems


STRING = r'"(?:[^"\\]|\\.)*"'


@functools.lru_cache(maxsize=None)
def catalog(catalog_dir):
    """Every message of the program, from every header: {(header, name): {slot: text}}, 'PL' for the edition's Polish."""
    def text(literals):
        return ''.join(x[1:-1] for x in re.findall(STRING, literals)).replace('\\"', '"').replace('\\n', '\n')
    messages = {}
    for header in sorted(Path(catalog_dir).glob('*.h')):
        source = header.read_text(encoding='utf-8')
        for name, body in re.findall(r'^SS_MSG\((\w+),(.*?)\);[ \t]*$', source, re.S | re.M):
            messages[(header.name, name)] = {slot: text(lits) for slot, lits in
                                             re.findall(r'\b([A-Z_]+)\(((?:\s*' + STRING + r')+)\s*\)', body)}
        for name, lits in re.findall(r'constexpr auto \w+_pl\s*=\s*\S*with_polish\(\s*(\w+)\s*,\s*((?:' + STRING + r'\s*)+)\)', source):
            if (header.name, name) not in messages:
                raise SystemExit(f'{header.name}: a Polish form of {name}, which this header does not define')
            messages[(header.name, name)]['PL'] = text(lits)
    if not messages:
        raise SystemExit(f'{catalog_dir}: no messages')
    return messages


# The two plot names the program writes itself, in every language (GuiApp.cpp, the menu of the Metrics plot).
UNTRANSLATED = {'PSNR', 'SSIM'}


def plain(name):
    return re.sub(r'\s+', ' ', name).strip().rstrip('.…').strip()


def shown_names(messages, code):
    """What a session in the page's language shows: a message (its Polish form in a Polish session, never the
    English one it stands over) and the words before a value in a line such as "Cameras: {0} - points: {1}"."""
    slot, names = LANGUAGES[code] or 'EN', set(UNTRANSLATED)
    for texts in messages.values():
        shown = texts['PL'] if code == 'pl' and 'PL' in texts else texts.get(slot, '')
        names.add(plain(shown))
        if '{' in shown:
            names.update(plain(x) for x in re.findall(r'([^\W\d_][^:：{}()（）,，.;-]*?)\s?[:：]\s?\{\d\}', shown))
    names.discard('')
    return names


def bolded(markdown_text):
    """(line, text) of every bold run of a Markdown source."""
    from markdown_it import MarkdownIt
    found = []
    for block in MarkdownIt('commonmark', {'html': False}).parse(markdown_text):
        if block.type != 'inline':
            continue
        line, run = block.map[0] + 1, None
        for t in block.children:
            if t.type == 'strong_open':
                run = ''
            elif t.type == 'strong_close':
                found.append((line, run))
                run = None
            elif run is not None:
                run += t.content
            if t.type == 'softbreak':
                line += 1
    return found


def bold_problems(source, catalog_dir):
    """Every bolded name of every page, each step of a "File > ..." path on its own, against the whole catalog.
    A preset is shown as "label (its name on the command line)"."""
    messages, problems, seen = catalog(catalog_dir), [], 0
    phrases = json.loads((source / 'bold-phrases.json').read_text(encoding='utf-8'))
    for code in LANGUAGES:
        names, listed = shown_names(messages, code), set(phrases[code])
        for line, run in bolded((source / f'guide.{code}.md').read_text(encoding='utf-8')):
            if run in listed:
                continue
            for part in run.split(' > '):
                seen += 1
                preset = re.fullmatch(r'(.+) \([a-z0-9-]+\)', part)
                if plain(part) not in names and not (preset and plain(preset[1]) in names):
                    problems.append(f'guide.{code}.md line {line}: "{part}" is not a name a session in its language shows')
    return problems, seen


def figure_name_problems(source, catalog_dir):
    """The program's names in captions and alternative texts: figure-controls.json holds {figure: {'caption': [...],
    'alt': [...]}}, each name as "Header.h:message"; a page's text must hold what its session shows for that message."""
    messages, problems, seen = catalog(catalog_dir), [], 0
    listed, texts = json.loads((source / 'figure-controls.json').read_text(encoding='utf-8')), figure_texts(source)
    for figure in sorted(set(listed) - set(texts)):
        problems.append(f'figure-controls.json: {figure} is no figure of the guide')
    # English names of two words or more, capitalised as controls are: long ones first, so a name inside another is not taken twice
    several = sorted({plain(t.get('EN', '')) for t in messages.values() if re.fullmatch(r'[A-Z][^{}\n]* [^{}\n]+', plain(t.get('EN', '')))}, key=len, reverse=True)
    several.remove('Spirula Studio')   # the program itself
    several = re.compile(r'(?<!\w)(?:' + '|'.join(map(re.escape, several)) + r')(?!\w)')
    for figure, kinds in texts.items():
        for kind in ('caption', 'alt'):
            wanted = []
            for name in listed.get(figure, {}).get(kind, []):
                message = messages.get(tuple(name.split(':')))
                if message is None:
                    problems.append(f'figure-controls.json: {figure}: no message {name}')
                else:
                    wanted.append(message)
            for code, slot in LANGUAGES.items():
                for message in wanted:
                    seen += 1
                    shown = plain((message['PL'] if slot is None and 'PL' in message else message.get(slot or 'EN', '')).split('{')[0])
                    if not shown or shown not in kinds[kind][code]:
                        problems.append(f'{figure}: the {code} {kind} does not say "{shown}" ({plain(message["EN"])}) as its session shows it')
            rest = kinds[kind]['en']
            for shown in sorted((plain(m['EN']) for m in wanted), key=len, reverse=True):
                rest = rest.replace(shown, '\0')
            for name in dict.fromkeys(several.findall(rest)):
                problems.append(f'{figure}: the English {kind} says "{name}", a name of the program that figure-controls.json does not list')
    return problems, seen


def catalog_titles(path):
    """The program's guide_title in each language, read from its catalog header."""
    text = Path(path).read_text(encoding='utf-8')
    block = re.search(r'SS_MSG\(guide_title,(.*?)\);', text, re.S)
    if not block:
        raise SystemExit(f'{path}: no guide_title message')
    titles = dict(re.findall(r'\b([A-Z_]+)\("((?:[^"\\]|\\.)*)"\)', block.group(1)))
    polish = re.search(r'guide_title_pl\s*=\s*\S*with_polish\(guide_title,\s*"((?:[^"\\]|\\.)*)"\)', text)
    if polish:
        titles['PL'] = polish.group(1)
    return titles


def check(source, out, catalog=None, labels_dir=None):
    problems = []
    allowed = {line.strip() for line in (source / 'allowed-links.txt').read_text().split() if line.strip()}
    for address in REQUIRED_LINKS:
        if address not in allowed:
            problems.append(f'allowed-links.txt does not hold the credit link {address}')
    names = more = 0
    if labels_dir:
        problems.extend(control_problems(source, labels_dir))
        bold, names = bold_problems(source, labels_dir)
        problems.extend(bold)
        figure_names, more = figure_name_problems(source, labels_dir)
        problems.extend(figure_names)
    texts, wanted = figure_texts(source), figure_paths(source)
    if sorted(Path(p).name for p in wanted) != sorted(texts):
        problems.append('the figures of the English page are not the ones captions.json and pictures.json describe')
    for path in wanted:
        if not (out / path).is_file() or (source / path).is_file() and (out / path).read_bytes() != (source / path).read_bytes():
            problems.append(f'{path}: the figure is not beside the pages, or differs from its source')
        elif path.endswith('.pns') and (not (out / shown_path(path)).is_file() or (out / shown_path(path)).read_bytes() != left_view(out / path)):
            problems.append(f'{shown_path(path)}: not the left view of {path}')
    sums = source / 'SHA256SUMS'
    if not sums.is_file():
        problems.append('SHA256SUMS of the sources is missing')
    else:
        for line in sums.read_text().splitlines():
            digest, name = line.split(None, 1)
            f = source / name.strip()
            if not f.is_file() or hashlib.sha256(f.read_bytes()).hexdigest() != digest:
                problems.append(f'{name.strip()}: the source differs from SHA256SUMS (the recipe does not edit the guide)')
    titles = catalog_titles(catalog) if catalog else {}
    for code, slot in LANGUAGES.items():
        name = out / f'guide.{code}.html'
        if not name.is_file():
            problems.append(f'{name.name}: the page is missing')
            continue
        text = name.read_text(encoding='utf-8')
        if len(text.encode()) < MIN_BYTES:
            problems.append(f'{name.name}: the page is empty or cut short ({len(text.encode())} bytes)')
            continue
        walk = Walk()
        walk.feed(text)
        for tag in ('script', 'link', 'iframe', 'object', 'embed', 'form', 'video', 'audio', 'source', 'base', 'svg'):
            if tag in walk.tags:
                problems.append(f'{name.name}: a <{tag}> would load or run something')
        if walk.bad:
            problems.append(f'{name.name}: {", ".join(walk.bad)} would load or run something')
        # a stereo picture is shown by its one view, inside a link to the pair, and counts as the pair's figure
        views = {shown_path(p): p for p in wanted}
        shown = [views.get(f[0], f[0]) for f in walk.figures]
        for src, _, _, link in walk.figures:
            pair = views.get(src, '')
            if link != (pair if pair.endswith('.pns') else ''):
                problems.append(f'{name.name}: the figure {src} is a link to "{link}"' if link else
                                f'{name.name}: the figure {src} is no link to its stereo picture {pair}')
            if src.endswith('.pns'):
                problems.append(f'{name.name}: the figure {src} shows both views side by side')
        for path in wanted:
            if path not in shown:
                problems.append(f'{name.name}: the figure {path} is not on the page')
        for path in shown:
            if path not in wanted:
                problems.append(f'{name.name}: <img src="{path}"> is not a figure of the guide')
        if sorted(shown) == sorted(wanted) and shown != wanted:
            problems.append(f'{name.name}: the figures are not in the order of the English page')
        for (_, alt, caption, _), path in zip(walk.figures, shown):
            for kind, text_shown in (('alternative text', alt), ('caption', caption)):
                want = texts.get(Path(path).name, {}).get('alt' if kind[0] == 'a' else 'caption', {}).get(code)
                if not text_shown.strip():
                    problems.append(f'{name.name}: the figure {path} has no {kind}')
                elif want is not None and text_shown != want:
                    problems.append(f'{name.name}: the {kind} of {path} is not the one its data file holds')
        if re.search(r'@import|url\s*\(|@font-face', text):
            problems.append(f'{name.name}: the style loads something')
        for link in walk.links:
            if link not in allowed and link not in [p for p in wanted if p.endswith('.pns')]:
                problems.append(f'{name.name}: an address that is not a credit link: {link}')
        for address in re.findall(r'(?:https?://|//|www\.)[^\s"\'<>)]+', text):
            if address not in allowed:
                problems.append(f'{name.name}: an address that is not a credit link: {address}')
        for address in REQUIRED_LINKS:
            if address not in walk.links:
                problems.append(f'{name.name}: the credit link {address} is not there')
        for address, person in [(CREDIT, 'Lebrov')] + [(a, 'Huttunen') for a in HUTTUNEN]:
            if address in walk.links and not any(address in links and person in item for item, links in walk.items):
                problems.append(f'{name.name}: {person} is not named in the list item of the credit link {address}')
        if walk.html_lang != code:
            problems.append(f'{name.name}: the language is declared as "{walk.html_lang}", not "{code}"')
        if walk.csp != CSP:
            problems.append(f'{name.name}: the Content-Security-Policy is missing or changed ({walk.csp!r})')
        if '**' in ''.join(walk.text):
            problems.append(f'{name.name}: bold that does not close (a literal ** is on the page)')
        md = source / f'guide.{code}.md'
        if md.is_file():
            want, have = source_counts(md.read_text(encoding='utf-8')), page_counts(walk)
            for kind in want:
                if want[kind] != have[kind]:
                    problems.append(f'{name.name}: {have[kind]} {kind} on the page, {want[kind]} in its Markdown source')
        title = re.sub(r'\s+', ' ', ''.join(walk.h1)).strip()
        if len(walk.h1) == 0 or not title:
            problems.append(f'{name.name}: no title')
        elif catalog:
            slot_name = slot if slot else 'PL'
            if titles.get(slot_name) != title:
                problems.append(f'{name.name}: the title "{title}" is not the program entry label "{titles.get(slot_name)}"')
    for extra in sorted(out.glob('guide.*.html')):
        if extra.name[6:-5] not in LANGUAGES:
            problems.append(f'{extra.name}: a page of a language the edition does not list')
    for problem in problems:
        print('guide check: ' + problem, file=sys.stderr)
    if problems:
        raise SystemExit(f'guide check: {len(problems)} problem(s); the build stops')
    print(f'guide check: {len(LANGUAGES)} pages with {len(wanted)} figures each, no address but the {len(allowed)} credit links' +
          (', every title is its entry label' if catalog else '') +
          (f', every one of the {names} bolded names and {more} names in captions and alternative texts is one its session language shows' if labels_dir else ''))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('command', choices=['render', 'check'])
    ap.add_argument('source', type=Path)
    ap.add_argument('out', type=Path)
    ap.add_argument('--catalog')
    ap.add_argument('--labels')
    a = ap.parse_args()
    render(a.source, a.out) if a.command == 'render' else check(a.source, a.out, a.catalog, a.labels)


if __name__ == '__main__':
    main()
