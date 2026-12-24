#!/bin/bash
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# The words, each step run and said whatever the earlier ones gave: the table has no fault, its catalogues are what it gives,
# every sentence the code shows is in it and every one of it is shown, and each of the three checks fails on a copy made bad:
# words-forms.py plants the known forms of a text in the code, one at a time. The translators' page-maker is stopped as it writes
# (page-maker.py; its other stops need the programs' catalogues: run that test without --writing-alone where they are). Translations
# still owed are said, never a fault. Exit 0 only when every step holds. Usage: words-check.sh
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
# what a table can hold and a person would read wrong: %10 for %1, a translation that is its English, a number's forms
cat > "$W/edit.py" <<'PY'
import sys
s = open(sys.argv[1], encoding="utf-8").read()
for old, new in zip(sys.argv[3::2], sys.argv[4::2]):
    assert s.count(old) == 1, (s.count(old), old)
    s = s.replace(old, new)
open(sys.argv[2], "w", encoding="utf-8").write(s)
PY
table() { python3 -I "$W/edit.py" "$HERE/$T/strings.py" "$@"; }
count=$(sed -n 's/^LANGUAGES: \([0-9]*\) .*/\1/p' < <(python3 -B -I "$HERE/$T/check-po.py"))
# what the check says of the table as it stands: a count while sentences are owed, "complete" when none is
asis="LANGUAGES: ${count:-0} sentences owed"; [ -n "$count" ] || asis="LANGUAGES: complete"
table "$W/ten.py" '"es": "%1 cerró el Throw."' '"es": "%10 cerró el Throw."'
step "control: %10 where the English has %1" 1 "FAIL es: placeholders ['%10'] != ['%1']: %1 closed the Throw." python3 -B -I "$HERE/$T/check-po.py" "$W/ten.py"
table "$W/english.py" '"es": "%1 cerró el Throw."' '"es": "%1 closed the Throw."'
step "control: a translation that is its English is owed" 0 "LANGUAGES: $((${count:-0} + 1)) sentences owed" python3 -B -I "$HERE/$T/check-po.py" "$W/english.py"
table "$W/marked.py" '"es": "%1 cerró el Throw."' '"es": "%1 closed the Throw."' '    "Details": (("de",), "the German word"),' '    "Details": (("de",), "the German word"), "%1 closed the Throw.": (("es",), "a test"),'
step "control: the same, marked with its reason, is not" 0 "$asis" python3 -B -I "$HERE/$T/check-po.py" "$W/marked.py"
table "$W/idle.py" '    "Details": (("de",), "the German word"),' '    "Details": (("de", "fr"), "the German word"),'
step "control: a mark that names no such translation" 1 "FAIL fr: SAME names what no translation is" python3 -B -I "$HERE/$T/check-po.py" "$W/idle.py"
table "$W/swap.py" '"de": "Der Throw an %1 konnte seinen Stream nicht starten: %2"' '"de": "%2: der Throw an %1 konnte seinen Stream nicht starten"'
step "a language may take %2 before %1" 0 "RESULT: PASS" python3 -B -I "$HERE/$T/check-po.py" "$W/swap.py"
number='DAEMON += [("@info a probe", ("%1 second", "%1 seconds"), {"pt_BR": ["%1 segundo", "%1 segundos"], "es": ["%1 segundo", "%1 segundos"], "fr": ["%1 seconde", "%1 secondes"], "de": ["%1 Sekunde", "%1 Sekunden"], "pl": ["%1 sekunda", "%1 sekundy", "%1 sekund"], "ja": ["%1 秒"], "ko": ["%1초"], "zh_CN": ["%1 秒"], "zh_TW": ["%1 秒"]})]'
table "$W/number.py" '# the translated keys of three files' "$number
# the translated keys of three files"
step "a sentence with a number and its forms has no fault" 0 "RESULT: PASS" python3 -B -I "$HERE/$T/check-po.py" "$W/number.py"
table "$W/two.py" '# the translated keys of three files' "${number/, \"%1 sekund\"]/]}
# the translated keys of three files"
step "control: Polish with two forms of a number" 1 "FAIL pl: not the number of plural forms this language has" python3 -B -I "$HERE/$T/check-po.py" "$W/two.py"
table "$W/plural.py" '# the translated keys of three files' "${number/\"%1 seconde\", \"%1 secondes\"/\"%1 second\", \"%1 seconds\"}
# the translated keys of three files"
step "control: a number whose French is its English in every form is owed" 0 "LANGUAGES: $((${count:-0} + 1)) sentences owed" python3 -B -I "$HERE/$T/check-po.py" "$W/plural.py"
python3 -I "$W/edit.py" "$W/plural.py" "$W/plural-marked.py" 'SAME = {' 'SAME = {("%1 second", "%1 seconds"): (("fr",), "a test"),'
step "control: the same number, marked with its reason, is not" 0 "$asis" python3 -B -I "$HERE/$T/check-po.py" "$W/plural-marked.py"
mkdir -p "$W/number/po" "$W/mo"
cp -r "$HERE/kcm" "$HERE/data" "$W/number/"
cp -r "$HERE/po/." "$W/number/po/"
cp "$W/number.py" "$W/number/$T/strings.py"
python3 -B "$W/number/$T/make-po.py" > "$W/out"
step "Polish counts 1, 2, 5, 12, 22 and 25 by its three forms" 0 "sekunda sekundy sekund sekund sekundy sekund" python3 -I - "$W/number/po/pl/sparky-stereo-throw.po" "$W/mo/pl.mo" <<'PY'
import gettext, subprocess, sys
subprocess.run(["msgfmt", "-c", "-o", sys.argv[2], sys.argv[1]], check=True)
t = gettext.GNUTranslations(open(sys.argv[2], "rb"))
print(*[t.npgettext("@info a probe", "%1 second", "%1 seconds", n).split()[1] for n in (1, 2, 5, 12, 22, 25)])
PY
cat > "$W/count.py" <<'PY'
import gettext, subprocess, sys
subprocess.run(["msgfmt", "-c", "-o", sys.argv[2], sys.argv[1]], check=True)
t = gettext.GNUTranslations(open(sys.argv[2], "rb"))
print(*[t.npgettext("@info a probe", "%1 second", "%1 seconds", n).split()[1] for n in (0, 1, 2)])
PY
step "French counts 0, 1 and 2 as KDE's catalogues do" 0 "seconde seconde secondes" python3 -I "$W/count.py" "$W/number/po/fr/sparky-stereo-throw.po" "$W/mo/fr.mo"
step "Brazilian Portuguese counts 0, 1 and 2 as KDE's catalogues do" 0 "segundo segundo segundos" python3 -I "$W/count.py" "$W/number/po/pt_BR/sparky-stereo-throw.po" "$W/mo/pt_BR.mo"
step "German counts 0, 1 and 2 as KDE's catalogues do" 0 "Sekunden Sekunde Sekunden" python3 -I "$W/count.py" "$W/number/po/de/sparky-stereo-throw.po" "$W/mo/de.mo"

