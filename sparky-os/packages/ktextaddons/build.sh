#!/bin/bash
# Created by Daniel Ramos (Capitain Jack) 2026/11/21
# Copyright 2026 under the GNU GPL3 License
# Debian's ktextaddons 2.3.0-2 with the edition's series (row 1229 followed Debian testing's move from 2.1.2-8, on which
# KDE PIM 4:26.08.2-3 now depends at >= 2.3.0~). KDE's text add-ons follow the Partners page (ORDER 70,
# partners-follow.patch). Dictation with Vibe (ORDER 72): the vibe engine; every engine said when it cannot take a
# dictation (an engine kept that this version lacks, Whisper without its Python side), the Vibe server
# started at the press of the dictation button. The dictation catalogue patches follow their code. The Vibe engine sends
# the language set in Vibe, or none, so the model chooses (never detect_language, which Vibe answers with an empty text).
# Upstream's speech-to-text manager and exported settings dialog, which 2.1.2-8+stereo3d5 carried as backports, are
# 2.3.0's own.
# +stereo3d2 (row 1229, continuation 1): the libraries Break the builds of kdepim-addons, libksieve and pim-sieve-editor
# made against 2.1.2 (they allocate TextAutoGenerateManager and TextAutoGenerateQuickAskWidget at the old sizes or name
# symbols 2.3.0 removed), so a partial upgrade takes their rebuilds; the data package that ships the Whisper and Kokoro
# helpers Depends on python3-venv (their settings install each helper's Python environment); the mark for an engine a
# version only lists goes with its sentence (no 2.3.0 engine carries it).
# Run inside a clean distribution build container with the source dependencies installed.
# SOURCE_DSC names the unmodified Debian 2.3.0-2 source and its adjacent archives.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPRO="$HERE/../../repo/reproducible.py"
: "${SOURCE_DATE_EPOCH:?a source is dated by its recipe, never by the clock: export SOURCE_DATE_EPOCH (python3 sparky-os/repo/reproducible.py epoch RECIPE_DIR) or run through build-provenance.sh}"
SOURCE_DATE_RFC2822=$(python3 "$REPRO" rfc2822 "$SOURCE_DATE_EPOCH")
export SOURCE_DATE_EPOCH SOURCE_DATE_RFC2822
: "${SPARKY_LC_ARCHIVE_CONFIG:?Set an explicit public signed archive configuration}"
: "${SPARKY_LC_SCRATCH:?Set private archive qualification scratch}"
: "${LEAN_TOOLKIT:?Set the accepted archive-backed Lean Code toolkit}"
[ -f "$LEAN_TOOLKIT/lean/archive.py" ] || { echo 'Archive-backed Lean Code toolkit required' >&2; exit 1; }
: "${SOURCE_DSC:?Set SOURCE_DSC to Debian ktextaddons_2.3.0-2.dsc}"
: "${BUILD_ROOT:?Set BUILD_ROOT to a new disposable directory}"
: "${OUT:?Set OUT to a new candidate directory}"
export DEBFULLNAME='Daniel Ramos (Capitain Jack)' DEBEMAIL=Capitain_Jack@yahoo.com
export DEB_BUILD_OPTIONS="nocheck parallel=${JOBS:-4}" DEB_BUILD_PROFILES=nocheck
export LC_ALL=C.UTF-8
VERSION=2.3.0-2+stereo3d2
# the generation that first followed Debian 2.3.0-2: its changelog entry keeps its own version below
FIRST_VERSION=2.3.0-2+stereo3d1
printf '%s  %s\n' c9cfc990f48c1bb278e6cda7e55d6e96c0121d04c7900335b05f5f64ad98e547 "$SOURCE_DSC" | sha256sum -c -
[ ! -e "$BUILD_ROOT/authored" ] && [ ! -e "$OUT/authored" ]
mkdir -p "$BUILD_ROOT" "$OUT/authored"
cp "$(dirname "$SOURCE_DSC")"/ktextaddons_2.3.0.orig.tar.* "$BUILD_ROOT/"
dpkg-source -x "$SOURCE_DSC" "$BUILD_ROOT/authored"
cd "$BUILD_ROOT/authored"
mkdir -p debian/patches
for patch in partners-follow.patch vibe-speech-to-text.patch vibe-speech-to-text-pt-br.patch \
	speech-engines-said-server-at-press.patch speech-engines-said-server-at-press-pt-br.patch \
	speech-to-text-eight-languages.patch speech-vibe-language-of-vibes-store.patch; do
	cp "$HERE/$patch" debian/patches/
	printf '%s\n' "$patch" >> debian/patches/series
done
# the vibe engine is one more plugin of the speech-to-text library
printf '%s\n' 'usr/lib/*/qt6/plugins/kf6/speechtotext/speechtotext_vibe.so' >> debian/libkf6textspeechtotext1.install
# the vibe engine's files are ours: credited after Debian's paragraphs, each with its SPDX licence
cat >> debian/copyright <<'COPYRIGHT'

