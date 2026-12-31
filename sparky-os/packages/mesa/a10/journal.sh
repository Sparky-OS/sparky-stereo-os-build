#!/bin/bash
# journal.sh [ACCOUNT]: what the last real login on this machine wrote about pictures between programs, KWin and the screen.
# Counts, in the present boot, KWin's lines about modifiers, failed imports and refused screen updates, and the kernel's lines
# about AMD cards; prints each pattern, its count and its first three lines, without the machine's name. Nothing is judged where nothing was logged: a
# journal this account may not read, or a boot without a login of ACCOUNT (default: this one), is said and exits 2.
# The patterns are KWin 6.7's and amdgpu's own sentences; test-journal.sh runs them on made journals.
# Exit 0 when no line of a fault was found, 1 when one was. SINCE="2026-12-26 10:00" starts later than the boot.
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
set -u
export LC_ALL=C.UTF-8
account=${1:-$(id -un)}; uid=$(id -u "$account") || exit 2
from=(-b); [ -n "${SINCE:-}" ] && from=(-b --since "$SINCE")
kwin=$(journalctl "${from[@]}" _UID="$uid" _COMM=kwin_wayland -o short-iso --no-pager 2>&1)
kernel=$(journalctl "${from[@]}" -k -o short-iso --no-pager 2>&1)
faults=0
count() { # TEXT PATTERN WHAT fault|reading
  local n; n=$(grep -ciE -- "$2" <<< "$1"); [ "$4" = fault ] && faults=$((faults + n))
  printf '%6d  %-7s  %s  /%s/\n' "$n" "$4" "$3" "$2"; [ "$n" = 0 ] || grep -iE -- "$2" <<< "$1" | head -3 | sed -E 's/^([^ ]+) [^ ]+ /\1 /' | cut -c1-220 | sed 's/^/          /'
}
[ "$(grep -c kernel: <<< "$kernel")" -gt 0 ] || { echo "journal.sh: this account may not read the kernel's journal (group systemd-journal or adm)"; exit 2; }
[ "$(grep -c kwin_wayland <<< "$kwin")" -gt 0 ] || { echo "journal.sh: this boot holds no line of KWin for $account: no login, or a journal this account may not read"; exit 2; }
echo "KWin, account $account: $(grep -c kwin_wayland <<< "$kwin") lines"
count "$kwin" 'OpenGL renderer string|render device|Rendering on|DRI driver' 'the card and the driver it draws with' reading
count "$kwin" 'modifier|cpu import|egl import' "modifiers (KWin says most of these only with QT_LOGGING_RULES='kwin_*.debug=true')" reading
count "$kwin" 'Error creating EGLImageKHR|importing the supplied dmabufs|gbm_bo_get_fd_for_plane|importWithCpu: failed|swapchain graphics buffer' \
  'a picture it could not import or make' fault
count "$kwin" 'atomic (modeset )?(commit|test) failed|Modeset failed|Page flip failed|presentation failure|not presenting a flat|Using legacy mode' \
  'a screen update that was refused' fault
count "$kwin" 'GL error|graphics reset|Create Context failed' 'an error of OpenGL' fault
echo "the kernel: $(grep -ciE 'amdgpu|radeon' <<< "$kernel") lines of the AMD drivers"
count "$kernel" 'amdgpu.*(ring [^ ]+ timeout|GPU reset|soft recovered|job timedout)' 'a card that stopped' fault
count "$kernel" 'amdgpu.*(page fault|protection fault|VM_CONTEXT)' 'a read or write outside a picture' fault
count "$kernel" 'amdgpu.*(framebuffer|tiling|modifier|swizzle|pitch)' 'the layout of a screen picture' fault
count "$kernel" 'amdgpu.*(underflow|flip_done timed out|dc_.*fail|\*ERROR\*)|flip_done timed out' 'the display part of the card' fault
echo "$faults lines of a fault"
[ $faults = 0 ]
