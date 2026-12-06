#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Row 609: write the include/wine/server_tmpdir.h that a source's own Debian patch creates (a new file in
debian/patches/fixes/temporary-directory.patch), so the tmpdir test's "fixed" header is tied to the built source.
  header-from-source.py DEBIAN_TAR_XZ OUT_FILE"""
import sys
import tarfile

tar_path, out = sys.argv[1:3]
with tarfile.open(tar_path) as tar:
    patch = tar.extractfile('debian/patches/fixes/temporary-directory.patch').read().decode()
lines = patch.split('\n')
for i, line in enumerate(lines):
    if line.startswith('+++ ') and line.split()[1].endswith('include/wine/server_tmpdir.h'):
        assert lines[i - 1].startswith('--- /dev/null'), 'the header is not a new file in this patch'
        body, j = [], i + 2  # skip the @@ line
        while j < len(lines) and not lines[j].startswith(('diff ', '--- ', 'Index: ')):
            if lines[j].startswith('+'):
                body.append(lines[j][1:])
            j += 1
        open(out, 'w').write('\n'.join(body) + '\n')
        print(f'{out}: {len(body)} lines from {tar_path}')
        break
else:
    sys.exit('no server_tmpdir.h in the patch')
