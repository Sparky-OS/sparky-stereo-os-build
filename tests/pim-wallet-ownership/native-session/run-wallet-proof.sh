#!/bin/bash
# Prepare a fresh isolated bench and run the live acceptance rows.
set -euo pipefail
runner=run-wallet-session.py
cohort=
capability=
predecessor=
if [[ ${1:-} == --look-cohort && $# -ge 2 ]]; then
    cohort=$(realpath -e "$2")
    shift 2
fi
declare -a runner_args=()
if [[ ${1:-} == --predecessor && $# -ge 2 ]]; then
    predecessor=$(realpath -e "$2")
    runner_args+=(--predecessor "$predecessor")
    shift 2
fi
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
    echo "Usage: $0 [--look-cohort DIRECTORY] [--predecessor WALLET_DEB] [--static CANDIDATE_DEB | --capability CANDIDATE_DEB] ENGINE_WALLET_DEB NEW_OUTPUT_DIRECTORY" >&2
    exit 2
fi
if [ -n "$predecessor" ] && [ -z "$capability" ]; then
    echo 'The predecessor comparison requires --capability.' >&2
    exit 2
fi
guest_cpus=${PIM66_BENCH_VCPUS:-2}
case "$guest_cpus" in
    2) helper_cpus=1; translation_cache=default ;;
    3) helper_cpus=0.5; translation_cache=1536 ;;
    *) printf 'The replay guest can use two or three virtual CPUs.\n' >&2; exit 2 ;;
esac
here=$(cd "$(dirname "$0")" && pwd)
archive=$(realpath -e "$1")
output=$(realpath -m "$2")
lane=/K3D/partners/queue/kde-pim-turbo-66
scratch=/var/lib/sparky-lanes/kde-pim-turbo-66
export DOCKER_HOST="unix://$lane/docker.sock"
disk_root=/
controller_cpus=0
if [ "${PIM66_CONTAINER_CONTROLLER:-0}" = 1 ]; then
    test -f /.dockerenv
    disk_root=$scratch
    controller_cpus=0.25
    case "$guest_cpus" in
        2) helper_cpus=0.875 ;;
        3) helper_cpus=0.375 ;;
    esac
fi
if [ -n "${PIM66_PREPARED:-}" ]; then
    exec python3 -IB "$here/$runner" "$PIM66_PREPARED" "$archive" "$output" "${runner_args[@]}"
fi

