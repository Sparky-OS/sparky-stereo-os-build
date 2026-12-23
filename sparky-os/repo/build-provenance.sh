#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/04
# Copyright 2026 under the GNU GPL3 License
# The facts of a package build that only the host knows, passed into the build container (ORDER 394b).
# A build script sources this file and, right before its `docker run`, calls
#     sparky_provenance_init IMAGE
# then adds "${SPARKY_PROV_ARGS[@]}" to the docker run line. The container's `lean.release check-debs` writes the build
# record beside the .deb files from these values (sparky-os/lean/buildrecord.py); make-provenance.py reads it.
# Facts: the build repository's commit (and whether sparky-os differs from it), the image's id, an invocation id,
# the moment the script started. A fact that cannot be read is said on stderr and left out; the record then lists it
# as unrecorded and the statement reports the gap. SPARKY_PROVENANCE_REQUIRED=1 stops the script instead.
# ORDER 421b: the same call gives the build its source date. The date of a source package belongs to its recipe, never to
# the clock (repo/reproducible.py, ORDER 421): SOURCE_DATE_EPOCH as the caller set it, else the committer date of the last
# commit touching the calling script's folder (a clean tree is required). The call then exports SOURCE_DATE_EPOCH and
# SOURCE_DATE_RFC2822 (the changelog trailer date, UTC), and SPARKY_PROV_ARGS carries both into the container with
# reproducible.py mounted at /run/reproducible.py (inner scripts normalize debian/ with it before dpkg-source -b).
# There is no clock fallback: a recipe with no date stops the call (return 1) and says why and what to set.
# ORDER 1358: SPARKY_PROV_ARGS also declares the container to the programs inside it (container=docker, the variable systemd's
# container interface defines; Docker sets none). Debian's procps reads it from process 1: without it, its trigger runs
# `sysctl --system` during a dependency install, and on 2026-12-23 that changed the build host's kernel.core_pattern.
# Usage: . build-provenance.sh; sparky_provenance_init IMAGE [RECIPE_DIR]   (RECIPE_DIR defaults to the caller script's folder)
SPARKY_PROV_ARGS=()
sparky_provenance_init() {
	local image=${1:?image} tree commit='' dirty=0 id='' digests='' invocation started why=() recipe basis date_error
	tree=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
	recipe=${2:-$(dirname "${BASH_SOURCE[1]}")}
	if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
		basis=${SPARKY_SOURCE_DATE_BASIS:-environment}      # a caller that took the date from somewhere else says where
	else
		basis="the last commit touching ${recipe#"$tree"/}"
	fi
	if ! SOURCE_DATE_EPOCH=$(python3 "$tree/sparky-os/repo/reproducible.py" epoch "$recipe") ||
			! SOURCE_DATE_RFC2822=$(python3 "$tree/sparky-os/repo/reproducible.py" rfc2822 "$SOURCE_DATE_EPOCH"); then
		echo "provenance: no source date for $recipe, stopping (see above)" >&2
		return 1
	fi
	export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
	if commit=$(git -C "$tree" rev-parse --verify HEAD 2>/dev/null) && [ "${#commit}" = 40 ]; then
		[ -z "$(git -C "$tree" status --porcelain --untracked-files=normal -- sparky-os 2>/dev/null)" ] || dirty=1
	else
		commit=''; why+=("$tree is not a git checkout with a commit")
	fi
	if id=$(docker image inspect --format '{{.Id}}' "$image" 2>/dev/null) && [[ $id =~ ^sha256:[0-9a-f]{64}$ ]]; then
		digests=$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null || true)
	else
		id=''; why+=("docker image inspect $image gave no id")
	fi
	invocation=$(cat /proc/sys/kernel/random/uuid)
	started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
	if [ "${#why[@]}" -gt 0 ]; then
		printf 'provenance: NOT recorded: %s\n' "${why[@]}" >&2
		if [ "${SPARKY_PROVENANCE_REQUIRED:-}" = 1 ]; then
			echo "provenance: SPARKY_PROVENANCE_REQUIRED=1, stopping" >&2
			return 1
		fi
	fi
	SPARKY_PROV_ARGS=(-e container=docker -e "SPARKY_BUILD_INVOCATION=$invocation" -e "SPARKY_BUILD_STARTED=$started"
		-e "SPARKY_BUILD_IMAGE_NAME=$image" -e "SPARKY_PROVENANCE_REQUIRED=${SPARKY_PROVENANCE_REQUIRED:-}"
		-e "SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH" -e "SOURCE_DATE_RFC2822=$SOURCE_DATE_RFC2822" -e "SPARKY_SOURCE_DATE_BASIS=$basis"
		--mount "type=bind,src=$tree/sparky-os/repo/reproducible.py,dst=/run/reproducible.py,readonly")
	[ -z "$commit" ] || SPARKY_PROV_ARGS+=(-e "SPARKY_BUILD_COMMIT=$commit" -e "SPARKY_BUILD_DIRTY=$dirty")
	[ -z "$id" ] || SPARKY_PROV_ARGS+=(-e "SPARKY_BUILD_IMAGE_ID=$id" -e "SPARKY_BUILD_IMAGE_REPO_DIGESTS=$digests")
}

