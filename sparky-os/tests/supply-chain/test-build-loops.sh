#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
# Shell forms that go on after a failure without a word (row 1367). Starts no container and mounts nothing.
#   1. mounts() of iso-build/rootfs.sh and pack.sh, run with a stand-in `mount` that fails once: the script must stop there. A
#      failure inside `A || { B && C; }` does not stop a `set -e` script when B is what fails; inside `A || { B; C; }` it does.
#   2. a wait whose condition is a question to Docker (`while [ "$(docker inspect ...)" = true ]`): one question without an answer
#      ends the wait, and a disk guard inside it ends with it. The end of a container is `docker wait`, in the background.
#   3. a disk guard that follows a bare `docker wait NAME &`: that client can fail while the container runs, and the guard ends with it.
#      Each guarded() of the tree is run with a stand-in docker whose first wait fails; a bare wait anywhere else is refused.
#   4. a clean-up trap that hides why it could not clean: the one of nvidia-legacy-580xx-kernel-dkms, with the image away.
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
# 3. FAILS: how many docker wait fail before one tells the end; FREE: what df says from the start on; the container ends when killed
cat > "$T/guard-head" <<'HEAD'
set -uo pipefail
WORK=$1 FAILS=$2 FREE=$3 CODE=$4 disk=/ floor=1000
docker() {
	case $1 in
	wait) echo x >> "$WORK/waits"
		[ "$(wc -l < "$WORK/waits")" -gt "$FAILS" ] || { echo 'Cannot connect to the Docker daemon' >&2; return 1; }
		n=0; until [ -e "$WORK/killed" ] || [ $n -ge 15 ]; do command sleep 0.02; n=$((n + 1)); done
		if [ -e "$WORK/killed" ]; then echo 137; else echo "$CODE"; fi ;;
	kill) : > "$WORK/killed" ;;
	esac
}
df() { echo Avail; if [ -e "$WORK/disk-lowest-free-bytes.job" ]; then echo "$FREE"; else echo 5000; fi; }
sleep() { command sleep 0.02; }
HEAD
guards=$(cd "$ROOT" && git ls-files -co --exclude-standard '*.sh' | grep -v '/test-build-loops\.sh$' | xargs -d '\n' grep -lE '^guarded\(\) \{' /dev/null || true)
[ -n "$guards" ] || { echo "FAIL: no guarded() found in the tree"; fail=1; }
n=0
while read -r script; do
	{ cat "$T/guard-head"; sed -n '/^guarded() {/,/^}/p' "$ROOT/$script"; echo 'guarded job'; } > "$T/guard.sh"
	#         the row | waits that fail | bytes free | the build ends with | the guard must end | and say
	while IFS='|' read -r row fails free code want say; do
		rm -rf "$T/work"; mkdir "$T/work"; n=$((n + 1))
		said=$(timeout 20 bash "$T/guard.sh" "$T/work" "$fails" "$free" "$code" 2>&1) && status=0 || status=$?
		[ "$status" = "$want" ] && grep -q "$say" <<< "$said" || { echo "FAIL: guarded() of $script, $row: exit $status, said: ${said:-nothing}"; fail=1; }
	done <<< 'a build that passes|0|5000|0|0|^
a build that fails|0|5000|7|1|^
a full disk|0|10|0|1|job killed
one failed wait, then a full disk|1|10|0|1|job killed
one failed wait, the build passes|1|5000|0|0|asking again
Docker never answers|99|5000|0|1|counts as failed'
done <<< "$guards"
echo "$n rows of a disk guard"
bare=$(cd "$ROOT" && git ls-files -co --exclude-standard '*.sh' | grep -vE '/test-build-loops\.sh$|/repo/build-provenance\.sh$' | xargs -d '\n' grep -nE '^[^#]*\bdocker wait\b[^|;&]*(>[^&]*)?&[[:space:]]*(#.*)?$' /dev/null | grep -v 'sparky_build_serve docker wait' || true)
while IFS=: read -r script line _; do
	[ -n "$script" ] || continue
	sed -n '/^guarded() {/,/^}/p' "$ROOT/$script" | grep -qxF "$(sed -n "${line}p" "$ROOT/$script")" || { echo "FAIL: $script:$line follows a bare docker wait, which can fail while the container runs: sparky_build_serve docker wait, or guarded() of craft-suite/build.sh"; fail=1; }
done <<< "$bare"
# 4. the folder cannot be removed as the person: root in the build's image gives it back; the image is away
nvidia=$ROOT/sparky-os/packages/nvidia-legacy-580xx-kernel-dkms/build.sh
for image in away here; do
	mkdir -p "$T/kept-$image/deep"; : > "$T/kept-$image/deep/file"; chmod 555 "$T/kept-$image/deep"
	{ echo 'set -euo pipefail; WORK=$1 HELD=$2 IMAGE=stand-in:1'
	  echo 'docker() { [ "$HELD" = here ] || { echo "Error response from daemon: No such image: stand-in:1" >&2; return 125; }; chmod 755 "$WORK/deep"; }'
	  sed -n -e '/^cleanup() {/,/^}/p' -e '/^trap .*EXIT$/p' "$nvidia"
	  echo 'echo "the build stops" >&2; exit 3'; } > "$T/trap.sh"
	said=$(bash "$T/trap.sh" "$T/kept-$image" $image 2>&1) && status=0 || status=$?
	[ $status = 3 ] || { echo "FAIL: the clean-up trap of $nvidia changes the build's exit status 3 to $status"; fail=1; }
	if [ $image = here ]; then
		[ ! -e "$T/kept-$image" ] || { echo "FAIL: the clean-up trap of $nvidia leaves its folder: $said"; fail=1; }
	else
		grep -q 'No such image' <<< "$said" && grep -q "$T/kept-$image still holds" <<< "$said" || { echo "FAIL: the clean-up trap of $nvidia hides why its folder stays: $said"; fail=1; }
		chmod 755 "$T/kept-$image/deep"
	fi
done
[ $fail = 0 ] && echo "ok   the mount steps stop, no wait hangs on a question or ends on a failed one, and the clean-up says what it could not do" || exit 1
