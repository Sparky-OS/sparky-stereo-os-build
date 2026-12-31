#!/bin/bash
# test-lists.sh: judge-list.sh and judge-covered.sh on made lists, each expectation met and not met, route by route.
# Exit 0 when each gives its verdict.
# Created by Daniel Ramos (Capitain Jack) 2026/12/29. Copyright 2026 under the GNU GPL3 License.
set -u
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); wrong=0
T='    0x0200000000000200  AMD GFX6-8 1D_TILED_THIN1 display' N='    0x0000000000000000  NONE LINEAR' H='    0x02000001d0d80400  AMD GFX6-8 2D_TILED_THIN1 display'
vk='vulkan: AMD Radeon (RADV HAINAN), driver radv Mesa' e='egl: Mesa Project, 1.5' p='planes: /dev/dri/card0, 6 planes, framebuffers with modifiers: yes'
f='  XR24 (VkFormat 44): 2 modifiers' g='  XR24: 2 modifiers'
nolist='egl: ABSENT: no format of the list has a modifier: this card shares pictures without modifiers'
make() { local n=$1; shift; printf '%s\n' "$@" > "$t/$n"; }
make tiled "$vk" "$f" "$T" "$N" "$e" "$g" "$T" "$N" 'planes: ABSENT: /dev/dri/card1 lists no planes'
make tiled-planes "$vk" "$f" "$T" "$N" "$e" "$g" "$T" "$N" "$p" '  plane 40 (primary): 9 formats, 2 modifiers' '  XR24:' "$T" "$N"
make tiled-planes-linear "$vk" "$f" "$T" "$N" "$e" "$g" "$T" "$N" "$p" '  plane 40 (primary): 9 formats, 1 modifiers' '  XR24:' "$N"
make tiled-planes-unread "$vk" "$f" "$T" "$N" "$e" "$g" "$T" "$N" 'planes: ABSENT: /dev/dri/card0: Permission denied (the card node opens for the group video)'
make egl-absent "$vk" "$f" "$T" "$N" "$nolist"
make egl-linear "$vk" "$f" "$T" "$N" "$e" "$g" "$N"
make egl-broken "$vk" "$f" "$N" 'egl: ABSENT: none of the 1 EGL devices is /dev/dri/renderD128'
make vulkan-linear "$vk" "$f" "$N" "$e" "$g" "$T" "$N"
make linear "$vk" "$f" "$N" "$nolist"
make linear-planes-tiled "$vk" "$f" "$N" "$nolist" "$p" '  XR24:' "$T" "$N"
make none 'vulkan: ABSENT: no driver took this card'
make high "$vk" "$f" "$H" "$T" "$N" "$e" "$g" "$H" "$T" "$N"
make low "$vk" "$f" "$T" "$N" "$e" "$g" "$T" "$N"
make low-in-vulkan "$vk" "$f" "$T" "$N" "$e" "$g" "$H" "$T" "$N"
make low-short "$vk" "$f" "$N" "$e" "$g" "$T" "$N"
say() { # WHAT SAID WANTED
  if [ "${2%%$'\t'*}" = "$3" ]; then echo "ok   $1: ${2/$'\t'/, }"; else echo "FAIL $1: ${2/$'\t'/, }, wanted $3"; wrong=1; fi
}
row() { say "list $1, expected ${2:-nothing}" "$("$here/judge-list.sh" "$t/$1" "$2")" "$3"; }   # LIST EXPECTATION VERDICT
both() { say "plain $1, covered $2" "$("$here/judge-covered.sh" "$t/$1" "$t/$2")" "$3"; }
row tiled tiled pass; row tiled linear fail; row tiled '' info
row tiled-planes tiled pass; row tiled-planes-linear tiled fail; row tiled-planes-unread tiled pass
row egl-absent tiled fail; row egl-linear tiled fail; row vulkan-linear tiled fail; row vulkan-linear linear fail
row linear linear pass; row linear tiled fail; row linear '' info; row linear-planes-tiled linear pass; row egl-broken linear fail
row none tiled fail; row none linear fail; row none '' fail; row tiled blocks fail
both high low pass; both low low pass; both high high fail; both high low-in-vulkan fail; both high low-short fail; both none none fail
case $t in /tmp/tmp.*) rm -r -- "$t";; esac
exit $wrong
