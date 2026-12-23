#!/bin/bash
# Static test of the build scripts that pass the host's provenance facts into their container (ORDER 394b): each one that
# calls sparky_provenance_init must source build-provenance.sh, call it before its docker run, and give that docker run
# "${SPARKY_PROV_ARGS[@]}". Red on broken copies. Also prints the scripts that end in check-debs without being wired.
# Usage: bash test-wiring.sh
set -euo pipefail
OS=$(cd "$(dirname "$0")/../.." && pwd)
fail=0
wired_ok() {  # wired_ok FILE
	local f=$1
	bash -n "$f" || return 1
	grep -q 'build-provenance.sh"$' "$f" || { echo "$f: does not source build-provenance.sh"; return 1; }
	local init run
	init=$(grep -n '^[[:space:]]*sparky_provenance_init ' "$f" | head -1 | cut -d: -f1)
	# the container starts at docker run, or at docker create where a script records the container's ID before docker start
	run=$(grep -n -E 'docker (run|create)' "$f" | grep -v '^[0-9]*:#' | head -1 | cut -d: -f1)
	[ -n "$init" ] && [ -n "$run" ] && [ "$init" -lt "$run" ] || { echo "$f: sparky_provenance_init is not before the container starts"; return 1; }
	# grep -c reads to the end: with grep -q, sed's next 4 KB block met a closed pipe (SIGPIPE) and pipefail failed a wired script under load
	sed -n "${run},\$p" "$f" | grep -c '"${SPARKY_PROV_ARGS\[@\]}"' >/dev/null || { echo "$f: the launch lacks \"\${SPARKY_PROV_ARGS[@]}\""; return 1; }
}
n=0
while IFS= read -r f; do
	n=$((n + 1))
	if wired_ok "$f"; then :; else fail=1; fi
done < <(grep -rlE '^[[:space:]]*sparky_provenance_init ' "$OS/packages" "$OS/release" "$OS/upstream" --include=*.sh)
echo "$n wired build scripts checked"
[ "$n" -ge 19 ] || { echo "FAIL: fewer wired scripts than expected ($n)"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$OS/packages/kwin/build.sh" "$T/ok.sh"; wired_ok "$T/ok.sh" && echo "ok   green  kwin/build.sh" || { echo "FAIL green kwin"; fail=1; }
sed 's/"${SPARKY_PROV_ARGS\[@\]}" //' "$T/ok.sh" > "$T/noargs.sh"
sed '/^sparky_provenance_init /d' "$T/ok.sh" > "$T/noinit.sh"
sed '/build-provenance.sh"$/d' "$T/ok.sh" > "$T/nosource.sh"
# the same script written with docker create and docker start is wired too, and its broken copies are red
sed 's/docker run\b/docker create/' "$T/ok.sh" > "$T/create.sh"
grep -q 'docker create' "$T/create.sh" && wired_ok "$T/create.sh" && echo "ok   green  the create form" || { echo "FAIL green the create form"; fail=1; }
sed 's/"${SPARKY_PROV_ARGS\[@\]}" //' "$T/create.sh" > "$T/create-noargs.sh"
sed '/^sparky_provenance_init /d' "$T/create.sh" > "$T/create-noinit.sh"
for c in noargs noinit nosource create-noargs create-noinit; do
	if wired_ok "$T/$c.sh" >/dev/null 2>&1; then echo "FAIL red $c: accepted"; fail=1; else echo "ok   red  $c"; fi
done
# ORDER 412: a host driver (a docker run in packages/ or release/) whose container reaches the Lean Code gate must pass the
# host facts or say why it cannot: sparky_provenance_init / provenance_args(), or SPARKY_PROVENANCE_OPTOUT with its reason
# (calling release/build-dh-lean.sh counts: that script calls sparky_provenance_init itself).
# Otherwise lean.release check-debs now stops the build with a message; this finds it before a build is wasted.
audit_driver() {  # audit_driver FILE
	grep -qE 'docker (run|create|exec)|"docker", ?"run"|'"'docker', 'run'" "$1" || return 0
	grep -qE 'check-debs|build-in-container|build-lc|build-dh-lean|build-entry' "$1" || return 0
	grep -qE '^[[:space:]]*sparky_provenance_init |provenance_args\(|SPARKY_PROVENANCE_OPTOUT|release/build-dh-lean\.sh' "$1"
}
m=0
while IFS= read -r f; do
	m=$((m + 1))
	audit_driver "$f" || { echo "FAIL: ${f#$OS/} runs a container that reaches the gate and neither calls sparky_provenance_init nor sets SPARKY_PROVENANCE_OPTOUT"; fail=1; }
done < <(grep -rlE 'check-debs|build-in-container|build-lc|build-dh-lean|build-entry' "$OS/packages" "$OS/release" "$OS/upstream" --include=*.sh --include=*.py | grep -v '/tests/')
echo "$m files that reach the gate audited for a provenance call or opt-out"
printf '%s\n' '#!/bin/bash' 'docker run --pull=never --rm img bash /tools/build-in-container.sh' > "$T/driver-bad.sh"
cp "$T/driver-bad.sh" "$T/driver-ok.sh"; sed -i '2i sparky_provenance_init img' "$T/driver-ok.sh"
audit_driver "$T/driver-bad.sh" && { echo "FAIL red driver-bad: accepted"; fail=1; } || echo "ok   red  driver without the call"
audit_driver "$T/driver-ok.sh" && echo "ok   green driver with the call" || { echo "FAIL green driver-ok"; fail=1; }
echo "-- scripts that run lean.release check-debs from a folder with no wired script (they record the finish time and files only):"
for d in $(grep -rl 'lean.release check-debs' "$OS/packages" "$OS/upstream" "$OS/release" --include=*.sh --include=*.py | xargs -n1 dirname | sort -u); do
	grep -lqE '^[[:space:]]*sparky_provenance_init ' "$d"/*.sh 2>/dev/null || echo "   ${d#$OS/}"
done
# ORDER 421b: the same call gives every build its source date; no script that writes a source may read the clock or pack an
# unnormalized tree (tests/reproducible-sources/test.sh, in a container, proves the bytes; this is its static half)
if git -C "$OS/.." rev-parse --git-dir >/dev/null 2>&1; then
	python3 "$OS/tests/reproducible-sources/check_producers.py" "$OS/.." || fail=1
fi
python3 "$OS/tests/supply-chain/check-container-core.py" "$OS/.." || fail=1
python3 "$OS/tests/supply-chain/test-container-core.py" || fail=1
# row 1358: no container gives root a writable view of the build host's kernel settings
python3 "$OS/tests/supply-chain/check-host-proc.py" "$OS/.." || fail=1
PYTHONDONTWRITEBYTECODE=1 python3 "$OS/tests/supply-chain/test-host-proc.py" || fail=1
# row 1367: the one docker build of the tree asks no registry for a missing image (a stand-in docker)
PYTHONDONTWRITEBYTECODE=1 python3 "$OS/tests/supply-chain/test-dockerfile-images.py" || fail=1
# row 1367: the mount steps of the ISO scripts and the launchers' waits; and the helper itself, with a stand-in docker (about 90 s)
bash "$OS/tests/supply-chain/test-build-loops.sh" "$OS/.." || fail=1
(cd "$OS" && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest lean.tests.test_provenance_init) || { echo "FAIL: the launchers' helper (lean/tests/test_provenance_init.py)"; fail=1; }
PYTHONDONTWRITEBYTECODE=1 python3 "$OS/tests/supply-chain/test-smoke-notes.py" || fail=1
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILED"; exit 1; }
