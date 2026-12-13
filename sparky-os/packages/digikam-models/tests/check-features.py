#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
"""Checks features.json: every file once, in one feature, with digiKam's own name, size and SHA-256.

check-features.py FEATURES [DNNMODELS_CONF]: with digiKam's dnnmodels.conf (core/data/dnnmodels/ in its source) every
file of every section must be in exactly one feature with the conf's FileName, DownloadPath, FileSize and SHA256,
and no feature may name a file the conf does not list (run at every new digiKam version)."""
import configparser
import json
import re
import sys

data = json.load(open(sys.argv[1]))
seen = {}
for f in data['features']:
    assert re.fullmatch(r'digikam-models-[a-z]+', f['package']), f['package']
    assert f['files'] and f['licences'], f['package']
    for x in f['files']:
        assert re.fullmatch(r'[A-Za-z0-9._-]+', x['file']), x['file']
        assert re.fullmatch(r'[a-f0-9]{64}', x['sha256']) and isinstance(x['bytes'], int) and x['bytes'] > 0, x['file']
        assert x['file'] not in seen, 'twice: ' + x['file']
        seen[x['file']] = (x['path'], x['bytes'], x['sha256'])
assert data['base'].startswith('https://') and data['root'].startswith('/var/lib/'), 'base or root'
if len(sys.argv) > 2:
    conf = configparser.ConfigParser(interpolation=None)
    conf.optionxform = str
    conf.read(sys.argv[2])
    listed = {}
    for section in conf.sections():
        s = conf[section]
        if 'FileName' not in s:
            continue
        row = (s['DownloadPath'], int(s['FileSize']), s['SHA256'])
        assert listed.setdefault(s['FileName'], row) == row, 'two records for ' + s['FileName']
    assert set(listed) == set(seen), 'files differ: %s' % sorted(set(listed) ^ set(seen))
    for name, row in listed.items():
        assert seen[name] == row, '%s: conf %s, features %s' % (name, row, seen[name])
    print('features.json matches %s: %d files, %d bytes' % (sys.argv[2], len(seen), sum(v[1] for v in seen.values())))
else:
    print('features.json: %d files, %d bytes' % (len(seen), sum(v[1] for v in seen.values())))
