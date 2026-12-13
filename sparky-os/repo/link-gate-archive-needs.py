#!/usr/bin/env python3
"""link-gate-archive-needs.py ARCHIVE LOG...: the packages the link gate's solves chose (its case logs) that the offline
archive lacks, one per line: pool path, file name, size, SHA-256. From row 78's m3b-archive-needs.py; queue row 769."""
from pathlib import Path
import re
import sys
from urllib.parse import unquote

archive = Path(sys.argv[1])
match = re.compile(r"'file:/archive/((?:debian|dmo)/pool/[^']+)' (\S+) (\d+) SHA256:([a-f0-9]{64})")
needed = {}
for logfile in sys.argv[2:]:
    for line in Path(logfile).read_text().splitlines():
        found = match.fullmatch(line)
        if found:
            location, name, size, digest = found.groups()
            location = unquote(location)
            if not (archive / location).is_file():
                needed[location] = unquote(name), size, digest
for location, record in sorted(needed.items()):
    print('\t'.join((location, *record)))
