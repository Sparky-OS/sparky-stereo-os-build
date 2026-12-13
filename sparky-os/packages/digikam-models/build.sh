#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
#
# digiKam's model files, one package per feature (queue row 748): digikam-models-faces, -aesthetics, -aitools and
# -autotags. Each package is small; it carries the edition's install-download declaration (size and source), a model
# profile for sparky-stereo-apt's model-profilectl (digiKam's own file names, sizes and SHA-256 from its
# dnnmodels.conf, KDE's own addresses), and links from /usr/share/digikam/facesengine, where digiKam and Showfoto
# look, to /var/lib/digikam/models, where the files are written while the package is set up on the person's machine.
# A failure (no network, a server error, a changed file) and a metered connection are kept by the problems engine
# with a Repair; the package stays installed (postinst.sh). Removing a package removes the files it downloaded.
#
# Usage: OUT=DIR build.sh [FEATURE...]   (FEATURE: faces aesthetics aitools autotags; all four by default)
set -euo pipefail
umask 022
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-${SPARKY_REPO_DIR:?}}
W=$(mktemp -d "${TMPDIR:-/tmp}/digikam-models-build.XXXXXX")
trap 'rm -rf "$W"' EXIT
COPY="$HERE/../../../tools/copy-recipe.py"
python3 "$COPY" "$HERE" "$W/inputs"
I=$W/inputs
python3 -I "$I/tests/check-features.py" "$I/features.json"
features=("$@")
[ ${#features[@]} -gt 0 ] || features=(faces aesthetics aitools autotags)
mkdir -p "$OUT"
for feature in "${features[@]}"; do
	PKG=digikam-models-$feature
	D=$W/$PKG
	mkdir -p "$D/DEBIAN" "$D/usr/share/sparky-install-models/profiles" "$D/usr/share/sparky-install-models/licences/$PKG" \
		"$D/usr/share/digikam/facesengine" "$D/var/lib/digikam/models" "$D/usr/share/doc/$PKG" "$D/usr/lib/systemd/catalog"
	# the profile, the links and the facts the control file and the maintainer scripts need, from features.json
	python3 -I - "$I/features.json" "$PKG" "$D" "$I/licences" >"$W/$PKG.facts" <<'PYEOF'
import hashlib, json, os, shutil, sys
features, package, root, licences = sys.argv[1:5]
data = json.load(open(features))
f = next(x for x in data['features'] if x['package'] == package)
files = [dict(file=x['file'], url=data['base'] + x['path'] + x['file'], bytes=x['bytes'], sha256=x['sha256'])
         for x in f['files']]
texts = []
for licence in f['licences']:
    source = os.path.join(licences, licence['text'])
    body = open(source, 'rb').read()
    target = os.path.join(root, 'usr/share/sparky-install-models/licences', package, licence['text'])
    shutil.copyfile(source, target)
    os.chmod(target, 0o644)
    texts.append(dict(name=licence['name'], url=licence['url'], file=package + '/' + licence['text'],
                      sha256=hashlib.sha256(body).hexdigest()))
profile = dict(package=package, version=data['version'], title=f['title'], root=data['root'], files=files,
               download_bytes=sum(x['bytes'] for x in files), consent_required=False, licences=texts,
               group='digikam-models')
path = os.path.join(root, 'usr/share/sparky-install-models/profiles', package + '.json')
with open(path, 'w') as out:
    json.dump(profile, out, indent=1, sort_keys=True)
    out.write('\n')
for x in files:
    os.symlink(os.path.join(data['root'], x['file']), os.path.join(root, 'usr/share/digikam/facesengine', x['file']))
print('BYTES=%d' % profile['download_bytes'])
print('SOURCE=%s' % files[0]['url'])
print('TITLE=%s' % json.dumps(f['title']))
print('SUMMARY=%s' % json.dumps(f['summary']))
print('USE=%s' % json.dumps(f['use']))
import shlex, textwrap
body = ("This package downloads digiKam's model files for %s from KDE's own server while it is set up (%d bytes: %s), "
        "checks each against the size and SHA-256 digiKam records for it, and places them where digiKam and Showfoto look "
        "(/usr/share/digikam/facesengine, linked to /var/lib/digikam/models), so the programs do not ask for them at start. "
        "On a metered connection nothing is downloaded; a failed download and a metered connection are kept as a problem "
        "with a Repair button, and the package stays installed. Removing the package removes the files it downloaded; the "
        "feature then says which package brings them." % (f['use'], profile['download_bytes'], ', '.join(x['file'] for x in files)))
print('LONG=%s' % shlex.quote('\n'.join(' ' + l for l in textwrap.wrap(body, 78))))
PYEOF
	. "$W/$PKG.facts"
	sparky-stereo-problems catalog "$PKG" "$I/problems" "$D/usr/lib/systemd/catalog" --subject LOCAL1
	install -m 644 "$I/copyright" "$I/README.md" "$I/CHANGELOG" "$D/usr/share/doc/$PKG/"
	install -m 755 "$I/postinst.sh" "$D/DEBIAN/postinst"
	install -m 755 "$I/postrm.sh" "$D/DEBIAN/postrm"
	# Installed-Size counts the files the package downloads too, so apt's "additional disk space" is what the person
	# loses on the disk
	LONG=$(printf '%b' "$LONG")
	SIZE=$(( $(du -sk --exclude=DEBIAN "$D" | cut -f1) + (BYTES + 1023) / 1024 ))
	cat >"$D/DEBIAN/control" <<EOS
Package: $PKG
Version: $(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$I/features.json")
Architecture: all
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Installed-Size: $SIZE
Depends: python3, sparky-stereo-apt (>= 20261212.748.1~sparky9~0), sparky-stereo-problems (>= 0.2.5)
Enhances: digikam, showfoto
Sparky-Install-Download-Size: $BYTES
Sparky-Install-Download-Source: $SOURCE
Sparky-Install-Download-Metered: hold
Section: graphics
Priority: optional
Homepage: https://www.digikam.org
Description: $SUMMARY
$LONG
EOS
	(cd "$D" && find . -path ./DEBIAN -prune -o -type f -print | sed 's|^\./||' | sort | xargs md5sum) >"$D/DEBIAN/md5sums"
	mkdir -p "$W/authoring-$feature/build-tools"
	cp -a "$I/." "$W/authoring-$feature/"
	cp "$COPY" "$W/authoring-$feature/build-tools/"
	PYTHONPATH="$HERE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone "$D" "$OUT" --authoring "$W/authoring-$feature" \
		--build-dependency sparky-stereo-problems
done
