#!/bin/bash
# Build the wallet source in the edition's amd64 package builder with signed inputs.
set -euo pipefail
recipe=$(cd "$(dirname "$0")" && pwd)
tree=$(cd "$recipe/../../.." && pwd)
pool=$(realpath "${SPARKY_REPO_DIR:?Set the path of the signed edition repository}")
archive=$(realpath "${SPARKY_LC_ARCHIVE_DIR:?Set the link gate archive configuration directory}")
output=$(realpath -m "${OUT:?Set OUT to the workspace output directory}")
image=${SPARKY_BUILD_IMAGE:-sparky-lc-migration:20261020}
. "$recipe/../../repo/build-provenance.sh"
sparky_provenance_init "$image" "$recipe"
mkdir -p "$output"
sparky_build_user_init
sparky_build_serve docker run --rm --pull=never --name "${SPARKY_CONTAINER_PREFIX:+$SPARKY_CONTAINER_PREFIX-}wallet-session-build" \
    --platform linux/amd64 --ulimit core=1 --cpus "${CPUS:-1}" \
    "${SPARKY_PROV_ARGS[@]}" \
    -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/source \
    -e "ARTIFACT_OWNER=$(id -u):$(id -g)" -e "JOBS=${CPUS:-1}" -e OUT=/out \
    -e SPARKY_LC_ARCHIVE_CONFIG=/archive/sources.json -e SPARKY_LC_SCRATCH=/out/link-scratch \
    -v "$tree:/source:ro" -v "$pool:/repo:ro" -v "$archive:/archive:ro" -v "$output:/out" \
    -v /etc/ssl/certs/ca-certificates.crt:/run/host-ca.crt:ro \
    -v "$tree/tools/https-only-apt.sh:/run/https-only-apt.sh:ro" "$image" bash -ec '
    trap "chown -R $ARTIFACT_OWNER /out" EXIT
    sh /run/https-only-apt.sh
    export DEBIAN_FRONTEND=noninteractive
    install -m 0644 /repo/sparky-stereo-repo.asc /usr/share/keyrings/sparky-wallet-build.asc
    printf "%s\n" "deb [signed-by=/usr/share/keyrings/sparky-wallet-build.asc] file:/repo mashtabba main" > /etc/apt/sources.list.d/sparky-wallet-build.list
    printf "%s\n" "Package: *" "Pin: release n=mashtabba" "Pin-Priority: 1001" > /etc/apt/preferences.d/sparky-wallet-build
    apt-get -o APT::Update::Error-Mode=any update
    apt-get -yq --no-install-recommends install debhelper devscripts bubblewrap libsystemd-dev sparky-stereo-problems
    bash /source/sparky-os/tests/supply-chain/test-wiring.sh > /out/test-wiring.log 2>&1
    getent passwd 1000 >/dev/null || useradd --uid 1000 --create-home builder
    chown -R 1000:1000 /out
    bash /run/as-build-user.sh 1000 bash /source/sparky-os/packages/sparky-stereo-wallet-session/build.sh
'
