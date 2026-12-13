#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/12/13
# Copyright 2026 under the GNU GPL3 License
# The package's messages (queue row 766): every language file of debian/lang holds LOCAL1 to LOCAL11 with the English file's
# number of %s, and the preinst, which runs before the package's catalogs exist on the machine and so carries LOCAL8 itself,
# says each language's LOCAL8 word for word (the folder and the reason in its two %s). Exit 1 names every difference.
# Usage: tests/messages.py [RECIPE_DIR]
import pathlib, re, sys
root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent)
lang_dir = root / 'debian/lang'
want_langs = {'en', 'pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW'}
def read(path):
    out = {}
    for line in path.read_text(encoding='utf-8').splitlines():
        m = re.fullmatch(r'(LOCAL\d+)="(.*)"', line)
        if not m:
            raise SystemExit(f'{path}: not KEY="text": {line[:60]}')
        out[m.group(1)] = m.group(2)
    return out
problems = []
langs = {p.name: read(p) for p in lang_dir.iterdir()}
if set(langs) != want_langs:
    problems.append(f'languages {sorted(langs)} are not the ten {sorted(want_langs)}')
en = langs.get('en', {})
keys = [f'LOCAL{i}' for i in range(1, 12)]
for name, msgs in sorted(langs.items()):
    if sorted(msgs, key=lambda k: int(k[5:])) != keys:
        problems.append(f'{name}: keys {sorted(msgs)} are not LOCAL1 to LOCAL11')
    for k in keys:
        if k in msgs and k in en and msgs[k].count('%s') != en[k].count('%s'):
            problems.append(f'{name} {k}: {msgs[k].count("%s")} %s, English has {en[k].count("%s")}')
preinst = (root / 'debian/preinst').read_text(encoding='utf-8')
cases = {'pl': 'pl*', 'pt_BR': 'pt_BR*|pt*', 'fr': 'fr*', 'de': 'de*', 'es': 'es*', 'ja': 'ja*', 'ko': 'ko*', 'zh_TW': 'zh_TW*|zh_HK*', 'zh_CN': 'zh*'}
def shell(text):
    return text.replace('%s', '${OPT}', 1).replace('%s', '$1', 1)
for name, pattern in cases.items():
    line = f'\t{pattern}) text="{shell(langs[name]["LOCAL8"])}" ;;'
    if line not in preinst:
        problems.append(f'preinst does not say {name} LOCAL8 word for word')
if f'echo "openlinkhub: (en) {shell(en["LOCAL8"])}" >&2' not in preinst:
    problems.append('preinst does not say the English LOCAL8 word for word')
for p in problems:
    print(p)
print(f'{len(langs)} languages, {len(keys)} messages, the preinst sentence in {len(cases) + 1} languages: {"FAIL" if problems else "pass"}')
sys.exit(1 if problems else 0)
