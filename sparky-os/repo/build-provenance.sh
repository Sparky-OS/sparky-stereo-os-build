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
# Row 1367: an image that is not on this machine stops the call (return 1) and is named, and SPARKY_PROV_ARGS carries --pull=never:
# Docker would otherwise ask a registry for it, and before that the person's credential helper, which may open a passphrase window.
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
	local image=${1:?image} tree commit='' dirty=0 id='' digests='' invocation started why=() recipe basis said
	tree=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
	recipe=${2:-$(dirname "${BASH_SOURCE[1]}")}
	SPARKY_BUILD_RECIPE=$(cd "$recipe" && pwd) || return 1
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
		id='' said=$(docker image inspect "$image" 2>&1 > /dev/null | tr -s '\n' ' ') || true
		if [[ ${said,,} =~ no\ such\ image|image\ not\ known ]]; then
			echo "provenance: the image $image is not on this machine, stopping: build or load it first or, for a public image, run \"docker pull $image\" yourself at a terminal (a build never asks a registry for one)" >&2
			return 1
		fi
		why+=("docker image inspect $image gave no id: ${said:-no answer}")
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
	SPARKY_PROV_ARGS=(--pull=never -e container=docker -e "SPARKY_BUILD_INVOCATION=$invocation" -e "SPARKY_BUILD_STARTED=$started"
		-e "SPARKY_BUILD_IMAGE_NAME=$image" -e "SPARKY_PROVENANCE_REQUIRED=${SPARKY_PROVENANCE_REQUIRED:-}"
		-e "SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH" -e "SOURCE_DATE_RFC2822=$SOURCE_DATE_RFC2822" -e "SPARKY_SOURCE_DATE_BASIS=$basis"
		--mount "type=bind,src=$tree/sparky-os/repo/reproducible.py,dst=/run/reproducible.py,readonly")
	[ -z "$commit" ] || SPARKY_PROV_ARGS+=(-e "SPARKY_BUILD_COMMIT=$commit" -e "SPARKY_BUILD_DIRTY=$dirty")
	[ -z "$id" ] || SPARKY_PROV_ARGS+=(-e "SPARKY_BUILD_IMAGE_ID=$id" -e "SPARKY_BUILD_IMAGE_REPO_DIGESTS=$digests")
}

