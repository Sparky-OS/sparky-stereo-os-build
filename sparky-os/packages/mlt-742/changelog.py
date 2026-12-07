#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/07. Copyright 2026 under the GNU GPL3 License.
# changelog.py DEBIAN_CHANGELOG PUBLISHED_CHANGELOG TOOLKIT_REPO: writes the changelog of MLT 7.42.0-1+stereo3d1 into
# DEBIAN_CHANGELOG (Debian's 7.42.0-1): the new entry, Debian's 7.42.0-1 entry, the published source's edition entries
# (7.40.0-1+stereo3d1 to +stereo3d13+lc1, which sort between 7.40.0-1 and 7.42.0-1), then the history both share.
import os
import re
import sys

sys.path.insert(0, sys.argv[3])
import reproducible  # noqa: E402

debian_path, published_path = sys.argv[1:3]
debian = open(debian_path, encoding='utf-8').read()
published = open(published_path, encoding='utf-8').read()


def stanzas(text):
    return [s for s in re.split(r'(?m)^(?=\S)', text) if s]


ours = stanzas(published)
mine = stanzas(debian)
assert mine[0].startswith('mlt (7.42.0-1) '), mine[0][:40]
cut = next(i for i, s in enumerate(ours) if s.startswith('mlt (7.40.0-1) '))
assert ''.join(ours[cut:]) == ''.join(mine[1:]), 'the published history below 7.40.0-1 differs from Debian 7.42.0-1'
assert all('+stereo3d' in s.split('\n', 1)[0] for s in ours[:cut])
entry = ('mlt (7.42.0-1+stereo3d1) unstable; urgency=medium\n\n'
         '  * Rebase the edition series onto Debian 7.42.0-1: Debian testing replaced\n'
         '    libsox-ng3 with libsox-ng5 and rebuilt its mlt 7.42.0-1, so 7.40.0-1+stereo3d13\n'
         '    could no longer be installed (row 1121). Every patch of +stereo3d13 is kept\n'
         '    but 0001 (build the consumer against FFmpeg 8 and later), which upstream\n'
         '    carries in 7.42.0 as 06c4785f by Dan Dennedy (Fix #1280 support for FFmpeg\n'
         '    9); 0014 is refreshed for the new upstream log line beside it. The edition\n'
         '    build dependencies, the Depends of libmlt7 and the Perl and Ruby bindings\n'
         '    are kept.\n\n'
         ' -- Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>  '
         + reproducible.rfc2822(os.environ['SOURCE_DATE_EPOCH']) + '\n\n')
open(debian_path, 'w', encoding='utf-8').write(entry + mine[0] + ''.join(ours[:cut]) + ''.join(mine[1:]))
