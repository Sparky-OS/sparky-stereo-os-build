#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/23
# Copyright 2026 under the GNU GPL3 License
# Runs one command of a build container as the build user, in a second container whose system paths are open (row 1358).
# The Lean Code gate starts programs under bubblewrap, which can mount its own /proc only where Docker's read-only and masked
# paths are not laid over the container's. Root in such a container writes the build host's kernel settings, so root never gets
# one: the recipe's own container keeps Docker's default rights, and its launcher (sparky_build_serve in
# build-provenance.sh) answers this script by committing that container and running the command from the copy as the build
# user, with no capability, no way to gain one, the same mounts and network namespace, and the same limits of processors
# (--cpus and --cpuset-cpus), memory (--memory) and shared memory (--shm-size); no other limit of the launcher is carried.
# Usage in a recipe, where it said `runuser -u USER -- COMMAND...`:
#     bash /run/as-build-user.sh USER COMMAND...            (USER a name or a number, with an account)
# The command gets this process's environment and folder; its output and exit status come back here; its stdin is empty.
# What it writes in the mounts stays. What it writes anywhere else (/tmp, /var/tmp, /home and /run included) stays behind in
# the second container and is said by name, the first 20 lines of `docker diff`; a file it made and removed again is no loss.
# Not looked at, because `docker diff` reads the container's layer and these lie outside it: the second container's own memory file
# systems, /dev, /dev/shm and /dev/mqueue (they start empty, and what is written there is gone with the step). And not said: that
# /tmp, /var/tmp, /run, /root or a home folder itself changed (its own list of files, times or rights) with no file left in it.
# An end that Docker could not tell is 125 here, with a sentence, never 0. A step that could not be written down or answered (a full
# disk under the launcher's TMPDIR) is 125 too, here or as the launcher's own end. Process 1 of the second container is Docker's
# docker-init (--init): it takes in ended processes without a parent and hands on the command's exit status.
set -u
ex=/run/sparky-build-user answer=/run/sparky-build-answer
if [ "${1:-}" = --enter ]; then          # the launcher's side: we are the build user in the second container
	at=$ex/${2:?request}
	mapfile -d '' -t environment < "$at/environment"
	mapfile -d '' -t command < "$at/command"
	exec < /dev/null > "$at/out" 2> "$at/err"
	[ ${#command[@]} -gt 0 ] || { echo "as-build-user: the request holds no command" >&2; exit 125; }
	cd -- "$(cat "$at/folder")" || exit 126
	exec env -i -- "${environment[@]}" "${command[@]}"
fi
user=${1:?the build user} && shift
[ $# -gt 0 ] || { echo "as-build-user: no command" >&2; exit 125; }
account=$(getent passwd "$user") || { echo "as-build-user: no account $user" >&2; exit 125; }
IFS=: read -r user _ uid gid _ home _ <<< "$account"
[ "$uid" != 0 ] && [ "$gid" != 0 ] || { echo "as-build-user: $user is root; the open system paths are never root's" >&2; exit 125; }
[ -p "$ex/requests" ] || { echo "as-build-user: $ex/requests is missing: the launcher calls sparky_build_user_init and sparky_build_serve (repo/build-provenance.sh) and passes \"\${SPARKY_PROV_ARGS[@]}\"" >&2; exit 125; }
at=$(mktemp -d "$ex/XXXXXXXX") && n=${at##*/} || exit 125
# HOME, USER and LOGNAME as runuser -u sets them
# a request cut short by a full disk would run another command, or none
env HOME="$home" USER="$user" LOGNAME="$user" env -0 > "$at/environment" && printf '%s\0' "$@" > "$at/command" && pwd > "$at/folder" && mkfifo "$at/out" ||
	{ echo "as-build-user: the request could not be written in the launcher's TMPDIR (is its disk full?): the step did not run" >&2; rm -rf "$at"; exit 125; }
if [ /proc/self/fd/1 -ef /proc/self/fd/2 ]; then ln -s out "$at/err"; else mkfifo "$at/err"; cat "$at/err" >&2 & fi   # one file: the lines keep their order
cat "$at/out" &
# the request belongs to the person who started the launcher, so that they can remove what an interrupted build leaves; the build user reads it
# and writes its two fifos through the group
chown -R "$(stat -c %u "$ex/requests"):$gid" "$at" && chmod -R u=rwX,g=rwX,o= "$at" || { echo "as-build-user: the request could not be given to the build user" >&2; exit 125; }
echo "$n $uid $gid" > "$ex/requests"
while [ ! -e "$answer/$n" ]; do
	[ -p "$ex/requests" ] || { echo "as-build-user: the launcher is gone, stopping" >&2; exit 125; }
	sleep 0.3
done
# a command that never started left both readers waiting: opening for reading and writing never blocks and lets them end
for f in out err; do exec 9<> "$at/$f"; exec 9>&-; done
wait
[ ! -s "$answer/$n.said" ] || cat "$answer/$n.said" >&2
status=$(cat "$answer/$n"); rm -rf "$at"
[[ $status =~ ^[0-9]+$ ]] || { echo "as-build-user: the launcher's answer holds no status ('$status')" >&2; exit 125; }
exit "$status"