# Root and the open system paths, apart (row 1358). The Lean Code gate's bubblewrap mounts its own /proc, which the kernel
# refuses while Docker's read-only and masked paths lie over the container's; with those paths open, root in the container
# writes the build host's kernel settings (/proc/sys, /proc/sysrq-trigger). So no container ever has both:
#   - a container that is never root (docker run --user) takes "${SPARKY_OPEN_ARGS[@]}"; a launcher that gives it the starter's
#     own number (--user "$(id -u):$(id -g)") calls sparky_never_root first, because that number is root's when root starts it;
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
sparky_never_root() {
	[ "$(id -u)" != 0 ] || { echo "$0: started as root: its container would be root's, with the host's system paths open. Start it as an ordinary user" >&2; exit 1; }
}
SPARKY_BUILD_USER_DIR='' SPARKY_BUILD_LABEL='' SPARKY_BUILD_BY=''
# What a build leaves on the station carries labels: sparky.build (the recipe's container; a number for each call),
# sparky.build.step (the same number, on the build user's container and its image), sparky.build.recipe (the recipe's folder)
# and sparky.build.by (the launcher: this boot, PID namespace, PID and start time). HUP, TERM, a Ctrl-C (INT to the group) and the launcher's own end
# take all of it away. What nothing can trap (both halves of the launcher killed, a power cut) is found by those labels, and
# by the folder in TMPDIR, at the next start of the same recipe, which removes it and says so before it begins.
sparky_build_by() {  # PID: the launcher as a label; nothing and 1 when that process has ended
	local pid=$1 stat
	stat=$(cat "/proc/$pid/stat" 2>/dev/null) && stat=${stat##*) } && [[ $stat != [ZX]* ]] || return 1
	set -- $stat
	echo "$(cat /proc/sys/kernel/random/boot_id)/$(readlink /proc/self/ns/pid)/$pid/${20}"
}
sparky_build_ended() {  # LABEL: true when the launcher it names has ended; one in another PID namespace is not ours to judge
	local boot space pid start
	IFS=/ read -r boot space pid start <<< "$1"
	[[ $pid =~ ^[0-9]+$ && $start =~ ^[0-9]+$ ]] || return 1
	[ "$boot" = "$(cat /proc/sys/kernel/random/boot_id)" ] || return 0
	[ "$space" = "$(readlink /proc/self/ns/pid)" ] && [ "$(sparky_build_by "$pid")" != "$1" ]
}
# Removes every container (with its unnamed volumes) and image that holds LABEL=VALUE, one at a time; says what it could not.
sparky_build_clear() {
	local id left
	for id in $(docker ps -aq --filter "label=$1"); do docker rm -f -v "$id" > /dev/null 2>&1; done
	for id in $(docker images -q --filter "label=$1"); do docker image rm -f "$id" > /dev/null 2>&1; done
	if ! left=$(docker ps -aq --filter "label=$1" && docker images -q --filter "label=$1"); then
		echo "sparky_build_serve: Docker does not say whether anything with the label $1 is left; the next start of this recipe looks again" >&2
	elif [ -n "$left" ]; then
		echo "sparky_build_serve: could not remove $(xargs <<< "$left") (label $1); the next start of this recipe tries again" >&2
	fi
}
sparky_build_leftovers() {  # what an earlier start of this recipe left when it was killed: removed, and said
	local folder by recipe number id step state name rows
	for folder in "${TMPDIR:-/tmp}"/sparky-build-user.*; do
		{ read -r by && read -r recipe && read -r number; } 2>/dev/null < "$folder/owner" || continue
		[ "$recipe" = "$SPARKY_BUILD_RECIPE" ] && sparky_build_ended "$by" || continue
		rows=$(docker ps -a --filter "label=sparky.build=$number" --format '{{.Names}}') || return 1
		echo "sparky_build_user_init: an earlier build of $recipe was killed; removing its folder $folder${rows:+ and its container $(xargs <<< "$rows")}" >&2
		sparky_build_clear "sparky.build=$number"; sparky_build_clear "sparky.build.step=$number"
		rm -rf "$folder"
	done
	# with the folder gone too: a step's container is never kept on purpose, a recipe's own only while it runs. One that has ended may be
	# kept for its files (its launcher ended before its docker rm, or never removes it): it is named and left
	rows=$(docker ps -a --filter "label=sparky.build.recipe=$SPARKY_BUILD_RECIPE" \
		--format '{{.ID}}|{{.Label "sparky.build.by"}}|{{.Label "sparky.build.step"}}|{{.State}}|{{.Names}}') || return 1
	while IFS='|' read -r id by step state name; do
		[ -n "$id" ] && sparky_build_ended "$by" || continue
		if [ -z "$step" ] && [ "$state" != running ]; then
			echo "sparky_build_user_init: an earlier build of $SPARKY_BUILD_RECIPE left its container $name ($state): it stays, docker rm -v $name removes it" >&2
			continue
		fi
		echo "sparky_build_user_init: an earlier build of $SPARKY_BUILD_RECIPE was killed; removing its container $name" >&2
		docker rm -f -v "$id" > /dev/null || return 1
	done <<< "$rows"
	rows=$(docker images -q --filter "label=sparky.build.recipe=$SPARKY_BUILD_RECIPE" --filter label=sparky.build.step) || return 1
	for id in $rows; do
		by=$(docker image inspect -f '{{index .Config.Labels "sparky.build.by"}}' "$id") && sparky_build_ended "$by" || continue
		echo "sparky_build_user_init: an earlier build of $SPARKY_BUILD_RECIPE was killed; removing its image $id" >&2
		docker image rm -f "$id" > /dev/null || return 1
	done
}
# Adds to SPARKY_PROV_ARGS the two folders the sides meet in: ask (the container writes) and answer (only this side writes).
sparky_build_user_init() {
	local tree
	tree=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
	: "${SPARKY_BUILD_RECIPE:=$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)}"
	sparky_build_leftovers || { echo "sparky_build_user_init: Docker did not answer about what an earlier build of $SPARKY_BUILD_RECIPE may have left: stopping" >&2; return 1; }
	SPARKY_BUILD_LABEL=$(cat /proc/sys/kernel/random/uuid)
	SPARKY_BUILD_BY=$(sparky_build_by $$) || return 1
	SPARKY_BUILD_USER_DIR=$(mktemp -d "${TMPDIR:-/tmp}/sparky-build-user.XXXXXXXX") || return 1
	printf '%s\n' "$SPARKY_BUILD_BY" "$SPARKY_BUILD_RECIPE" "$SPARKY_BUILD_LABEL" > "$SPARKY_BUILD_USER_DIR/owner" || return 1
	mkdir "$SPARKY_BUILD_USER_DIR/ask" "$SPARKY_BUILD_USER_DIR/answer" && mkfifo "$SPARKY_BUILD_USER_DIR/ask/requests" || return 1
	SPARKY_PROV_ARGS+=(--label "sparky.build=$SPARKY_BUILD_LABEL" --label "sparky.build.by=$SPARKY_BUILD_BY" --label "sparky.build.recipe=$SPARKY_BUILD_RECIPE"
		--mount "type=bind,src=$SPARKY_BUILD_USER_DIR/ask,dst=/run/sparky-build-user"
		--mount "type=bind,src=$SPARKY_BUILD_USER_DIR/answer,dst=/run/sparky-build-answer,readonly"
		--mount "type=bind,src=$tree/sparky-os/repo/as-build-user.sh,dst=/run/as-build-user.sh,readonly")
}
# Runs the docker command given and, until it ends, answers its container's requests. Exit status and output are the command's own;
# stopped by HUP or TERM, or by INT when that reaches this part too (a Ctrl-C; not kill -INT to the launcher alone), or when the launcher itself is killed, it removes the containers and the image and exits 128 + signal.
# SPARKY_BUILD_USER_IDS, when set, is a file that gets the ID of each build user's container.
sparky_build_serve() (
	[ -p "$SPARKY_BUILD_USER_DIR/ask/requests" ] || { echo "sparky_build_serve: call sparky_build_user_init first (one call for one container)" >&2; exit 125; }
	set +e
	sparky_build_stop() {  # STATUS WHY
		trap '' HUP INT TERM
		echo "sparky_build_serve: $2: removing the build's containers and image" >&2
		sparky_build_clear "sparky.build=$SPARKY_BUILD_LABEL"
		exit "$1"
	}
	trap 'sparky_build_clear "sparky.build.step=$SPARKY_BUILD_LABEL"; rm -rf "$SPARKY_BUILD_USER_DIR"' EXIT
	trap 'sparky_build_stop 129 "hangup"' HUP
	trap 'sparky_build_stop 130 "interrupted"' INT
	trap 'sparky_build_stop 143 "terminated"' TERM
	exec 3<> "$SPARKY_BUILD_USER_DIR/ask/requests"
	"$@" 3>&- <&0 &
	job=$! alone=''
	while :; do
		if read -r -t 1 -u 3 n uid gid more; then
			# the request comes from inside the container: three words of a known shape, nothing else is taken from it
			if [[ $n =~ ^[A-Za-z0-9]{8}$ && $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ && -z $more && ! -e $SPARKY_BUILD_USER_DIR/answer/$n ]]; then
				sparky_build_user_run "$n" "$uid" "$gid"
			else
				echo "sparky_build_serve: a request of an unknown shape was refused" >&2
			fi
		elif ! kill -0 "$job" 2>/dev/null; then
			# the docker command can end before its container does (its client was killed, or lost Docker)
			left=$(docker ps -q --filter "label=sparky.build=$SPARKY_BUILD_LABEL") || { echo "sparky_build_serve: Docker does not say whether the container still runs" >&2; break; }
			[ -n "$left" ] || break
			[ -n "$alone" ] || echo "sparky_build_serve: the docker command has ended and its container $left still runs: answering it until it ends" >&2
			alone=1
		fi
		sparky_build_watch
	done
	wait "$job"
)
# TERM or KILL to the launcher's own PID ends it and leaves the part above running: it stops the build then.
sparky_build_watch() { [ "$(sparky_build_by $$)" = "$SPARKY_BUILD_BY" ] || sparky_build_stop 143 "the launcher (PID $$) was killed"; }
# The answer to one request: a number, the command's own exit status, taken from its end and from nothing else. Whatever Docker
# does not answer is 125, with a sentence that says what could not be read.
sparky_build_user_run() {  # REQUEST UID GID
	local answer=$SPARKY_BUILD_USER_DIR/answer/$1 image=sparky-build-user:$SPARKY_BUILD_LABEL-$1 status=125 made='' user=''
	sparky_build_step "$@"
	[ -z "$user" ] || docker rm "$user" > /dev/null || sparky_build_say "the build user's container $user could not be removed yet (docker rm)"
	[ -z "$made" ] || docker image rm "$image" > /dev/null || sparky_build_say "the image $image could not be removed yet (docker image rm)"
	echo "$status" > "$answer.status" && mv "$answer.status" "$answer" ||      # nobody would ever tell the recipe, which waits for it
		sparky_build_stop 125 "the answer to the build user's step (its status: $status) could not be written in $SPARKY_BUILD_USER_DIR/answer (is the disk of TMPDIR full?)"
}
sparky_build_say() { echo "sparky_build_serve: $*" >> "$answer.said"; }
sparky_build_step() {  # sets status, made and user of sparky_build_user_run
	local from name cpus cpuset memory shm host waiter ended asker limits=()
	from=$(docker ps -q --no-trunc --filter "label=sparky.build=$SPARKY_BUILD_LABEL")
	[[ $from =~ ^[0-9a-f]{64}$ ]] || { sparky_build_say "the container that asks could not be read (docker ps, label sparky.build=$SPARKY_BUILD_LABEL): '$from'"; return; }
	# setsid: a Ctrl-C in the terminal reaches this shell, not the docker command it waits for, whose work would go on in the daemon
	setsid -w docker commit --change "LABEL sparky.build= sparky.build.step=$SPARKY_BUILD_LABEL" "$from" "$image" > /dev/null ||
		{ sparky_build_say "the container $from could not be committed (docker commit)"; return; }
	made=1
	IFS='|' read -r name cpus cpuset memory shm < <(docker inspect -f \
		'{{.Name}}|{{.HostConfig.NanoCpus}}|{{.HostConfig.CpusetCpus}}|{{.HostConfig.Memory}}|{{.HostConfig.ShmSize}}' "$from")
	host=$(docker inspect -f '{{json .HostConfig}}' "$from")
	[[ -n $name && $cpus =~ ^[0-9]+$ && $cpuset =~ ^[0-9,-]*$ && $memory =~ ^[0-9]+$ && $shm =~ ^[0-9]+$ && $host == '{'*'}' ]] ||
		{ sparky_build_say "the limits and mounts of the container $from could not be read (docker inspect)"; return; }
	if grep -qE '"Tmpfs":\{"|"Type":"tmpfs"' <<< "$host"; then
		sparky_build_say "this container has a --tmpfs, which no second container can see: use a volume of type tmpfs (waterfox-yt3d/build-browser.sh)"
		return
	fi
	[ "$cpus" = 0 ] || limits+=(--cpus "$(printf '%d.%09d' $((cpus / 1000000000)) $((cpus % 1000000000)))")
	[ -z "$cpuset" ] || limits+=(--cpuset-cpus "$cpuset")
	# --init: Docker's own small process 1 takes in the processes whose parent has ended, as the recipe's shell did before row 1358
	user=$(docker create --pull=never --init --ulimit core=1 --name "${name#/}-user-$1" --volumes-from "$from" --network "container:$from" \
		--memory "$memory" --shm-size "$shm" "${limits[@]}" --user "$2:$3" "${SPARKY_OPEN_ARGS[@]}" \
		--entrypoint "" "$image" bash /run/as-build-user.sh --enter "$1") && [ -n "$user" ] ||
		{ sparky_build_say "the build user's container ${name#/}-user-$1 could not be created"; return; }
	[ -z "${SPARKY_BUILD_USER_IDS:-}" ] || echo "$user" >> "$SPARKY_BUILD_USER_IDS"
	docker start "$user" > /dev/null || { sparky_build_say "the build user's container $user could not be started (docker start)"; return; }
	docker wait "$user" > "$SPARKY_BUILD_USER_DIR/ended" &
	waiter=$!
	while kill -0 "$waiter" 2>/dev/null; do
		sleep 1
		sparky_build_watch
		# the command ends with the container that asked for it; a question that Docker does not answer says nothing about either
		if asker=$(docker ps -q --no-trunc --filter "id=$from" 2>/dev/null) && [ -z "$asker" ]; then docker kill "$user" > /dev/null 2>&1; fi
	done
	wait "$waiter" && ended=$(cat "$SPARKY_BUILD_USER_DIR/ended") || ended=''
	if [[ ! $ended =~ ^[0-9]+$ ]]; then      # ExitCode of a container that still runs is 0: it counts only beside "exited"
		ended=$(docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' "$user")
		[[ $ended =~ ^exited\ [0-9]+$ ]] || { sparky_build_say "the end of the build user's container $user could not be read (docker wait gave no number, docker inspect gave '$ended'): the step counts as failed"
			docker kill "$user" > /dev/null; sparky_build_elsewhere; return; }
		ended=${ended#exited }
	fi
	status=$ended
	sparky_build_elsewhere
}
sparky_build_elsewhere() {
	local elsewhere n
	# what is left behind with this container: every file and new folder, wherever it is; a folder that only holds one of them, or whose
	# own list is as before after temporary files came and went (/tmp, /var/tmp, /run, a home), is not named; nor is the program of --init, which Docker puts there
	if elsewhere=$(docker diff "$user"); then
		elsewhere=$(awk '{ kind[$0] = 1; p = substr($0, 3); while (sub("/[^/]*$", "", p) && p != "") parent[p] = 1 }
			END { for (l in kind) { p = substr(l, 3); if (!(p in parent) && l !~ "^C /(tmp|var/tmp|run|root|home/[^/]*)$" \
				&& l !~ "^A (/usr)?/sbin/docker-init$") print l } }' <<< "$elsewhere" | sed '/^$/d' | LC_ALL=C sort)
		[ -z "$elsewhere" ] || { echo "as-build-user: written outside the mounts, left behind in the build user's container:"
			head -20 <<< "$elsewhere"; n=$(wc -l <<< "$elsewhere"); [ "$n" -le 20 ] || echo "and $((n - 20)) more"; } >> "$answer.said"
	else
		sparky_build_say "what the step wrote outside the mounts could not be read (docker diff $user)"
	fi
}
