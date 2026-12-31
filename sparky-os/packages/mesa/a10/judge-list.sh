#!/bin/bash
# judge-list.sh LIST [tiled|linear]: whether a card names tiled layouts, from the file modifier-lists wrote for it.
# Each route is read by itself. tiled: Vulkan's list and EGL's each name a tiled layout, and so do the kernel's planes where the
# card has planes and they could be read. linear: Vulkan's list is there and names no tiled layout, and EGL's names none
# either or says that the card shares pictures without modifiers, as Mesa 26.1 does on cards before GFX9; the planes are the
# kernel's own and are only reported. Prints "pass" or "fail" with an expectation, "info" without one: a list alone says what
# is named, not what should be. Then a tab and the reason. Exit 0 for pass and info, 1 for fail. test-lists.sh runs it on
# made lists.
# Created by Daniel Ramos (Capitain Jack) 2026/12/29. Copyright 2026 under the GNU GPL3 License.
set -u
list=$1 want=${2:-}
part() { sed -n "/^$1: /,/^[a-z]*: /{/^$1: /p;/^ /p}" "$list"; }   # the lines of one route
named() { part "$1" | grep -E '^ +0x' | grep "$2" ' LINEAR'; }
declare -A tiled linear absent; said=
for r in vulkan egl planes; do
  tiled[$r]=$(named $r -vc) linear[$r]=$(named $r -c)
  absent[$r]=$(part $r | sed -n "s/^$r: ABSENT: //p" | head -1 | cut -c1-120)
  [ -n "$(part $r)" ] || absent[$r]='no line in the list'
  said+="${said:+; }$r: ${tiled[$r]} tiled, ${linear[$r]} linear${absent[$r]:+ (ABSENT: ${absent[$r]})}"
done
faults=()
case $want in
  '') ;;
  tiled)
    for r in vulkan egl; do [ "${tiled[$r]}" -gt 0 ] || faults+=("$r names no tiled layout"); done
    case ${absent[planes]} in
      '') [ "${tiled[planes]}" -gt 0 ] || faults+=("the planes name no tiled layout");;
      'no plane of '*) faults+=("the planes name no layout");;
      *'Permission denied'*) said+='; the planes were not read';;
    esac;;
  linear)
    [ "${tiled[vulkan]}" = 0 ] && [ "${linear[vulkan]}" -gt 0 ] || faults+=("vulkan does not name linear alone")
    if [ "${tiled[egl]}" -gt 0 ]; then faults+=("egl names a tiled layout")
    elif [ "${linear[egl]}" = 0 ]; then case ${absent[egl]} in *'shares pictures without modifiers'*) ;; *) faults+=("egl gave no list");; esac; fi;;
  *) faults+=("the expectation \"$want\" is neither tiled nor linear");;
esac
# a card that names no layout by Vulkan was not taken by its driver, whatever is expected
grep -q '^vulkan: .*, driver ' "$list" || faults+=("Vulkan did not list this card")
for f in ${faults[@]+"${!faults[@]}"}; do said+="; ${faults[$f]}"; done
if [ ${#faults[@]} -gt 0 ]; then verdict=fail; elif [ -z "$want" ]; then verdict=info said+='; no expectation given (EXPECT)'; else verdict=pass; fi
printf '%s\t%s\n' "$verdict" "$said${want:+; expected $want}"
[ "$verdict" != fail ]
