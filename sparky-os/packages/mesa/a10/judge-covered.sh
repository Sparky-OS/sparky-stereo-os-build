#!/bin/bash
# judge-covered.sh PLAIN COVERED: the list of a card as any program gets it, and as a program gets it that Mesa's drirc defaults
# name for the option hide_modifiers_bit31 (Chromium and the programs built on it). Passes when COVERED holds no layout with bit
# 31 set and is PLAIN without those, in the same order, for Vulkan and for EGL. Prints "pass" or "fail", a tab and the reason;
# exit 0 or 1. test-lists.sh runs it on made lists.
# Created by Daniel Ramos (Capitain Jack) 2026/12/30. Copyright 2026 under the GNU GPL3 License.
set -u
layouts() { # FILE any|clear|set: "route format layout" of each line, all of them, those with bit 31 clear, or set
  local route=- format=- word rest
  while read -r word rest; do
    case $word in
      vulkan:|egl:|planes:) route=${word%:};;
      0x*) [ $route = planes ] && continue
        case $2$((word >> 31 & 1)) in any?|clear0|set1) echo "$route $format $word";; esac;;
      ????|????:) format=${word%:};;
    esac
  done < "$1"
}
plain=$(layouts "$1" any | grep -c .) high=$(layouts "$1" set | grep -c .) left=$(layouts "$2" set | grep -c .)
said="bit 31 is set in $high of the $plain layouts of the plain list and in $left of the covered program's"
if [ "$plain" = 0 ]; then printf 'fail\tthe plain list names no layout\n'; exit 1; fi
if [ "$left" != 0 ]; then printf 'fail\t%s\n' "$said"; exit 1; fi
if [ "$(layouts "$1" clear)" != "$(layouts "$2" any)" ]; then printf 'fail\t%s; the other layouts are not the same\n' "$said"; exit 1; fi
printf 'pass\t%s; the others are the same\n' "$said"
