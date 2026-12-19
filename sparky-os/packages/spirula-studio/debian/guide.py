#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""The scanning guide as self-contained pages: render ten Markdown files, check the ten pages.

    guide.py render SOURCE_DIR OUT_DIR     guide.<code>.md -> guide.<code>.html, one per language
    guide.py check  SOURCE_DIR OUT_DIR [--catalog Guide.h] [--labels CATALOG_DIR]

A page has its style inline and nothing else to load: no script, no font, no picture and no address
fetched when it opens (its Content-Security-Policy says so too). The only outside addresses are the
credit links of allowed-links.txt, and the check fails the build on any other, on a page that is
missing or empty, on a page without one of the four credit links (each by its address) or whose credit
names are not in the list item of their link, on a page whose headings, list items, links, bold and code
differ in number from its Markdown source, on bold that does not close, on a wrong language or a missing or
changed Content-Security-Policy, on a source that differs from SHA256SUMS and, given the program's catalog,
on a page whose title is not the label of the program's entry and on a source that does not name the program's
controls as the session language the page is for shows them.
"""
import argparse
import hashlib
import html
import re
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
'''

CSP = "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"


def markdown(text):
    from markdown_it import MarkdownIt
    # commonmark rules, raw HTML switched off: a stray tag in a translation is text, never markup
    return MarkdownIt('commonmark', {'html': False}).render(text)


def page(code, text):
    body = markdown(text)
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


def render(source, out):
    out.mkdir(parents=True, exist_ok=True)
    for code in LANGUAGES:
        md = source / f'guide.{code}.md'
        if not md.is_file():
            raise SystemExit(f'the guide source for {code} is missing: {md}')
        (out / f'guide.{code}.html').write_text(page(code, md.read_text(encoding='utf-8')), encoding='utf-8')
    print(f'rendered {len(LANGUAGES)} pages into {out}')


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

    def handle_starttag(self, tag, attrs):
        self.tags.append(tag)
        if tag == 'h1':
            self.in_h1 = True
        if tag == 'li':
            self._stack.append(([], []))
        if tag == 'code':
            self._code += 1
        values = dict(attrs)
        if tag == 'html':
            self.html_lang = values.get('lang')
        if tag == 'meta' and (values.get('http-equiv') or '').lower() == 'content-security-policy':
            self.csp = values.get('content')
        for name, value in attrs:
            if name == 'href' and tag == 'a':
                self.links.append(value or '')
                for _, links in self._stack:
                    links.append(value or '')
            elif name in ('src', 'srcset', 'action', 'data', 'poster', 'formaction', 'ping', 'background') or name.startswith('on'):
                self.bad.append(f'<{tag} {name}>')

    def handle_endtag(self, tag):
        if tag == 'h1':
            self.in_h1 = False
        if tag == 'code' and self._code:
            self._code -= 1
        if tag == 'li' and self._stack:
            text, links = self._stack.pop()
            self.items.append((''.join(text), links))

    def handle_data(self, data):
        if self.in_h1:
            self.h1.append(data)
        if not self._code:
            self.text.append(data)
        for text, _ in self._stack:
            text.append(data)


def source_counts(markdown_text):
    """Headings, list items, links, bold and code of a Markdown source, counted by the converter itself."""
    from markdown_it import MarkdownIt
    counts = {'headings': 0, 'list items': 0, 'links': 0, 'bold': 0, 'code': 0}

    def walk(tokens):
        for t in tokens:
            counts['headings'] += t.type == 'heading_open'
            counts['list items'] += t.type == 'list_item_open'
            counts['links'] += t.type == 'link_open'
            counts['bold'] += t.type == 'strong_open'
            counts['code'] += t.type == 'code_inline'
            if t.children:
                walk(t.children)
    walk(MarkdownIt('commonmark', {'html': False}).parse(markdown_text))
    return counts


def page_counts(walk):
    tags = walk.tags
    return {'headings': sum(tags.count(f'h{n}') for n in range(1, 7)), 'list items': tags.count('li'),
            'links': tags.count('a'), 'bold': tags.count('strong'), 'code': tags.count('code')}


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
    if labels_dir:
        problems.extend(control_problems(source, labels_dir))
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
        for tag in ('script', 'link', 'img', 'iframe', 'object', 'embed', 'form', 'video', 'audio', 'source', 'base', 'svg'):
            if tag in walk.tags:
                problems.append(f'{name.name}: a <{tag}> would load or run something')
        if walk.bad:
            problems.append(f'{name.name}: {", ".join(walk.bad)} would load or run something')
        if re.search(r'@import|url\s*\(|@font-face', text):
            problems.append(f'{name.name}: the style loads something')
        for link in walk.links:
            if link not in allowed:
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
    print(f'guide check: {len(LANGUAGES)} pages, no address but the {len(allowed)} credit links' +
          (', every title is its entry label' if catalog else '') +
          (', every control named as its session language shows it' if labels_dir else ''))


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
