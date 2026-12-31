#!/bin/bash
# test-rows.sh [ROWS.sh]: rows.sh with stand-ins for KWin, the programs and the card (/dev/null), so that each way a run can end
# is seen without a graphics card: a good run, a program that ends on a signal after a good capture, one that does not end, a
# card without an expectation, an expectation for a card that is not there, a second run into one folder, and a browser that
# is absent, keeps or loses its graphics process. Runs only in a container: it makes an X11 socket name of its own.
# Exit 0 when each case gives its exit status and its sentence.
# Created by Daniel Ramos (Capitain Jack) 2026/12/30. Copyright 2026 under the GNU GPL3 License.
[ -e /.dockerenv ] || { echo "refused: runs only inside a container" >&2; exit 9; }
set -u
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); wrong=0
mkdir -p "$t/kit/bin" "$t/path" "$t/browser" /tmp/.X11-unix
cp "${1:-$here/rows.sh}" "$t/kit/rows.sh"; cp "$here"/judge-*.sh "$t/kit/"
stub() { cat > "$1"; chmod +x "$1"; }
stub "$t/kit/bin/modifier-lists" <<'S'
#!/bin/bash
high='    0x02000001d0d80400  AMD GFX6-8 2D_TILED_THIN1 display'; [ "${0##*/}" = chromium ] && high='    0x0200000000000200  AMD GFX6-8 1D_TILED_THIN1 display'
low='    0x0200000000000200  AMD GFX6-8 1D_TILED_THIN1 display'
for r in 'vulkan: stand-in (RADV HAINAN), driver radv' 'egl: stand-in'; do
  echo "$r"; echo '  XR24: 2 modifiers'; [ "${0##*/}" = chromium ] || echo "$high"; echo "$low"; echo '    0x0000000000000000  NONE LINEAR'; done
echo 'planes: ABSENT: stand-in lists no planes'; exit 2
S
stub "$t/kit/bin/window" <<'S'
#!/bin/bash
exec 7<>/dev/null; echo 'renderer: stand-in (radeonsi, hainan, ACO)'; trap 'exit 0' TERM
sleep "${END_AFTER:-7}"; [ -z "${END_SIGNAL:-}" ] || kill -"$END_SIGNAL" $$; exit "${END_STATUS:-0}"
S
printf '#!/bin/bash\nexit 0\n' | tee "$t/kit/bin/vk-views" "$t/path/kwriteconfig6" > /dev/null
printf '#!/bin/bash\necho "the picture is whole: stand-in"\n' > "$t/kit/bin/shot"
printf '#!/bin/bash\necho unix:path=/nowhere\nexec sleep 600\n' > "$t/path/dbus-daemon"
chmod +x "$t"/kit/bin/* "$t"/path/*
stub "$t/path/kwin_wayland" <<'S'
#!/usr/bin/env python3
import os, socket, time
held = open('/dev/null', 'r+b', 0)
for name in ('/tmp/.X11-unix/X77', os.environ['XDG_RUNTIME_DIR'] + '/mesa-rows'):
    if os.path.exists(name): os.unlink(name)
    s = socket.socket(socket.AF_UNIX); s.bind(name); globals()[name] = s
time.sleep(600)
S
stub "$t/browser/chromium" <<'S'
#!/bin/bash
[ "${1:-}" != --version ] || { echo 'Chromium stand-in'; exit; }
bash -c 'exec 7<>/dev/null; while :; do sleep 1; done' gpu --type=gpu-process & p=$!
trap 'kill $p; exit 0' TERM
[ -z "${LOSE:-}" ] || echo '[1:1:ERROR:gpu_process_host.cc(1)] GPU process exited unexpectedly: exit_code=4' >&2
wait
S
row() { # WHAT EXIT PATTERN OUT VARIABLES...: runs the kit and looks at its exit status and for the sentence
  local what=$1 want=$2 pattern=$3 o=$4 rc; shift 4
  rm -f /tmp/.X11-unix/X77
  env PATH="$t/path:$PATH" OUT="$t/$o" "$@" "$t/kit/rows.sh" /dev/null > "$t/said" 2>&1; rc=$?
  if [ $rc = "$want" ] && grep -qE -- "$pattern" "$t/said"; then echo "ok   $what: exit $rc, $(grep -m1 -E -- "$pattern" "$t/said")"
  else echo "FAIL $what: exit $rc, wanted $want and /$pattern/"; sed 's/^/       /' "$t/said" | tail -8; wrong=1; fi
}
W='ONLY=OpenGL window'
row 'a good run' 0 'OpenGL window.*its end: pass .it ended by itself with 0' good "$W" EXPECT=tiled
row 'the list as Chromium gets it' 0 'as Chromium gets them: pass .bit 31 is set in 2 of the 6' covered ONLY=nothing EXPECT=tiled
row 'a second run into the folder' 100 'holds the rows of an earlier run' good "$W" EXPECT=tiled
row 'a program that ends on a signal after a good capture' 1 'its end: fail .it ended on SIGSEGV' signal "$W" EXPECT=tiled END_SIGNAL=SEGV
row 'a program that ends with an error after a good capture' 1 'its end: fail .it ended with 3' status "$W" EXPECT=tiled END_STATUS=3
row 'a program that does not end' 1 'did not end by itself' stays "$W" EXPECT=tiled END_AFTER=600
row 'a card without an expectation' 3 '1 of 1 cards not judged' unjudged "$W"
row 'an expectation not met' 1 'modifier lists: fail' unmet "$W" EXPECT=linear
row 'an expectation for a card that is not there' 100 'this machine has no /dev/dri/renderD199' missing "$W" EXPECT='renderD199=tiled'
row 'no browser of the family' 0 'Chromium browser.*: not run .none installed' nobrowser 'ONLY=Chromium browser' EXPECT=tiled
PATH=$t/browser:$PATH
row 'a browser that keeps its graphics process' 0 'Chromium browser.*: pass ' browser 'ONLY=Chromium browser' EXPECT=tiled
row 'a browser that loses it' 1 'lost its graphics process 1 times' lost 'ONLY=Chromium browser' EXPECT=tiled LOSE=1
rm -f /tmp/.X11-unix/X77; case $t in /tmp/tmp.*) rm -r -- "$t";; esac
exit $wrong