# Root and the open system paths, apart (row 1358). The Lean Code gate's bubblewrap mounts its own /proc, which the kernel
# refuses while Docker's read-only and masked paths lie over the container's; with those paths open, root in the container
# writes the build host's kernel settings (/proc/sys, /proc/sysrq-trigger). So no container ever has both:
#   - a container that is never root (docker run --user) takes "${SPARKY_OPEN_ARGS[@]}";
#   - a container whose recipe installs packages as root keeps Docker's default rights. Its launcher calls
#         sparky_build_user_init
#     after sparky_provenance_init, and puts sparky_build_serve before the docker command that waits for the container
#     (`sparky_build_serve docker run ...`, `... docker start -a NAME`, `... docker wait NAME`). The recipe runs its
#     dpkg-buildpackage, and any other step that reaches the gate, through
#         bash /run/as-build-user.sh USER COMMAND...            (repo/as-build-user.sh)
#     and sparky_build_serve answers: it commits the container and runs that command from the copy as the build user.
# tests/supply-chain/check-host-proc.py refuses these options anywhere else.
SPARKY_OPEN_ARGS=(--security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined
	--security-opt no-new-privileges --cap-drop ALL)
SPARKY_BUILD_USER_DIR='' SPARKY_BUILD_LABEL=''
# Adds to SPARKY_PROV_ARGS the two folders the sides meet in: ask (the container writes) and answer (only this side writes).
sparky_build_user_init() {
	local tree
	tree=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
	SPARKY_BUILD_LABEL=$(cat /proc/sys/kernel/random/uuid)
	SPARKY_BUILD_USER_DIR=$(mktemp -d "${TMPDIR:-/tmp}/sparky-build-user.XXXXXXXX") || return 1
	mkdir "$SPARKY_BUILD_USER_DIR/ask" "$SPARKY_BUILD_USER_DIR/answer" && mkfifo "$SPARKY_BUILD_USER_DIR/ask/requests" || return 1
	SPARKY_PROV_ARGS+=(--label "sparky.build=$SPARKY_BUILD_LABEL"
		--mount "type=bind,src=$SPARKY_BUILD_USER_DIR/ask,dst=/run/sparky-build-user"
		--mount "type=bind,src=$SPARKY_BUILD_USER_DIR/answer,dst=/run/sparky-build-answer,readonly"
		--mount "type=bind,src=$tree/sparky-os/repo/as-build-user.sh,dst=/run/as-build-user.sh,readonly")
}
# Runs the docker command given and, until it ends, answers its container's requests. Exit status and output are the command's own.
# SPARKY_BUILD_USER_IDS, when set, is a file that gets the ID of each build user's container.
sparky_build_serve() (
	[ -p "$SPARKY_BUILD_USER_DIR/ask/requests" ] || { echo "sparky_build_serve: call sparky_build_user_init first (one call for one container)" >&2; exit 125; }
	set +e
	trap 'rm -rf "$SPARKY_BUILD_USER_DIR"' EXIT
	trap 'docker ps -q --filter "label=sparky.build=$SPARKY_BUILD_LABEL" | xargs -r docker kill > /dev/null' INT TERM
	exec 3<> "$SPARKY_BUILD_USER_DIR/ask/requests"
	"$@" 3>&- <&0 &
	job=$!
	while :; do
		if read -r -t 1 -u 3 n uid gid more; then
			# the request comes from inside the container: three words of a known shape, nothing else is taken from it
			if [[ $n =~ ^[A-Za-z0-9]{8}$ && $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ && -z $more && ! -e $SPARKY_BUILD_USER_DIR/answer/$n ]]; then
				sparky_build_user_run "$n" "$uid" "$gid"
			else
				echo "sparky_build_serve: a request of an unknown shape was refused" >&2
			fi
		elif ! kill -0 "$job" 2>/dev/null; then
			break
		fi
	done
	wait "$job"
)
sparky_build_user_run() {  # REQUEST UID GID
	local answer=$SPARKY_BUILD_USER_DIR/answer/$1 image=sparky-build-user:$SPARKY_BUILD_LABEL-$1
	local from name cpus memory shm user status=125 limits=() elsewhere
	from=$(docker ps -q --no-trunc --filter "label=sparky.build=$SPARKY_BUILD_LABEL")
	if [[ $from =~ ^[0-9a-f]{64}$ ]] && docker commit --change 'LABEL sparky.build=' "$from" "$image" > /dev/null; then
		IFS='|' read -r name cpus memory shm < <(docker inspect -f \
			'{{.Name}}|{{.HostConfig.NanoCpus}}|{{.HostConfig.Memory}}|{{.HostConfig.ShmSize}}' "$from")
		[ "$cpus" = 0 ] || limits+=(--cpus "$(printf '%d.%09d' $((cpus / 1000000000)) $((cpus % 1000000000)))")
		if docker inspect -f '{{json .HostConfig}}' "$from" | grep -qE '"Tmpfs":\{"|"Type":"tmpfs"'; then
			echo "sparky_build_serve: this container has a --tmpfs, which no second container can see: use a volume of type tmpfs (waterfox-yt3d/build-browser.sh)" > "$answer.said"
		elif user=$(docker create --pull=never --ulimit core=1 --name "${name#/}-user-$1" --volumes-from "$from" --network "container:$from" \
			--memory "$memory" --shm-size "$shm" "${limits[@]}" --user "$2:$3" "${SPARKY_OPEN_ARGS[@]}" \
			--entrypoint "" "$image" bash /run/as-build-user.sh --enter "$1"); then
			[ -z "${SPARKY_BUILD_USER_IDS:-}" ] || echo "$user" >> "$SPARKY_BUILD_USER_IDS"
			if docker start "$user" > /dev/null; then
				# the command ends with the container that asked for it
				while [ "$(docker inspect -f '{{.State.Running}}' "$user")" = true ]; do
					[ "$(docker inspect -f '{{.State.Running}}' "$from" 2>/dev/null)" = true ] || docker kill "$user" > /dev/null
					sleep 1
				done
				status=$(docker inspect -f '{{.State.ExitCode}}' "$user")
			fi
			elsewhere=$(docker diff "$user" | grep -vE '^. /(tmp|var/tmp|run|dev|proc|home)(/|$)')
			[ -z "$elsewhere" ] || printf 'as-build-user: written outside the mounts, left behind in the build user container:\n%s\n' "$(head -20 <<< "$elsewhere")" > "$answer.said"
			docker rm "$user" > /dev/null
		fi
		docker image rm "$image" > /dev/null
	fi
	[[ $status =~ ^[0-9]+$ ]] || status=125
	echo "$status" > "$answer.status" && mv "$answer.status" "$answer"
}
