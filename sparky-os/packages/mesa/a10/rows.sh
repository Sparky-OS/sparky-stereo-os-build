#!/bin/bash
# rows.sh [--kwin NODE] [NODE...]: how each graphics card of this machine draws, shares and decodes pictures, one row each.
# Run it over SSH as an ordinary account that may open the render nodes, from the folder build-kit-in.sh made; it needs no
# desktop session, sets no display mode and leaves the account's settings alone (a home and a runtime folder of its own).
# NODE is a render node; without one, every card is taken. A headless KWin runs on the card whose screens are connected
# (--kwin chooses another), and each program draws on the row's card, so on a machine of two cards every picture is shown once
# without and once with a crossing between cards. Each row prints "ROW n NAME: pass" or "fail" and the reason. A window or
# film ends by itself after its capture, and its end is a row of its own: exit 0 passes, a signal fails with its name.
# EXPECT=tiled or EXPECT=linear says what layouts the cards should name with the installed Mesa; for cards that differ,
# EXPECT='renderD128=tiled renderD129=linear'. The "modifier lists" row of a card without one is "info": it reports the
# list, and the card was not judged.
# Exit status: 0 when every card had its expectation and no row failed, 1 when a row failed, 3 when a card was not judged
# (the last line says how many, and how many rows failed), 100 when the script cannot start: also for an expectation that
# names no node of this run, and for an OUT that holds the rows of an earlier run.
# OUT=folder keeps the logs and the captures there (default: a new folder in /tmp, named at the end).
# BROWSER_ARGS adds arguments to the browser's row, for instance --no-sandbox in a container.
# ONLY=pattern runs the rows of programs whose name matches it, for instance ONLY='EGL|gamescope'.
# Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License.
set -u
here=$(cd "$(dirname "$0")" && pwd); bin=$here/bin; kwin_node=; nodes=()
while [ $# -gt 0 ]; do
  case $1 in
    --kwin) kwin_node=${2:?--kwin needs a render node}; shift 2;;
    -*) echo "usage: rows.sh [--kwin NODE] [NODE...]" >&2; exit 100;;
    *) nodes+=("$1"); shift;;
  esac
done
for p in judge-list.sh judge-covered.sh; do [ -x "$here/$p" ] || { echo "rows.sh: $here/$p is missing" >&2; exit 100; }; done
for p in modifier-lists window vk-views shot; do [ -x "$bin/$p" ] || { echo "rows.sh: $bin/$p is missing" >&2; exit 100; }; done
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS XAUTHORITY DRI_PRIME MESA_VK_DEVICE_SELECT
unset "${!KWIN_@}" "${!QT_@}"
out=${OUT:-$(mktemp -d /tmp/mesa-rows.XXXXXX)}; mkdir -p "$out" || exit 100
out=$(cd "$out" && pwd)
[ ! -e "$out/rows.txt" ] || { echo "rows.sh: $out holds the rows of an earlier run; name a new folder in OUT" >&2; exit 100; }
own=$(mktemp -d /tmp/mr.XXXXXX) || exit 100
export HOME=$own/home XDG_RUNTIME_DIR=$own/run XDG_CONFIG_HOME=$own/home/.config XDG_CACHE_HOME=$own/home/.cache \
  XDG_STATE_HOME=$own/home/.local/state XDG_DATA_HOME=$own/home/.local/share LC_ALL=C.UTF-8 PATH=$PATH:/usr/games
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME"; chmod 700 "$XDG_RUNTIME_DIR"
W=1920 H=1080 row=0 failed=0 informed=0 not_run=0 kwin_pid='' bus_pid=''
expected() { # NODE: tiled, linear or nothing
  local e; for e in ${EXPECT:-}; do case $e in tiled|linear) echo "$e"; return;; "${1##*/}"=*) echo "${e#*=}"; return;; esac; done
}
for e in ${EXPECT:-}; do
  case $e in tiled|linear|renderD*=tiled|renderD*=linear) ;; *) echo "rows.sh: EXPECT has \"$e\", not tiled, linear, NODE=tiled or NODE=linear" >&2; exit 100;; esac
