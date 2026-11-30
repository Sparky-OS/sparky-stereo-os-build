#!/bin/bash
# Row 1024: the two kinds of remedy a kept problem can have, against the installed sparky-stereo-problems, in a
# throwaway container as root. A repair the machine runs (--repair) and a place the person is taken to in their own
# session (--action, with its own button text in the package's languages). Each check states what the engine must do;
# 0.2.4 fails the checks marked "(row 1024)".
# Usage: remedy-tests.sh   (exit status: the number of failed checks)
set -u
fail=0
ok() { echo "PASS  $1"; }
no() { echo "FAIL  $1"; fail=$((fail + 1)); }
check() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
B=sparky-stereo-problems
P=demo-remedy
M=/var/lib/sparky-stereo-problems
W=$(mktemp -d)
pyck() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if ($2) else 1)" "$1" 2>/dev/null; }
# the demo package's messages (a title, the problem's text, the button's words), in English and Portuguese
mkdir -p $W/lang $W/catalog
cat > $W/lang/en <<'EOF'
LOCAL1="Demo"
LOCAL2="The demo token's software is not installed."
LOCAL3="Install the token's software…"
EOF
cat > $W/lang/pt_BR <<'EOF'
LOCAL1="Demonstração"
LOCAL2="O programa do token de demonstração não está instalado."
LOCAL3="Instalar o programa do token…"
EOF
$B catalog $P $W/lang $W/catalog --subject LOCAL1 >/dev/null
export SPARKY_STEREO_PROBLEMS_CATALOG=$W/catalog:/usr/lib/systemd/catalog
localedef -i pt_BR -f UTF-8 pt_BR.UTF-8 2>/dev/null || true
ACTION='{"id":"token-software","label":["LOCAL3"],"command":["systemsettings","kcm_sparky_tokens","--args","software demo"]}'
reset() { rm -rf $M/* $M/.lock; }

echo "== control: a repair that fails, kept again by its package with the same repair, keeps its evidence"
reset
$B keep --machine $P ctl LOCAL2 --repair '["sh","-c","echo still broken; exit 3"]' 2>/dev/null
$B repair --machine $P ctl >$W/ctl.out 2>&1; rc=$?
check "a failing repair exits with its status" "[ $rc = 3 ]"
check "its output is the record's evidence" "pyck $M/${P}_ctl.json 'd[\"last_repair\"][\"output\"].strip() == \"still broken\" and d[\"repairs_failed\"] == 1'"
$B keep --machine $P ctl LOCAL2 --repair '["sh","-c","echo still broken; exit 3"]' 2>/dev/null
check "kept again with the same repair: the failed repair stays shown" "pyck $M/${P}_ctl.json 'd[\"last_repair\"] is not None and d[\"repairs_failed\"] == 1'"

echo "== the package changes the remedy from a repair to a place in the person's session"
$B keep --machine $P ctl LOCAL2 --action "$ACTION" 2>/dev/null
check "the record has no repair and one action" "pyck $M/${P}_ctl.json 'd[\"repair\"] == [] and [a[\"id\"] for a in d[\"actions\"]] == [\"token-software\"]'"
check "(row 1024) a failed repair that is no longer offered is no longer shown" "pyck $M/${P}_ctl.json 'd[\"last_repair\"] is None and d[\"repairs_failed\"] == 0'"
$B list --json $P >$W/l.json
check "list --json gives the button's words in the person's language" "pyck $W/l.json 'd[0][\"labels\"] == [\"Install the token\\u2019s software\\u2026\"]'"
LANG=pt_BR.UTF-8 $B list --json $P >$W/l-pt.json
check "and in Portuguese" "pyck $W/l-pt.json 'd[0][\"labels\"] == [\"Instalar o programa do token\\u2026\"]'"
$B list $P >$W/l.txt
check "(row 1024) the list says where to go, with the button's words and the command" "grep -qF 'In your session: Install the token’s software… (systemsettings kcm_sparky_tokens --args software demo)' $W/l.txt"
check "the list shows no Repair line for it" "! grep -q 'Repair:' $W/l.txt"
LANG=pt_BR.UTF-8 $B list $P >$W/l-pt.txt
check "(row 1024) and in Portuguese" "grep -qF 'Na sua sessão: Instalar o programa do token… (systemsettings kcm_sparky_tokens --args software demo)' $W/l-pt.txt"
$B repair --machine $P ctl >$W/r.out 2>&1; rc=$?
check "repair of a problem with no repair exits 1" "[ $rc = 1 ]"
check "(row 1024) repair says the place to go instead of only 'no repair command'" "grep -qF 'is finished in your own session, with Install the token’s software… (systemsettings kcm_sparky_tokens --args software demo)' $W/r.out"
LANG=pt_BR.UTF-8 $B repair --machine $P ctl >$W/r-pt.out 2>&1
check "(row 1024) and in Portuguese" "grep -qF 'ele é resolvido na sua própria sessão, com Instalar o programa do token… (systemsettings kcm_sparky_tokens --args software demo)' $W/r-pt.out"
check "the record is unchanged by that repair (no failed repair added)" "pyck $M/${P}_ctl.json 'd[\"last_repair\"] is None'"

echo "== a problem with no repair and no action keeps today's sentence"
$B keep --machine $P bare LOCAL2 2>/dev/null
$B repair --machine $P bare >$W/b.out 2>&1; rc=$?
check "exit 1 and 'no repair command'" "[ $rc = 1 ] && grep -qF 'has no repair command; its message says what to do.' $W/b.out"

echo "== a repair that runs, exits 0 and keeps the problem again keeps its own output"
reset
$B keep --machine $P kept LOCAL2 --repair '["sh","-c","echo The token software is still missing. >&2; sparky-stereo-problems keep --machine demo-remedy kept LOCAL2 --quiet --repair \"[\\\"true\\\"]\"; exit 0"]' 2>/dev/null
$B repair --machine $P kept >$W/k.out 2>&1; rc=$?
check "exit 1: ran, but the problem was kept again" "[ $rc = 1 ] && grep -qF 'but the problem was kept again' $W/k.out"
check "(row 1024) the command's own output is the record's evidence" "pyck $M/${P}_kept.json 'd[\"last_repair\"][\"output\"].strip() == \"The token software is still missing.\"'"

rm -rf "$W"
echo "== $( [ $fail = 0 ] && echo ALL PASS || echo "$fail FAILED")"
exit $fail
