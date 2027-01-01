#!/usr/bin/python3
"""The licence questions of the model packages: test-profile-templates.py. Every publisher text whole, in its order, and every line that debconf
hands to a front end short enough for one write; each rule red on a planted input."""
import importlib.util, json, sys
from pathlib import Path
sys.dont_write_bytecode = True
D = Path(__file__).resolve().parent.parent / 'debian'
spec = importlib.util.spec_from_file_location('profile_templates', D / 'profile_templates.py')
t = importlib.util.module_from_spec(spec); spec.loader.exec_module(t)
words = json.loads((D / 'model-installer-messages.json').read_text()); profiles = json.loads((D / 'profiles.json').read_text())
WRITE = 8192   # PerlIO's buffer: what debconf writes at once

def notes(text):
    """Of each licence note: its question, and per language its title and the lines of its text."""
    out = []
    for block in text.strip().split('\n\n'):
        lines = block.split('\n'); name = lines[0].removeprefix('Template: ')
        if '/licence' not in name: continue
        texts = {}
        for line in lines[2:]:
            if line.startswith('Description'): code, title = line.split(': ', 1); texts[code] = (title, []); at = texts[code][1]
            else: at.append('' if line == ' .' else line[1:])
        out.append((name, texts))
    return out

def wire(name, lines):
    """The line debconf writes to a front end for a text, at its longest: every line end kept and escaped (debconf joins the lines of a paragraph, which is shorter)."""
    return ('DATA %s extended_description %s\n' % (name, '\\n'.join(lines))).encode()

def faults(profile, text, licences=D / 'licences'):
    found = []; parts = notes(text); name = profile['package'] + '/licence'
    if [n for n, _ in parts] != [name] + ['%s-%d' % (name, i) for i in range(2, len(parts) + 1)]: found.append('names')
    want = [l for x in profile['licences'] for l in (x['name'] + '\n' + x['url'] + '\n' + (licences / x['file']).read_text(encoding='utf-8')).splitlines() if l]
    said = profile.get('licence_notes', {})
    for code in ['Description'] + ['Description-' + c for c in said if c != 'en']:
        lines = [l for _, texts in parts for l in texts.get(code, texts['Description'])[1] if l]
        note = [l for l in said.get(code.partition('-')[2] or 'en', '').splitlines() if l]
        if lines != note + want: found.append('words ' + code)
    for i, (n, texts) in enumerate(parts, 1):
        for code, (title, lines) in texts.items():
            if len(wire(n, lines)) > WRITE: found.append('length %s %s %d' % (n, code, len(wire(n, lines))))
            if title != profile['title'] + (' (%d/%d)' % (i, len(parts)) if len(parts) > 1 else ''): found.append('title ' + title)
    return found

count = {}
for p in profiles:
    text = t.render(p, D / 'licences', words); bad = faults(p, text); count[len(notes(text))] = count.get(len(notes(text)), 0) + 1
    assert not bad, (p['package'], bad)
    assert text.rstrip().split('\n\n')[-1].startswith('Template: %s/consent\n' % p['package']), p['package']
long = next(p for p in profiles if p['package'].endswith('marigold-depth')); good = t.render(long, D / 'licences', words)
assert any(f.startswith('words') for f in faults(long, good.replace(' ' + notes(good)[1][1]['Description'][1][0] + '\n', '', 1))), 'a lost line was not found'
assert any(f.startswith('names') for f in faults(long, good.replace('/licence-3\n', '/licence-4\n'))), 'a part out of its number was not found'
whole, t.PART = t.PART, 10 ** 6
assert any(f.startswith('length') for f in faults(long, t.render(long, D / 'licences', words))), 'a text in one piece, as before, was not found too long'
t.PART = whole
print('licence questions: %d packages, every publisher line in its order in every language, no text over one write of %d bytes; parts: %s' % (len(profiles), WRITE, ', '.join('%d in %d' % (n, k) for k, n in sorted(count.items()))))