mkdir -p "$W/copy/po"
cp -r "$HERE/kcm" "$HERE/src" "$HERE/data" "$HERE/debian" "$HERE/CMakeLists.txt" "$W/copy/"
cp -r "$HERE/po/." "$W/copy/po/"
sed -i '0,/^msgstr "[^"]/s//&x/' "$W/copy/po/de/sparky-stereo-throw.po"
sed -i 's/^Comment=Throw to televisions/&\nComment[de]=Throw (senden) an Google-Cast-Geräte\nX-Was=/' "$W/copy/data/sparkystereothrow.notifyrc"
step "control: a file's key the table does not give" 1 "FAIL data/sparkystereothrow.notifyrc: not what strings.py gives" python3 -B "$W/copy/$T/make-po.py" --check
step "control: a German catalogue changed by hand" 1 "FAIL de/sparky-stereo-throw.po" python3 -B "$W/copy/$T/make-po.py" --check
sed -i 's|text: i18ndc("sparky-stereo-throw", "@info no Cast device or television announced itself"|text: i18ndc("sparky-stereo-throw", "@info", "A sentence nobody translated.") + i18ndc("sparky-stereo-throw", "@info no Cast device or television announced itself"|' "$W/copy/kcm/ui/main.qml"
step "control: one sentence more on the page" 1 "not in the table: [@info] A sentence nobody translated." python3 -B -I "$W/copy/$T/check-sources.py" "$W/copy"
cp "$HERE/kcm/ui/main.qml" "$W/copy/kcm/ui/main.qml"
sed -i '0,/i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)/s//QStringLiteral("no device %1 has been found").arg(id)/' "$W/copy/src/daemon.cpp"
step "control: an answer of the service in plain English" 1 ": no device %1 has been found" python3 -B -I "$W/copy/$T/check-sources.py" "$W/copy"
cp "$HERE/src/daemon.cpp" "$W/copy/src/daemon.cpp"
printf 'PAGE += [("@info no Cast device announced itself", "No Cast device found on this network.", {})]\n' >> "$W/copy/$T/strings.py"
step "control: a sentence of the table no source shows" 1 "shown by no source: [@info no Cast device announced itself] No Cast device found on this network." python3 -B -I "$W/copy/$T/check-sources.py" "$W/copy"
step "each form of a text in the code stops its check, by name" 0 "RESULT: PASS" python3 -B -I "$HERE/tests/words-forms.py" "$HERE"
step "the page-maker replaces its three files or none" 0 "RESULT: PASS" python3 -B -I "$HERE/tests/page-maker.py" --writing-alone
[ "$failed" = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL ($failed steps)"
[ "$failed" = 0 ]
