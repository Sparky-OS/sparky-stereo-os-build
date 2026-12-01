#!/bin/bash
# Row 1016, continuation 7: the three ways a person meets the hotspot's password, on a fresh account each, with the
# library under test first on the path (LIB). Prints hashes only. usage: run.sh LIBDIR
set -u
lib=${1:?the folder holding libplasmanm_editor.so.6}
export LD_LIBRARY_PATH=$lib
file_hash() { local f=$XDG_CONFIG_HOME/plasma-nm; grep -q '^HotspotPassword=' "$f" 2>/dev/null || { echo none; return; }; sed -n 's/^HotspotPassword=//p' "$f" | head -n1 | tr -d '\n' | sha256sum | cut -c1-12; }
export LANG=C.UTF-8
fresh() { export XDG_CONFIG_HOME; XDG_CONFIG_HOME=$(mktemp -d /tmp/acct.XXXX); }
echo "== A: the button first, then the dialog and its OK, the applet running throughout"
fresh
/probe/probe applet 8 & sleep 1.5
/probe/probe dialog; sleep 1.5
echo "file after OK $(file_hash)"
wait
echo "file at the end $(file_hash)"
echo "== B: the dialog opened first, before any start, closed without OK (System Settings left open), then the button"
fresh
/probe/probe look & sleep 1
echo "file after the dialog $(file_hash)"
/probe/probe applet 1
wait
echo "== B2: the same with OK in the dialog"
fresh
/probe/probe dialog; sleep 1
echo "file after the dialog $(file_hash)"
/probe/probe applet 1
echo "== C: a new password set in the dialog with System Settings open, then the button"
fresh
/probe/probe applet 6 & sleep 1.5
/probe/probe dialog test-new-1016; sleep 1.5
echo "file after OK $(file_hash)"
echo "the new one is $(printf %s test-new-1016 | sha256sum | cut -c1-12)"
wait
