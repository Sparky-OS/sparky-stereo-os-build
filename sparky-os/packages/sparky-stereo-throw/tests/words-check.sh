#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# The words, each step run and said whatever the earlier ones gave: the table has no fault, its catalogues are what it gives,
# every sentence the code shows is in it, and each of the three checks fails on a copy made bad. Translations still owed are
# said, never a fault. Exit 0 only when every step holds. Usage: words-check.sh
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
failed=0
step() { # NAME EXPECTED_STATUS EXPECTED_TEXT COMMAND... : the command's exit status and a text its output must hold
	local name=$1 want=$2 text=$3 got=0
	shift 3
	"$@" > "$W/out" 2>&1 || got=$?
	if [ "$got" = "$want" ] && grep -qF -- "$text" "$W/out"; then
		echo "PASS $name (exit $got): $(grep -F -m 1 -- "$text" "$W/out")"
	else
		echo "FAIL $name: exit $got, $want expected with \"$text\""
		sed 's/^/    /' "$W/out"
		failed=$((failed + 1))
	fi
}
T=po/tools
step "the table has no fault" 0 "RESULT: PASS" python3 -B -I "$HERE/$T/check-po.py" --owed "$W/owed.json"
grep '^LANGUAGES: ' "$W/out" || { echo "FAIL the table's LANGUAGES line is missing"; failed=$((failed + 1)); }
step "the catalogues are what the table gives" 0 "RESULT: PASS" python3 -B "$HERE/$T/make-po.py" --check
step "every sentence of the sources is in the table" 0 " 0 missing from the table" python3 -B -I "$HERE/$T/check-sources.py" "$HERE"

# the controls: a lost %1 and "Throw" translated away are two faults, a missing German sentence is owed
python3 -I - "$HERE/$T/strings.py" "$W/bad.py" <<'PY'
import sys
s = open(sys.argv[1], encoding="utf-8").read()
for old, new in (('"pt_BR": "O Throw para %1 não conseguiu iniciar a transmissão: %2"', '"pt_BR": "O Throw não conseguiu iniciar a transmissão: %2"'),
                 ('"pt_BR": "%1 encerrou o Throw."', '"pt_BR": "%1 encerrou o jogar."'),
                 ('"de": "Der Throw-Dienst läuft nicht (org.sparky.Throw).",', '')):
    assert s.count(old) == 1, old
    s = s.replace(old, new)
open(sys.argv[2], "w", encoding="utf-8").write(s)
PY
step "control: a table with a lost %1 and a lost Throw" 2 "RESULT: FAIL" python3 -B -I "$HERE/$T/check-po.py" --owed "$W/bad.json" "$W/bad.py"
step "control: its missing German sentence is owed" 0 "one more" python3 -I - "$W/owed.json" "$W/bad.json" <<'PY'
import json, sys
a, b = (json.load(open(p, encoding="utf-8"))["owed"] for p in sys.argv[1:])
more = [e for e in b if e not in a and "de" in e["languages"]]
print("one more" if [e["sentence"] for e in more] == ["The Throw service is not running (org.sparky.Throw)."] else more)
PY
mkdir -p "$W/copy/po"
cp -r "$HERE/kcm" "$HERE/src" "$W/copy/"
cp -r "$HERE/po/." "$W/copy/po/"
sed -i '0,/^msgstr "[^"]/s//&x/' "$W/copy/po/de/sparky-stereo-throw.po"
step "control: a German catalogue changed by hand" 1 "FAIL de/sparky-stereo-throw.po" python3 -B "$W/copy/$T/make-po.py" --check
sed -i 's|text: i18ndc("sparky-stereo-throw", "@info no Cast device or television announced itself"|text: i18ndc("sparky-stereo-throw", "@info", "A sentence nobody translated.") + i18ndc("sparky-stereo-throw", "@info no Cast device or television announced itself"|' "$W/copy/kcm/ui/main.qml"
step "control: one sentence more on the page" 1 "not in the table: [@info] A sentence nobody translated." python3 -B -I "$W/copy/$T/check-sources.py" "$W/copy"
cp "$HERE/kcm/ui/main.qml" "$W/copy/kcm/ui/main.qml"
sed -i '0,/i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)/s//QStringLiteral("no device %1 has been found").arg(id)/' "$W/copy/src/daemon.cpp"
step "control: an answer of the service in plain English" 1 "shown without a translation: no device %1 has been found" python3 -B -I "$W/copy/$T/check-sources.py" "$W/copy"
[ "$failed" = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL ($failed steps)"
[ "$failed" = 0 ]
