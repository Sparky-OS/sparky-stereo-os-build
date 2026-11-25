#!/bin/bash
# Prepare a fresh isolated bench and run the live acceptance rows.
set -euo pipefail
runner=run-wallet-session.py
cohort=
capability=
if [[ ${1:-} == --look-cohort && $# -ge 2 ]]; then
    cohort=$(realpath -e "$2")
    shift 2
fi
declare -a runner_args=()
if [[ ${1:-} == --capability && $# -ge 2 ]]; then
    runner=run-capability-route.py
    capability=$(realpath -e "$2")
    runner_args+=(--candidate "$capability")
    shift 2
elif [[ ${1:-} == --static && $# -ge 2 ]]; then
    runner=run-static-route.py
    runner_args+=(--candidate "$(realpath -e "$2")")
    shift 2
elif [ "${PIM66_STATIC_ROUTE:-0}" = 1 ]; then
    runner=run-static-route.py
fi
if (( $# != 2 )); then
    echo "Usage: $0 [--look-cohort DIRECTORY] [--static CANDIDATE_DEB | --capability CANDIDATE_DEB] WALLET_DEB NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
archive=$(realpath -e "$1")
output=$(realpath -m "$2")
lane=/K3D/partners/queue/kde-pim-turbo-66
scratch=/var/lib/sparky-lanes/kde-pim-turbo-66
export DOCKER_HOST="unix://$lane/docker.sock"
if [ -n "${PIM66_PREPARED:-}" ]; then
    exec python3 -IB "$here/$runner" "$PIM66_PREPARED" "$archive" "$output" "${runner_args[@]}"
fi

mkdir "$output"
printf 'start\t%s\t%s\n' "$(date -u +%FT%TZ)" "$(cut -d' ' -f1-3 /proc/loadavg)" > "$output/replay-load.tsv"
bench=$(mktemp -d "$scratch/wallet-replay.XXXXXX")
mkdir "$bench"/{guest,fixture,native-build}
export PIM66_UID=$(id -u) PIM66_GID=$(id -g)
pool=/var/lib/sparky-lanes/sparky-repo-r1123a
prep=pim66-native-prep
servers=pim66-native-fixtures
compiler=pim66-native-build
net_created=
declare -a containers=()
cleanup() {
    local status=$?
    trap - EXIT
    set +e
    for name in "${containers[@]}"; do
        local running
        running=$(docker inspect --format '{{.State.Running}}' "$name" 2>/dev/null) || continue
        if [ "$running" = true ]; then
            docker exec "$name" find /bench -xdev -mindepth 1 -depth -delete || :
        fi
        docker stop "$name" >/dev/null || :
        docker rm "$name" >/dev/null || :
    done
    if [ -n "$net_created" ]; then docker network rm pim66-net >/dev/null || :; fi
    find "$bench" -xdev -depth -delete
    printf '%s\n' "$status" > "$output/exit-code.txt"
    printf 'end\t%s\t%s\n' "$(date -u +%FT%TZ)" "$(cut -d' ' -f1-3 /proc/loadavg)" >> "$output/replay-load.tsv"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
create() {
    local name=$1 bind=$2 quota=$3 cid
    cid=$(docker create --platform linux/amd64 --name "$name" --ulimit core=1 --cpus "$quota" \
        -v "$bind:/bench" -v "$here/..:/rig:ro" -v "$pool:/repo:ro" \
        -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro \
        -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
        -e PIM66_UID -e PIM66_GID "${PIM66_BASE_IMAGE:-debian:testing}" sleep infinity)
    containers+=("$name")
    printf '%s\n' "$cid" >> "$lane/.container-ids"
}
create "$prep" "$bench/guest" 2
create "$servers" "$bench/fixture" 1
create "$compiler" "$bench/native-build" 1
docker start "$prep" "$servers" "$compiler" >/dev/null
docker exec -e PIM66_DEFER_GUEST=1 "$prep" bash /rig/native-session/install-guest-inputs.sh > "$output/guest-apt.log" 2>&1 &
guest_build=$!
docker exec "$compiler" bash /rig/native-session/install-compiler-inputs.sh > "$output/compiler-apt.log" 2>&1 &
probe_build=$!
docker exec "$servers" bash /rig/native-session/install-fixture-inputs.sh > "$output/fixture-apt.log" 2>&1
wait "$probe_build"
docker stop -t 1 "$compiler" >/dev/null
docker rm "$compiler" >/dev/null
wait "$guest_build"
if [ -n "$cohort" ] && [ -z "$capability" ]; then
    echo "The look cohort requires --capability." >&2
    exit 2
fi
cp "$bench/fixture/fixture-cert.pem" "$bench/guest/fixture-cert.pem"
cp "$bench"/native-build/ca-certificates_*_all.deb "$bench/guest/fixture-ca.deb"
docker exec "$prep" bash /rig/prepare-guest.sh >> "$output/guest-apt.log" 2>&1
look_ready=
if [ -n "$cohort" ]; then
    mkdir "$bench/guest/look-cohort"
    cp "$cohort"/*.deb "$capability" "$bench/guest/look-cohort/"
    if docker exec "$prep" bash /rig/native-session/measure-look-cohort.sh prepare > "$output/look-prepare.log" 2>&1; then
        look_ready=yes
    fi
fi
docker exec "$prep" find /bench/rootfs -xdev -depth -delete
docker network create --internal --opt com.docker.network.bridge.gateway_mode_ipv4=isolated pim66-net >/dev/null
net_created=yes
for name in "$prep" "$servers"; do
    docker network connect pim66-net "$name"
    docker network disconnect bridge "$name"
done
docker exec -d "$servers" sh -ec '
    test -z "$(ip -4 route show default)"
    PYTHONDONTWRITEBYTECODE=1 python3 /rig/webdav-fixture.py >/bench/webdav.log 2>&1 &
    exec python3 -m http.server 2525 --directory /run/pim66-public >/bench/transfer.log 2>&1
'
look_status=0
if [ -n "$cohort" ]; then
    if [ -n "$look_ready" ]; then
        docker exec "$prep" bash /rig/native-session/measure-look-cohort.sh verify > "$output/look-lifecycle.log" 2>&1 || look_status=$?
    else
        look_status=1
    fi
    printf '%s\n' "$look_status" > "$output/look-exit-code.txt"
fi
# The guest filesystem and boot files are now complete. QEMU uses the copies
# under /bench and needs none of the preparation container's duplicate files.
docker exec "$prep" sh -ec '
    test -s /bench/root.img && test -s /bench/vmlinuz && test -s /bench/initrd
    find /boot /usr/lib/modules /usr/share/locale -xdev -mindepth 1 -depth -delete
'
proof_status=0
python3 -IB "$here/$runner" "$bench" "$archive" "$output/proof" "${runner_args[@]}" || proof_status=$?
if [ "$proof_status" -ne 0 ]; then exit "$proof_status"; fi
exit "$look_status"
