import re, sys
t = open(sys.argv[1]).read()
for part in t.split('== ')[1:]:
    name = part.split(':')[0]
    g = lambda k: (re.search(k + r' ([0-9a-f]{12}|none)', part) or [None, None])[1]
    if name == 'A': ok = g('applet start') == g('dialog shows') == g('file after OK') == g('applet next-start')
    elif name in ('B', 'B2'): ok = g('dialog shows') == g('applet start') == g('applet next-start')
    elif name == 'C': ok = g('applet next-start') == g('the new one is') == g('file after OK')
    else: continue
    print(name, 'one-password' if ok else 'TWO-PASSWORDS')
