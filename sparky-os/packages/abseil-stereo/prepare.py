#!/usr/bin/env python3
# Copyright 2026 under the GNU GPL3 License
"""prepare.py TREE: Debian leaves absl_kernel_timeout_internal_test out on i386, where its moving bound passes the 32-bit
time limit; timeout-tests-representable-future.patch repairs that test, so it runs here again."""
from pathlib import Path
import sys

rules = Path(sys.argv[1]) / 'debian/rules'
text = rules.read_text()
old = '\tTEST_EXCLUSIONS += absl_raw_hash_set_test absl_kernel_timeout_internal_test\n'.replace('\t', '  ')
if text.count(old) != 1:
    sys.exit('debian/rules: the i386 test exclusions changed')
rules.write_text(text.replace(old, '  TEST_EXCLUSIONS += absl_raw_hash_set_test\n'))
