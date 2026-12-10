#!/bin/bash
# Row 681: a program with no KIO. It writes what it was handed and whether that path opens as a local file.
o=/tmp/mf681-plain-open.log
{ echo "$(date -u +%FT%TZ) argv: $*"; for a in "$@"; do stat -c '%n %F %s bytes, mounted on %m' "$a"; head -c 64 "$a"; echo; done; } >>"$o" 2>&1
