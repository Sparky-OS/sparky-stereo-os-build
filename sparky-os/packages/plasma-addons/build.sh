#!/bin/bash
# Run in the build guest with the exported tarball in a fresh work directory.
set -euo pipefail
name=${1:?package}
step=${2:-source}
dir=$(cd "$(dirname "$0")" && pwd)
toolkit=$(realpath "$dir/../..")
export PYTHONPATH="$toolkit" DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME='Daniel Ramos (Capitain Jack)'
export DEB_BUILD_OPTIONS=parallel=4 XZ_DEFAULTS=-T1 DPKG_DEB_THREADS_MAX=1
. "$dir/release.sh"
version=$(dpkg-parsechangelog -l "$dir/$name/debian/changelog" -S Version)
[[ ${version%-*} == "$upstream" ]] || { echo "Expected upstream $upstream" >&2; exit 1; }
orig="${name}_${upstream}.orig.tar.xz"
verify_archive() {
    local actual
    actual=$(xz -dc -- "$orig" | sha256sum)
    [[ ${actual%% *} == "$digest" ]] || { echo "Wrong archive for $ref" >&2; exit 1; }
}
case "$step" in
    source)
        verify_archive
        mkdir source
        tar -xf "$orig" -C source
        cp -r "$dir/$name/debian" source/
        options=()
        if [[ $name == plasma-widget-panel-colorizer ]]; then
            options=(--preserve-source 'plugin/*.h' 'Qt moc reads these declarations.'
                     --preserve-source 'plugin/*.cpp' 'Qt moc reads the QML extension registration.')
        fi
        python3 -m lean.debian_prepare source "$version+lc1" --toolkit "$toolkit" "${options[@]}"
        python3 "$toolkit/repo/reproducible.py" normalize-tree "${SOURCE_DATE_EPOCH:?}" source
        (cd source && dpkg-buildpackage -S -sa -us -uc)
        ;;
    binary)
        verify_archive
        dpkg-source -x "${name}_${version}+lc1.dsc" build
        (cd build && dpkg-buildpackage -b -us -uc -j4)
        python3 -m lean.release check-debs ./*+lc1_*.deb
        ;;
    *) echo 'Choose source or binary' >&2; exit 2 ;;
esac
