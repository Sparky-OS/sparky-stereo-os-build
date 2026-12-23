#!/usr/bin/env bash
# build-weather-offline-archive.sh ARCHIVE PREVIOUS PUBLISHED: the offline signed archive the weather cohort's link gate
# reads (build-weather-cohort.sh's ARCHIVE). The cohort build runs with no network (the currency test refuses a default
# route), so its archive must hold the package bytes: a networked container fetches the signed indexes and the
# dependencies of the published predecessor's packages (PREVIOUS), then the link gate is run offline on those packages
# and every package its solves chose that the archive lacks is fetched by the signed index's SHA-256, round after round,
# until the gate passes with nothing missing. Env: IMAGE (the builder), CONTAINER_IDS (a file the containers' ids go to),
# THREADS (default 4), ROUNDS (default 4), CONTAINER_NAME (the containers' name; a lane gives its own prefix). Queue row 769.
set -euo pipefail
archive=$(realpath -m "${1:?new archive directory}")
previous=$(realpath "${2:?published predecessor binaries}")
published=$(realpath "${3:?published package tree}")
image=${IMAGE:?builder image}
threads=${THREADS:-4}
[[ "$threads" =~ ^[1-4]$ ]]
here=$(cd "$(dirname "$0")" && pwd)
toolkit=$(cd "$here/.." && pwd)
mkdir "$archive"
work=$(mktemp -d "${archive}.gate.XXXXXX")
name=${CONTAINER_NAME:-weather-offline-archive-$$}
cleanup() {
    local id
    if id=$(docker inspect --type container -f '{{.Id}}' "$name" 2>/dev/null); then
        if [[ -n ${CONTAINER_IDS:-} ]]; then printf '%s\n' "$id" >> "$CONTAINER_IDS"; fi
        docker rm "$name" > /dev/null
    fi
}
trap cleanup EXIT
. "$here/build-provenance.sh"      # SPARKY_OPEN_ARGS
sparky_never_root      # the container below has the number of whoever starts this
docker run -e container=docker --name "$name" --pull=never --ulimit core=1 --platform linux/amd64 --cpus "$threads" \
    --add-host repo.sparkyos.org:127.0.0.1 --add-host d2server:127.0.0.1 \
    --mount "type=bind,source=$archive,target=/archive-out" \
    --mount "type=bind,source=$published,target=/repo,readonly" --mount "type=bind,source=$published,target=/round,readonly" \
    --mount "type=bind,source=$previous,target=/previous,readonly" \
    --mount "type=bind,source=$here,target=/scripts,readonly" \
    --mount type=bind,source=/etc/ssl/certs/ca-certificates.crt,target=/run/host-ca.crt,readonly \
    --mount "type=bind,source=$toolkit/../tools/https-only-apt.sh,target=/run/https-only-apt.sh,readonly" \
    "$image" bash -ec 'trap "chown -R $1 /archive-out" EXIT; sh /run/https-only-apt.sh
        export DEBIAN_FRONTEND=noninteractive; apt-get -y update > /archive-out/update.log 2>&1
        debs=(); for d in /previous/*.deb; do case "$d" in *-dbgsym_*|*-lc-hr_*) ;; *) debs+=("$d");; esac; done
        python3 -B /scripts/link-gate-offline-archive.py "${debs[@]}"' fetch "$(id -u):$(id -g)"
cleanup
for round in $(seq "${ROUNDS:-4}"); do
    out=$work/round-$round
    mkdir "$out"
    status=0
    docker run -e container=docker --name "$name" --pull=never --ulimit core=1 --platform linux/amd64 --cpus "$threads" --network none \
        "${SPARKY_OPEN_ARGS[@]}" \
        --user "$(id -u):$(id -g)" -e HOME=/out --mount "type=bind,source=$out,target=/out" \
        --mount "type=bind,source=$archive,target=/archive,readonly" --mount "type=bind,source=$published,target=/round,readonly" \
        --mount "type=bind,source=$previous,target=/previous,readonly" --mount "type=bind,source=$toolkit,target=/toolkit,readonly" \
        "$image" bash -c 'cd /tmp; debs=(); for d in /previous/*.deb; do case "$d" in *-dbgsym_*|*-lc-hr_*) ;; *) debs+=("$d");; esac; done
            PYTHONPATH=/toolkit SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json SPARKY_LC_SCRATCH=/out/scratch \
            python3 -m lean.release check-link --smoke /toolkit/lean/smoke.tsv "${debs[@]}" > /out/check-link.log 2>&1' || status=$?
    cleanup
    mapfile -t logs < <(find "$out/scratch" -name '*.log')
    python3 -I "$here/link-gate-archive-needs.py" "$archive" "${logs[@]}" > "$out/needs.tsv"
    printf 'round %s: gate exit %s, %s packages missing\n' "$round" "$status" "$(wc -l < "$out/needs.tsv")"
    if [[ $status == 0 && ! -s $out/needs.tsv ]]; then
        printf 'offline archive ready: %s (gate passed in round %s)\n' "$archive" "$round"
        exit 0
    fi
    while IFS=$'\t' read -r loc file size digest; do
        case ${loc%%/*} in debian) base=https://deb.debian.org/debian ;; dmo) base=https://www.deb-multimedia.org ;; *) exit 65 ;; esac
        [[ $loc != *..* ]]
        mkdir -p "$archive/$(dirname "$loc")"
        curl -4 -sS --fail -o "$archive/$loc.part" "$base/${loc#*/}"
        printf '%s  %s\n' "$digest" "$archive/$loc.part" | sha256sum -c --quiet
        mv "$archive/$loc.part" "$archive/$loc"
    done < "$out/needs.tsv"
done
printf 'the link gate still misses packages after %s rounds: %s\n' "${ROUNDS:-4}" "$work" >&2
exit 1