Files: textspeechtotext/speechtotext/plugins/vibe/*
Copyright: 2026 Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
License: GPL-2+
Comment: Sparky Stereo OS: the Vibe speech-to-text engine (ORDER 72).

Files: textspeechtotext/speechtotext/plugins/vibe/CMakeLists.txt
       textspeechtotext/speechtotext/plugins/vibe/autotests/CMakeLists.txt
Copyright: 2026 Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
License: BSD-3-Clause

Files: textspeechtotext/speechtotext/plugins/vibe/vibe.json
       textspeechtotext/speechtotext/plugins/vibe/vibe.json.license
Copyright: 2026 Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
License: CC0-1.0
COPYRIGHT
dpkg-source --before-build .
python3 - <<'PY'
from pathlib import Path
path = Path('debian/control')
text = path.read_text()
old = next(line for line in text.splitlines() if line.startswith('Maintainer: '))
text = text.replace(old, 'Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>\nXSBC-Original-' + old, 1)
home = next(line for line in text.splitlines() if line.startswith('Homepage: '))
text = text.replace(home, 'Homepage: https://sparkylinux.org\nBugs: https://github.com/Sparky-OS/sparky-stereo-os/issues', 1)
path.write_text(text)
PY
# the rebuilt users, at Debian's own rebuild of the same version or ours: every build of 26.08.2-2 itself and before is
# broken by these libraries (a binNMU +b1 of Debian's, and the edition's +stereo3d1, both sort above +b1~)
python3 - <<'CONTROL'
from pathlib import Path
path = Path('debian/control')
text = path.read_text()


def field(text, stanza, name, value):
    start = text.index('Package: ' + stanza + '\n')
    end = text.find('\n\n', start)
    end = len(text) if end == -1 else end
    lines = text[start:end].split('\n')
    assert not any(l.startswith(name + ':') for l in lines), (stanza, name)
    at = next(i for i, l in enumerate(lines) if l.startswith('Depends:')) + 1
    while at < len(lines) and lines[at].startswith(' '):
        at += 1
    lines.insert(at, name + ': ' + value)
    return text[:start] + '\n'.join(lines) + text[end:]


text = field(text, 'libkf6textautogeneratetext1', 'Breaks',
             'kdepim-addons (<< 26.08.2-2+b1~),\n        libkpim6ksieveui6 (<< 4:26.08.2-2+b1~),\n'
             '        pim-sieve-editor (<< 4:26.08.2-2+b1~),')
text = field(text, 'libkf6textaddonswidgets1', 'Breaks', 'pim-sieve-editor (<< 4:26.08.2-2+b1~),')
# the Whisper and Kokoro helpers this package ships run in a Python environment their settings create with venv
start = text.index('Package: libktextaddons-data\n')
old = 'Depends: python3:any,\n'
at = text.index(old, start)
text = text[:at] + 'Depends: python3:any,\n         python3-venv,\n' + text[at + len(old):]
path.write_text(text)
CONTROL
grep -n -A3 'Breaks: kdepim-addons\|Breaks: pim-sieve-editor\|python3-venv' debian/control
dch --date "$SOURCE_DATE_RFC2822" --newversion "$FIRST_VERSION" --distribution mashtabba \
	'Follow Debian 2.3.0-2: the edition series rebased; KDE PIM 4:26.08.2-3 needs these libraries at 2.3.0 or later (row 1229).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'KDE text add-ons follow System Settings, Partners, when the person set up no instance; Start Ollama opens Partners; its two sentences in the ten languages (ORDER 70).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'Dictation with Vibe: a vibe engine that runs vibe-server only while a recording is transcribed, started at the press of the dictation button, failures said to the person, Partners default for speech; the language set in Vibe is sent, else none, so the model chooses (ORDER 72).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'Every speech-to-text engine says why it cannot take a dictation (missing, its program missing, Whisper without its Python side, what Whisper reports) and no other engine is taken in its place (ORDER 72, ported in row 1229).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'The backports of upstream speech-to-text manager and exported settings dialog are dropped: 2.3.0 has them (row 1229).'
dch --date "$SOURCE_DATE_RFC2822" --newversion "$VERSION" --distribution mashtabba \
	'The libraries Break the builds of kdepim-addons, libkpim6ksieveui6 and pim-sieve-editor made against 2.1.2, which allocate TextAutoGenerateManager or TextAutoGenerateQuickAskWidget at the old sizes or name symbols 2.3.0 removed: a partial upgrade takes their rebuilds (row 1229).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'libktextaddons-data Depends on python3-venv: the Whisper and Kokoro helpers it ships run in the Python environment their settings install (row 1229).'
dch --date "$SOURCE_DATE_RFC2822" --append \
	'No 2.3.0 engine is only listed, so the X-KTextAddons-NotAvailable mark, its sentence and its catalogue entries go (row 1229).'
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-source -b .
cp "$BUILD_ROOT"/*.dsc "$BUILD_ROOT"/*.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* "$OUT/authored/"
dpkg-source -x "$BUILD_ROOT/ktextaddons_${VERSION}.dsc" "$BUILD_ROOT/lean-source"
PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.debian_prepare "$BUILD_ROOT/lean-source" "$VERSION+lc1" --toolkit "$LEAN_TOOLKIT"
cd "$BUILD_ROOT/lean-source"
python3 "$REPRO" normalize-tree "$SOURCE_DATE_EPOCH" .
dpkg-buildpackage -us -uc -j"${JOBS:-4}"
# the stage is the source closure, in one folder: the archives, the .dsc and every file it names, the buildinfo and the changes
cp "$BUILD_ROOT"/*+lc1_*.deb "$BUILD_ROOT"/*+lc1.dsc "$BUILD_ROOT"/*+lc1.debian.tar.* "$BUILD_ROOT"/*.orig.tar.* \
	"$BUILD_ROOT"/*+lc1_*.buildinfo "$BUILD_ROOT"/*+lc1_*.changes "$OUT/"
# the release gate: every archive and its HR companions carry a valid lc1 record; the build record is written beside them
(cd "$OUT" && PYTHONPATH="$LEAN_TOOLKIT" python3 -m lean.release check-debs ./*.deb)
cp .sparky-lc/source.json "$OUT/native-source.json"
(cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
