#!/bin/bash
# Run in the build guest with the exported tarball in a fresh work directory.
set -euo pipefail
name=${1:?package}
step=${2:-source}
dir=$(cd "$(dirname "$0")" && pwd)
toolkit=$(realpath "$dir/../..")
export PYTHONPATH="$toolkit" DEBEMAIL=Capitain_Jack@yahoo.com DEBFULLNAME='Daniel Ramos (Capitain Jack)'
export DEB_BUILD_OPTIONS=parallel=4 XZ_DEFAULTS=-T1 DPKG_DEB_THREADS_MAX=1
case "$name" in
    plasma-widget-panel-colorizer|plasma-widget-radioglobe) ;;
    *) echo "Unsupported package $name" >&2; exit 2 ;;
esac
version=$(dpkg-parsechangelog -l "$dir/$name/debian/changelog" -S Version)
case "$step" in
    source)
        mkdir source
        tar -xf "${name}_${version%-*}.orig.tar.xz" -C source
        cp -r "$dir/$name/debian" source/
        options=()
        if [[ $name == plasma-widget-panel-colorizer ]]; then
            options=(--preserve-source 'plugin/*.h' 'Qt moc reads these declarations.'
                     --preserve-source 'plugin/*.cpp' 'Qt moc reads the QML extension registration.')
        fi
        python3 -m lean.debian_prepare source "$version+lc1" --toolkit "$toolkit" "${options[@]}"
        python3 "$toolkit/repo/reproducible.py" normalize-tree "${SOURCE_DATE_EPOCH:?}" source
        (cd source && dpkg-buildpackage -S -us -uc -d)
        dpkg-source -x "${name}_${version}+lc1.dsc" build
        ;;
    binary)
        (cd build && dpkg-buildpackage -b -us -uc -j4)
        python3 -m lean.release check-debs ./*+lc1_*.deb
        ;;
    *) echo 'Choose source or binary' >&2; exit 2 ;;
esac
