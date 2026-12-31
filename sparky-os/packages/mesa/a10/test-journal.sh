#!/bin/bash
# test-journal.sh: journal.sh on made journals, one with a login and no fault, one per kind of fault, one it may not read.
# Exit 0 when each gives its status and no quoted line names the machine. A stand-in journalctl first on PATH prints the lines; the machine's journal is not read.
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
set -u
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); wrong=0
printf '#!/bin/bash\nk=0; for a in "$@"; do [ "$a" = -k ] && k=1; done\n[ $k = 1 ] && cat %q/kernel || cat %q/kwin\n' "$t" "$t" > "$t/journalctl"
chmod +x "$t/journalctl"
KW='2026-12-26T10:00:00+00:00 this-machine kwin_wayland[1200]:' KE='2026-12-26T10:00:00+00:00 this-machine kernel:'
row() { # NAME STATUS KWIN-LINE KERNEL-LINE
  { [ "$3" = none ] || printf '%s kwin_core: started\n%s %s\n' "$KW" "$KW" "$3"; } > "$t/kwin"
  { [ "$4" = none ] || printf '%s Linux version 7.3\n%s amdgpu 0000:00:01.0: amdgpu: initialised\n%s %s\n' "$KE" "$KE" "$KE" "$4"; } > "$t/kernel"
  PATH=$t:$PATH "$here/journal.sh" > "$t/out"; local rc=$?
  if grep -q this-machine "$t/out"; then echo "FAIL $1: a quoted line carries the machine's name"; wrong=1
  elif [ $rc = "$2" ]; then echo "ok   $1: exit $rc, $(tail -1 "$t/out")"; else echo "FAIL $1: exit $rc, wanted $2"; wrong=1; fi
}
row 'a login without a fault' 0 'kwin_drm: Using Atomic Mode Setting on gpu "/dev/dri/card0"' 'usb 1-1: new device'
row 'a picture refused' 1 'kwin_opengl: Error creating EGLImageKHR:  "EGL_BAD_MATCH"' 'usb 1-1: new device'
row 'a client told of a failed import' 1 'wl_display: importing the supplied dmabufs failed' 'usb 1-1: new device'
row 'a refused screen update' 1 'kwin_wayland_drm: Atomic modeset test failed! Invalid argument' 'usb 1-1: new device'
row 'a graphics reset' 1 'kwin_opengl: A graphics reset attributable to the current GL context occurred.' 'usb 1-1: new device'
row 'a ring that stopped' 1 'kwin_core: idle' 'amdgpu 0000:00:01.0: amdgpu: ring gfx timeout, signaled seq=10, emitted seq=12'
row 'a page flip that never came' 1 'kwin_core: idle' 'amdgpu 0000:00:01.0: [drm] *ERROR* [CRTC:67:crtc-0] flip_done timed out'
row 'a page fault' 1 'kwin_core: idle' 'amdgpu 0000:00:01.0: amdgpu: GPU fault detected: page fault'
row 'no login in this boot' 2 none 'usb 1-1: new device'
row 'a kernel journal this account may not read' 2 'kwin_core: idle' none
case $t in /tmp/tmp.*) rm -r -- "$t";; esac
exit $wrong