mkdir "$output"
{
    printf 'commit\t%s\n' "$(git -C "$here" rev-parse HEAD)"
    printf 'start\t%s\n' "$(date -u +%FT%TZ)"
    printf 'qemu_vcpus\t%s\n' "$guest_cpus"
    printf 'controller_cpus\t%s\n' "$controller_cpus"
    printf 'helper_cpus_each\t%s\n' "$helper_cpus"
    printf 'qemu_translation_cache_mib\t%s\n' "$translation_cache"
    printf 'kwin_software_painter\t%s\n' "${PIM66_BENCH_QPAINTER:-0}"
    sha256sum "$archive"
    if [ -n "$predecessor" ]; then sha256sum "$predecessor"; fi
    if [ -n "$capability" ]; then sha256sum "$capability"; fi
    if [ -n "$cohort" ]; then sha256sum "$cohort"/*.deb; fi
} > "$output/inputs.txt"
if [ -n "$predecessor" ] && [ "${PIM66_SMOKE:-0}" != 1 ]; then
    if [ -n "$(git -C "$here" status --porcelain)" ]; then
        printf 'The whole replay requires a clean checkout.\n' >&2
        exit 2
    fi
    while :; do
        disk=$(df -B1 --output=avail "$disk_root" /mnt/build)
        load=$(cut -d' ' -f1-3 /proc/loadavg)
        printf '%s\t%s\n%s\n' "$(date -u +%FT%TZ)" "$load" "$disk" >> "$output/admission.log"
        root_available=$(awk 'NR==2 { print $1 }' <<<"$disk")
        if (( root_available >= 15 * 1024 * 1024 * 1024 )) &&
           awk '{ exit !($1 <= 30 && $2 <= 30) }' <<<"$load"; then
            break
        fi
        printf 'Waiting for the replay disk and load conditions. Host load %s, root free %s bytes.\n' "$load" "$root_available"
        sleep 30
    done
fi
printf 'start\t%s\t%s\n' "$(date -u +%FT%TZ)" "$(cut -d' ' -f1-3 /proc/loadavg)" > "$output/replay-load.tsv"
bench=$(mktemp -d "$scratch/wallet-replay.XXXXXX")
mkdir "$bench"/{guest,fixture,native-build}
export PIM66_UID=$(id -u) PIM66_GID=$(id -g)
export PIM66_REPLAY_ID=${bench##*.}
pool=/var/lib/sparky-lanes/sparky-repo-r1123a
prep=pim66-$PIM66_REPLAY_ID-prep
servers=pim66-$PIM66_REPLAY_ID-fixtures
compiler=pim66-$PIM66_REPLAY_ID-build
network=pim66-$PIM66_REPLAY_ID-net
heartbeat=
proof_child=
net_created=
declare -a containers=()
cleanup() {
    local status=$?
    local cleanup_failed=0
    trap - EXIT
    trap '' INT TERM HUP
    set +e
    if [ -n "$heartbeat" ]; then kill "$heartbeat" 2>/dev/null; wait "$heartbeat" 2>/dev/null; fi
    if [ -n "$proof_child" ]; then kill "$proof_child" 2>/dev/null; wait "$proof_child" 2>/dev/null; fi
    for name in "${containers[@]}"; do
        local running
        running=$(docker inspect --format '{{.State.Running}}' "$name" 2>/dev/null) || continue
        if [ "$running" = true ]; then
            docker exec "$name" find /bench -xdev -mindepth 1 -depth -delete || :
        fi
        docker stop "$name" >/dev/null || :
        docker rm "$name" >/dev/null || cleanup_failed=1
    done
    if [ -n "$net_created" ]; then docker network rm "$network" >/dev/null || cleanup_failed=1; fi
    find "$bench" -xdev -depth -delete || cleanup_failed=1
    if [ "$cleanup_failed" -ne 0 ] && [ "$status" -eq 0 ]; then status=1; fi
    printf 'cleanup_status\t%s\n' "$cleanup_failed" > "$output/cleanup.tsv"
    printf '%s\n' "$status" > "$output/exit-code.txt"
    printf 'end\t%s\t%s\n' "$(date -u +%FT%TZ)" "$(cut -d' ' -f1-3 /proc/loadavg)" >> "$output/replay-load.tsv"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
python3 -IBu -c 'import datetime, os, time
while True:
    time.sleep(30)
    print(datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
          "replay", os.environ["PIM66_REPLAY_ID"], "active")' &
heartbeat=$!
printf '%s\n' "$bench" >> "$lane/.artifacts"
create() {
    local name=$1 bind=$2 quota=$3 cid
    cid=$(docker create --pull=never --platform linux/amd64 --name "$name" --ulimit core=1 --cpus "$quota" \
        -v "$bind:/bench" -v "$here/..:/rig:ro" -v "$pool:/repo:ro" \
        -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro \
        -v /K3D/partners/https-only-apt.sh:/run/https-only-apt.sh:ro \
        -e PIM66_UID -e PIM66_GID "${PIM66_BASE_IMAGE:-debian@sha256:997c04a52349d8976ccf776203074a1b4234bdae09b678917c9a73e34f1d1669}" sleep infinity)
    containers+=("$name")
    printf '%s\n' "$name" >> "$lane/.artifacts"
    printf '%s\n' "$cid" >> "$lane/.container-ids"
}
create "$prep" "$bench/guest" "$guest_cpus"
create "$servers" "$bench/fixture" "$helper_cpus"
create "$compiler" "$bench/native-build" "$helper_cpus"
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
docker exec -e PIM66_BENCH_QPAINTER "$prep" bash /rig/prepare-guest.sh >> "$output/guest-apt.log" 2>&1
look_ready=
if [ -n "$cohort" ]; then
    mkdir "$bench/guest/look-cohort"
    cp "$cohort"/*.deb "$capability" "$bench/guest/look-cohort/"
    if docker exec "$prep" bash /rig/native-session/measure-look-cohort.sh prepare > "$output/look-prepare.log" 2>&1; then
        look_ready=yes
    fi
fi
docker exec "$prep" find /bench/rootfs -xdev -depth -delete
docker network create --internal --opt com.docker.network.bridge.gateway_mode_ipv4=isolated "$network" >/dev/null
net_created=yes
for name in "$prep" "$servers"; do
    docker network connect "$network" "$name"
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
native_status=0
if [ -n "$predecessor" ]; then
    mkdir "$bench/guest/native-prompt" "$output/native-prompt"
    cp "$capability" "$bench/guest/native-prompt.deb"
    printf '%s\t%s\n' "$(date -u +%FT%TZ)" "$(cut -d' ' -f1-3 /proc/loadavg)" > "$output/native-prompt/load.tsv"
    docker exec "$prep" sh -ec '
        dpkg-deb -x /bench/native-prompt.deb /run/pim66-native-prompt-input
        chown pimrig:pimrig /bench/native-prompt
        exec runuser -u pimrig -- dbus-run-session bash /rig/native-session/measure-native-prompt.sh \
            /run/pim66-native-prompt-input/usr/share/sparky-stereo-wallet-session/live-wallet /bench/native-prompt
    ' > "$output/native-prompt/fixture.log" 2>&1 || native_status=$?
    cp -a "$bench/guest/native-prompt/." "$output/native-prompt/"
    printf '%s\n' "$native_status" > "$output/native-prompt/exit-code.txt"
fi
# The guest filesystem and boot files are now complete. QEMU uses the copies
# under /bench and needs none of the preparation container's duplicate files.
docker exec "$prep" sh -ec '
    test -s /bench/root.img && test -s /bench/vmlinuz && test -s /bench/initrd
    find /boot /usr/lib/modules /usr/share/locale -xdev -mindepth 1 -depth -delete
'
proof_status=0
python3 -IB "$here/$runner" "$bench" "$archive" "$output/proof" "${runner_args[@]}" &
proof_child=$!
wait "$proof_child" || proof_status=$?
proof_child=
if [ "$proof_status" -ne 0 ]; then exit "$proof_status"; fi
if [ "$native_status" -ne 0 ]; then exit "$native_status"; fi
exit "$look_status"