done

finish() {
  [ -n "$kwin_pid" ] && kill "$kwin_pid" 2>/dev/null && wait "$kwin_pid" 2>/dev/null
  [ -n "$bus_pid" ] && kill "$bus_pid" 2>/dev/null
  case $own in /tmp/mr.??????) rm -rf -- "$own";; esac
}
trap finish EXIT

say() { # NAME pass|fail|info|"not run" REASON
  row=$((row + 1)); case $2 in pass) ;; info) informed=$((informed + 1));; 'not run') not_run=$((not_run + 1));; *) failed=$((failed + 1));; esac
  printf 'ROW %d %s: %s%s\n' "$row" "$1" "$2" "${3:+ ($3)}" | tee -a "$out/rows.txt"
}

usable() { # NODE: prints why it is not, else nothing
  if [ ! -e "$1" ]; then echo "$1 does not exist"
  elif [ ! -c "$1" ]; then echo "$1 is not a device"
  elif [ ! -r "$1" ] || [ ! -w "$1" ]; then echo "this account may not open $1 (its group is $(stat -c %G "$1"))"; fi
}
sysdev() { readlink -f "/sys/class/drm/${1##*/}/device"; }
tag() { local a; a=$(sysdev "$1"); a=${a##*/}; echo "pci-${a//[:.]/_}"; }

if [ ${#nodes[@]} = 0 ]; then
  for n in /dev/dri/renderD*; do [ -e "$n" ] && nodes+=("$n"); done
  [ ${#nodes[@]} -gt 0 ] || { echo "rows.sh: this machine has no render node under /dev/dri" >&2; exit 100; }
fi
# an expectation for a card that is not there would leave the cards that are there without one
for e in ${EXPECT:-}; do
  case $e in *=*) ;; *) continue;; esac
  for n in "${nodes[@]}"; do [ "${n##*/}" = "${e%%=*}" ] && continue 2; done
  [ -e "/dev/dri/${e%%=*}" ] && why="this run does not take that card" || why="this machine has no /dev/dri/${e%%=*}"
  echo "rows.sh: EXPECT has \"$e\", and $why (the run's cards: ${nodes[*]##*/})" >&2; exit 100
done
if [ -z "$kwin_node" ]; then
  for n in "${nodes[@]}"; do
    [ -z "$(usable "$n")" ] && grep -qsx connected "$(sysdev "$n")"/drm/card*/card*-*/status && { kwin_node=$n; break; }
  done
  # no card of the list has a screen connected: the first that can be opened
  if [ -z "$kwin_node" ]; then for n in "${nodes[@]}"; do [ -z "$(usable "$n")" ] && { kwin_node=$n; break; }; done; fi
  : "${kwin_node:=${nodes[0]}}"
fi

{ date -u +'%F %T UTC'; uname -r; dpkg-query -W -f '${Package} ${Version}\n' mesa-vulkan-drivers mesa-libgallium xwayland kwin-wayland mpv gamescope 2>/dev/null
  for n in "${nodes[@]}"; do echo "$n $(sysdev "$n") kernel driver $(basename "$(readlink -f "$(sysdev "$n")/driver")")"; done
  echo "KWin on $kwin_node"; } | tee "$out/machine.txt"

# one KWin for all rows
why_no_kwin=$(usable "$kwin_node")
if [ -z "$why_no_kwin" ]; then
  exec 9< <(exec dbus-daemon --session --nofork --print-address=1); bus_pid=$!
  read -r -t 10 DBUS_SESSION_BUS_ADDRESS <&9; export DBUS_SESSION_BUS_ADDRESS
  # the desktop's own depth moves whole windows between the eyes; the judges compare each window with itself
  for k in SunkLimit PoppedLimit ElementLimit; do kwriteconfig6 --file kwinrc --group StereoDepth --key $k 0; done
  x_before=$(ls /tmp/.X11-unix 2>/dev/null)
  KWIN_RENDER_NODES=$kwin_node KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 QT_LOGGING_RULES='kwin_*.debug=true' \
    kwin_wayland --virtual --xwayland --socket=mesa-rows --width $W --height $H > "$out/kwin.log" 2>&1 &
  kwin_pid=$!; x=
  for _ in $(seq 100); do
    kill -0 $kwin_pid 2>/dev/null || break
    # KWin opens the X11 socket itself and starts Xwayland at the first program: the new socket is its display
    x=$(comm -13 <(echo "$x_before") <(ls /tmp/.X11-unix 2>/dev/null) | head -1)
    [ -n "$x" ] && [ -S "$XDG_RUNTIME_DIR/mesa-rows" ] && break
    sleep 0.2
  done
  sleep 2
  if ! kill -0 $kwin_pid 2>/dev/null; then why_no_kwin="KWin ended at its start: $(tail -1 "$out/kwin.log" | cut -c1-160)"; kwin_pid=
  elif [ ! -S "$XDG_RUNTIME_DIR/mesa-rows" ]; then why_no_kwin="KWin did not open its Wayland socket in 20 s"
  elif ! ls -l /proc/$kwin_pid/fd 2>/dev/null | grep -q " $kwin_node\$"; then why_no_kwin="KWin runs, and not on $kwin_node"
  fi
  [ -z "$x" ] || export DISPLAY=":${x#X}"
  XAUTHORITY=$(ls "$XDG_RUNTIME_DIR"/xauth_* 2>/dev/null | head -1); [ -n "$XAUTHORITY" ] && export XAUTHORITY || unset XAUTHORITY
  export WAYLAND_DISPLAY=mesa-rows
fi
if [ -z "$why_no_kwin" ]; then say "KWin on ${kwin_node##*/}" pass "headless, $W x $H"
else say "KWin on ${kwin_node##*/}" fail "$why_no_kwin"; fi

children() { local c; for c in $(pgrep -P "$1"); do echo "$c"; children "$c"; done; }
opens() { # PID NODE: the program, or a program it started, has the card's node open
  local p; for p in "$1" $(children "$1"); do ls -l "/proc/$p/fd" 2>/dev/null | grep -q " $2\$" && return 0; done; return 1
}

ending() { # NAME STATUS: the row of a program's end
  case $2 in
    0) say "$1, its end" pass "it ended by itself with 0";;
    124|137) say "$1, its end" fail "it did not end by itself: stopped by this script after its 60 s";;
    *) if [ "$2" -gt 128 ]; then say "$1, its end" fail "it ended on SIG$(kill -l $(($2 - 128)))"; else say "$1, its end" fail "it ended with $2"; fi;;
  esac
}

show() { # NAME NODE KIND LOG-WORDS SECONDS-BEFORE PROGRAM...: runs the program on NODE and judges the screen; its log must say the words
  local name=$1 node=$2 kind=$3 words=$4 before=$5 log verdict rc end pid why on=''; shift 5
  [[ $name =~ ${ONLY:-.} ]] || return
  why=$(usable "$node"); [ -n "$why" ] || { [ -n "$why_no_kwin" ] && why="no KWin to show it: $why_no_kwin"; }
  [ -n "$why" ] || command -v "$1" > /dev/null || why="$1 is not installed"
  if [ -n "$why" ]; then say "$name" fail "$why"; return; fi
  log=$out/$(tr -c 'A-Za-z0-9\n' - <<< "$name").log
  DRI_PRIME=$(tag "$node") timeout -k 5 60 "$@" > "$log" 2>&1 & pid=$!
  sleep "$before"
  verdict=$("$bin/shot" $W "$kind" 1280 720 "${log%.log}.ppm"); rc=$?
  kill -0 $pid 2>/dev/null || { why="the program ended before its picture was judged: $({ grep -i 'error' "$log" || grep -v '^$' "$log" | tail -1; } | head -1 | sed 's/\x1b\[[0-9;]*m//g' | cut -c1-160)"; }
  [ -n "$why" ] || opens $pid "$node" || why="the program does not hold $node, so another card drew it"
  if [ -z "$why" ] && [ -n "$words" ]; then
    on=$(grep -hm1 -oiE -- "$words" "$log" "$log.mpv" 2>/dev/null | head -1)
    [ -n "$on" ] || why="its log has no line \"$words\"$(grep -hm1 -oiE '(using (hardware|software) decoding.*|could not .*vaapi.*)' "$log.mpv" 2>/dev/null | sed 's/^/; it says: /')"
  fi
  # nothing is stopped here: the program has a time of its own, and how it ends is judged
  wait $pid 2>/dev/null; end=$?; sleep 1
  kill -0 "$kwin_pid" 2>/dev/null || { why="KWin ended during this row"; why_no_kwin="KWin ended in an earlier row"; }
  if [ -n "$why" ]; then say "$name" fail "$why; the screen: $verdict"
  elif [ $rc != 0 ]; then say "$name" fail "$verdict"
  else say "$name" pass "$verdict${on:+; $on}"; fi
  # a compositor's own status says nothing of the program inside it: that one's is in the log
  if [ "$1" = gamescope ] && [ $end = 0 ]; then
    end=$(sed -n 's/^the game ended with \([0-9]*\)$/\1/p' "$log" | tail -1)
    [ -n "$end" ] || { say "$name, its end" fail "gamescope ended with 0 and the game inside it did not say how it ended"; return; }
  fi
  ending "$name" $end
}

browser() { # NAME NODE: a browser of the Chromium family for 20 s on this card; its log must not lose the graphics process
  local name=$1 node=$2 b='' p log pid why='' gpu='' lost
  [[ $name =~ ${ONLY:-.} ]] || return
  for p in chromium google-chrome-stable google-chrome brave-browser vivaldi-stable; do command -v $p > /dev/null && { b=$p; break; }; done
  [ -n "$b" ] || { say "$name" 'not run' "none installed"; return; }
  why=$(usable "$node"); [ -n "$why" ] || { [ -n "$why_no_kwin" ] && why="no KWin to show it: $why_no_kwin"; }
  if [ -n "$why" ]; then say "$name" fail "$why"; return; fi
  log=$out/$(tr -c 'A-Za-z0-9\n' - <<< "$name").log
  DRI_PRIME=$(tag "$node") timeout -k 10 60 "$b" --user-data-dir="$own/browser-${node##*/}" --no-first-run --password-store=basic \
    --ozone-platform=wayland --render-node-override="$node" --enable-logging=stderr ${BROWSER_ARGS:-} about:blank > "$log" 2>&1 & pid=$!
  sleep 20
  kill -0 $pid 2>/dev/null || why="$b ended within 20 s"
  for p in $(children $pid); do tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -q -- '--type=gpu-process' && gpu=$p; done
  [ -n "$why" ] || [ -n "$gpu" ] || why="$b runs without a graphics process"
  [ -n "$why" ] || opens "$gpu" "$node" || why="the graphics process of $b does not hold $node"
  lost=$(grep -m1 -oiE "GPU process (exited unexpectedly|isn't usable|has crashed)[^\"]*" "$log" | cut -c1-120)
  [ -z "$lost" ] || why="$b lost its graphics process $(grep -ciE 'GPU process (exited unexpectedly|has crashed)' "$log") times: $lost"
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 1
  if [ -n "$why" ]; then say "$name" fail "$why"
  else say "$name" pass "$("$b" --version 2>/dev/null | head -1) kept one graphics process on this card for 20 s; a browser has no end of its own and was asked to close"; fi
}

for n in "${nodes[@]}"; do
  c=${n##*/}; [ "$n" = "$kwin_node" ] && how="on KWin's card" || how="crossing to KWin's card"
  why=$(usable "$n")
  if [ -n "$why" ]; then say "$c modifier lists" fail "$why"
  else
    timeout 60 "$bin/modifier-lists" "$n" > "$out/$c-modifiers.txt" 2>&1; rc=$?
    # exit 2 is a list with a route missing: EGL has none on a card whose pictures are shared without modifiers
    said=$("$here/judge-list.sh" "$out/$c-modifiers.txt" "$(expected "$n")")
    [ $rc = 0 ] || [ $rc = 2 ] || said="fail"$'\t'"modifier-lists ended with $rc; ${said#*$'\t'}"
    say "$c modifier lists" "${said%%$'\t'*}" "${said#*$'\t'}"
    # Mesa's drirc defaults know a program by the name of its file
    mkdir -p "$own/covered"; cp "$bin/modifier-lists" "$own/covered/chromium"
    timeout 60 "$own/covered/chromium" --only vulkan --only egl "$n" > "$out/$c-modifiers-chromium.txt" 2>&1
    said=$("$here/judge-covered.sh" "$out/$c-modifiers.txt" "$out/$c-modifiers-chromium.txt")
    say "$c modifier lists as Chromium gets them" "${said%%$'\t'*}" "${said#*$'\t'}"
  fi
  # Every Vulkan program opens every card before it chooses one, so an open node does not say which card drew: the names do.
  # radv calls the card "(RADV HAINAN)" where radeonsi calls it "(radeonsi, hainan, ...)".
  chip=$(sed -n 's/^vulkan: .*(RADV \([A-Z0-9_]*\)).*/\1/p' "$out/$c-modifiers.txt" 2>/dev/null)
  vk=pci; [ -n "$why" ] || vk="$(tag "$n")!"
  gl="renderer:.*${chip:+radeonsi, *$chip}" vk_says="device .*${chip:+RADV $chip}"
  show "$c OpenGL window $how" "$n" mono "$gl" 4 "$bin/window" egl mono 14
  show "$c Vulkan window $how" "$n" mono "$vk_says" 4 env DRI_PRIME="$vk" PATTERN=1 END=1 PHASES=1:14 W=1280 H=720 "$bin/vk-views"
  show "$c GLX pair $how" "$n" pair "$gl" 4 "$bin/window" glx pair 14
  show "$c EGL pair $how" "$n" pair "$gl" 4 "$bin/window" egl pair 14
  show "$c Vulkan pair $how" "$n" pair "$vk_says" 4 env DRI_PRIME="$vk" PATTERN=1 END=1 PHASES=2:14 W=1280 H=720 "$bin/vk-views"
  for api in vulkan opengl; do
    log=$out/$(tr -c 'A-Za-z0-9\n' - <<< "$c mpv $api $how").log
    show "$c mpv $api $how" "$n" film "Using hardware decoding \(vaapi\)" 7 mpv --no-audio --loop-file=1 --fs --hwdec=vaapi \
      --vo=gpu-next --gpu-api=$api --log-file="$log.mpv" "$here/film.mkv"
  done
  show "$c game inside gamescope $how" "$n" mono "$gl" 9 gamescope --backend wayland -w 1280 -h 720 -W 1280 -H 720 \
    -- bash -c '"$@"; echo "the game ended with $?"' game "$bin/window" glx mono 18
  browser "$c Chromium browser $how" "$n"
done
[ ${#nodes[@]} -gt 1 ] || echo "one card: no row shows a picture crossing between cards"
judged=0; for n in "${nodes[@]}"; do [ -n "$(expected "$n")" ] && judged=$((judged + 1)); done; unjudged=$((${#nodes[@]} - judged))
echo "$row rows, $((row - failed - informed - not_run)) passed, $failed failed, $informed for information, $not_run not run; $unjudged of ${#nodes[@]} cards not judged$([ $unjudged = 0 ] || echo ' (no EXPECT)'); logs and captures in $out" | tee -a "$out/rows.txt"
[ $unjudged = 0 ] || exit 3
[ $failed = 0 ] || exit 1
exit 0
