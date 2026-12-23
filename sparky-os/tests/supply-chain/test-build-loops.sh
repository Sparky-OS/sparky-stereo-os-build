#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
# Two shell forms that go on after a failure without a word (row 1367). Starts no container and mounts nothing.
#   1. mounts() of iso-build/rootfs.sh and pack.sh, run with a stand-in `mount` that fails once: the script must stop there. A
#      failure inside `A || { B && C; }` does not stop a `set -e` script when B is what fails; inside `A || { B; C; }` it does.
#   2. a wait whose condition is a question to Docker (`while [ "$(docker inspect ...)" = true ]`): one question without an answer
#      ends the wait, and a disk guard inside it ends with it. The end of a container is `docker wait`, in the background.
# Usage: bash test-build-loops.sh [BUILD_ROOT]
set -euo pipefail
ROOT=$(cd "${1:-$(dirname "$0")/../../..}" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0 rows=0
for script in rootfs.sh pack.sh; do
	{ echo 'set -eu; R=$1; FAIL=$2'
	  echo 'mountpoint() { return 1; }'
	  echo 'mount() { case "$*" in *"$FAIL"*) echo "stand-in mount failed: $*" >&2; return 32 ;; esac; echo "$*" >> $R/done; }'
	  sed -n '/^mounts() {/,/^}/p' "$ROOT/sparky-os/iso-build/$script"
	  echo 'mounts; echo WENT-ON'; } > "$T/$script"
	grep -q 'remount,bind,ro' "$T/$script" || { echo "FAIL: no read-only mount found in mounts() of $script"; fail=1; }
	for shell in bash dash; do
		command -v $shell > /dev/null || continue
		for form in '--bind R/proc/sys R/proc/sys' 'remount,bind,ro R/proc/sys' '--bind R/proc/sysrq-trigger R/proc/sysrq-trigger' 'remount,bind,ro R/proc/sysrq-trigger' 'no such mount'; do
			rm -rf "$T/root"; mkdir -p "$T/root/etc" "$T/root/proc/sys"; : > "$T/root/proc/sysrq-trigger"
			# a form that ends the line: /proc/sys is also the start of /proc/sysrq-trigger
			said=$($shell "$T/$script" "$T/root" "${form//R\/proc/$T/root/proc}" 2>&1) && status=0 || status=$?
			rows=$((rows + 1))
			if [ "$form" = 'no such mount' ]; then
				[ $status = 0 ] && [ "$(grep -c 'remount,bind,ro' "$T/root/done")" = 2 ] || { echo "FAIL: $script under $shell, nothing fails: exit $status, $said"; fail=1; }
			elif [ $status = 0 ] || grep -q WENT-ON <<< "$said"; then
				echo "FAIL: $script under $shell goes on when \`mount $form\` fails"; fail=1
			fi
		done
	done
done
echo "$rows rows of mounts() with a mount that fails"
loops=$(cd "$ROOT" && git ls-files -co --exclude-standard '*.sh' | grep -v '/test-build-loops\.sh$' | xargs -d '\n' grep -nE '^[^#]*\b(while|until)\b.*\$\(docker (container )?(inspect|ps)\b' /dev/null || true)
[ -z "$loops" ] || { echo "FAIL: a wait that one unanswered question ends; follow \`docker wait NAME &\` with kill -0:"; echo "$loops"; fail=1; }
[ $fail = 0 ] && echo "ok   the mount steps stop, and no wait hangs on a question" || exit 1
