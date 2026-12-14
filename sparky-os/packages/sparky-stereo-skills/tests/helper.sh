#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/10/16
# Copyright 2026 under the GNU GPL3 License
# Last update 2026/12/14
# Checks sparky-stereo-skills as installed (or the one named by HELPER), in a throwaway home: what it links, what it
# leaves alone, what it skips, how it follows an upgrade, what it removes, its archive, its languages and its refusal
# to run as root. Run as an ordinary user inside a container; prints ok or FAIL per check and exits 1 on any FAIL.
set -uo pipefail
HELPER=${HELPER:-/usr/bin/sparky-stereo-skills}
SYSTEM=${SPARKY_STEREO_SKILLS:-/usr/share/sparky-stereo-os/skills}
T=$(mktemp -d "${TMPDIR:-/var/tmp}/skills-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fail=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
# the whole output first: grep -q closes the pipe early, and pipefail would count that as a failure
# shellcheck disable=SC2329 # called through check's eval
says() { local out; out=$(env "$1" "$HELPER" status 2>&1); grep -q "$2" <<<"$out"; }

# A copy of the installed skills, so skills can be added, broken and removed as an upgrade would
F=$T/skills
cp -a "$SYSTEM" "$F"
export SPARKY_STEREO_SKILLS=$F
# no other skill set unless a check below adds one (an installed system may have some in /usr/share/agent-skills/paths.d)
export AGENT_SKILLS_PATHS=$T/paths.d
mkdir -p "$AGENT_SKILLS_PATHS"
valid=$(for d in "$F"/*/; do head -n 1 "$d/SKILL.md" | grep -qx -- --- && echo x; done | wc -l)
total=$(find "$F" -mindepth 1 -maxdepth 1 -type d | wc -l)
real_packages=$(for d in "$F"/*/; do
	awk 'NR > 1 && /^---[ \t]*$/ {exit}
		/^  requires-packages:/ {sub(/^  requires-packages:[ \t]*/, ""); print; exit}' "$d/SKILL.md"
done | sed 's/|/ /g' | xargs)
export HOME=$T/home XDG_CONFIG_HOME=$T/home/.config LANG=C.UTF-8 LC_ALL='' LC_MESSAGES=''
unset DISPLAY WAYLAND_DISPLAY
mkdir -p "$HOME/.claude" "$HOME/.codex" "$HOME/.claude/skills/audio"
echo 'my own skill' >"$HOME/.claude/skills/audio/SKILL.md"
mkdir "$F/zz-single" "$F/zz-alternative" "$F/zz-absent"
printf -- '---\nname: zz-single\ndescription: A skill gated by one package.\n  requires-packages: zz-single-package\n---\n\n# Single\n' >"$F/zz-single/SKILL.md"
printf -- '---\nname: zz-alternative\ndescription: A skill gated by package alternatives.\n  requires-packages: zz-alternative-absent | zz-alternative-present\n---\n\n# Alternative\n' >"$F/zz-alternative/SKILL.md"
printf -- '---\nname: zz-absent\ndescription: A skill whose package is absent.\n  requires-packages: zz-absent-package\n---\n\n# Absent\n' >"$F/zz-absent/SKILL.md"
valid=$(for d in "$F"/*/; do head -n 1 "$d/SKILL.md" | grep -qx -- --- && echo x; done | wc -l)
total=$(find "$F" -mindepth 1 -maxdepth 1 -type d | wc -l)
echo "skills in the copy: $total, with a header: $valid"
packages='zz-single-package zz-alternative-present'" $real_packages"
export SPARKY_STEREO_PACKAGES="$packages"

out=$("$HELPER" link 2>&1); echo "$out" | sed 's/^/     /'
n_agents=$(find "$HOME/.agents/skills" -maxdepth 1 -type l | wc -l)
n_claude=$(find "$HOME/.claude/skills" -maxdepth 1 -type l | wc -l)
check "the skill whose only package is present is linked into ~/.agents/s and ~/.claude" '[ -L "$HOME/.agents/skills/zz-single" ] && [ -L "$HOME/.claude/skills/zz-single" ]'
check "a package alternative is accepted ($n_agents agents, $valid skills, 2 gated)" '[ -L "$HOME/.agents/skills/zz-alternative" ] && [ -L "$HOME/.claude/skills/zz-alternative" ] && [ "$n_agents" -eq $((valid - 1)) ]'
check "the same into ~/.claude, except the person's own audio ($n_claude of $((valid - 2)))" '[ "$n_claude" -eq $((valid - 2)) ]'
check "the skill whose package is absent is not linked" '[ ! -e "$HOME/.agents/skills/zz-absent" ] && [ ! -e "$HOME/.claude/skills/zz-absent" ]'
check "and the helper says none of its packages are installed" 'grep -q "zz-absent" <<<"$out"'
remaining=$(tr ' ' '\n' <<<"$packages" | grep -vx zz-single-package | xargs)
SPARKY_STEREO_PACKAGES="$remaining" "$HELPER" link >/dev/null
check "a package that has gone away removes the stale link" '[ ! -e "$HOME/.agents/skills/zz-single" ] && [ ! -e "$HOME/.claude/skills/zz-single" ] && [ -e "$HOME/.agents/skills/zz-alternative" ] && [ -e "$HOME/.claude/skills/zz-alternative" ]'
env SPARKY_STEREO_PACKAGES="$packages" "$HELPER" --first-login >/dev/null
check "login relinks the same still-installed packages" '[ -L "$HOME/.agents/skills/zz-single" ] && [ -L "$HOME/.claude/skills/zz-single" ]'
remaining=$(tr ' ' '\n' <<<"$remaining" | grep -vx zz-alternative-present)
if [ -z "$remaining" ]; then remaining='zz-none-package'; fi
SPARKY_STEREO_PACKAGES="$remaining" "$HELPER" link >/dev/null
check "when every alternative has gone away the stale link goes too" '[ ! -e "$HOME/.agents/skills/zz-alternative" ] && [ ! -e "$HOME/.claude/skills/zz-alternative" ]'
check "the person's own ~/.claude/skills/audio is untouched" '[ ! -L "$HOME/.claude/skills/audio" ] && grep -qx "my own skill" "$HOME/.claude/skills/audio/SKILL.md"'
check "every link reads its SKILL.md" '! for l in "$HOME"/.agents/skills/* "$HOME"/.claude/skills/*; do [ -r "$l/SKILL.md" ] || echo missing; done | grep -q missing'
check "Cline is not linked when it is not installed" '[ ! -e "$HOME/.cline" ]'
check "status says Codex's and Claude Code's folders are found, in 20 runs of 20" 'n=0; for i in $(seq 20); do out=$("$HELPER" status 2>&1); grep -qE "^agents .* found " <<<"$out" && grep -qE "^claude .* found " <<<"$out" && n=$((n + 1)); done; [ "$n" -eq 20 ]'
check "the state names the folders linked" 'grep -qx "LINKED=agents claude" "$XDG_CONFIG_HOME/sparky-stereo-skills/state"'

# A skill without a valid header is never linked; an upgrade adds one skill and removes another
first=$(find "$F" -mindepth 1 -maxdepth 1 -type d -printf "%f\n" | sort | head -n 1)
mkdir "$F/zz-broken"; printf -- '--- name: zz-broken description: its header on one line ---\n\n# Broken\n' >"$F/zz-broken/SKILL.md"
mkdir "$F/zz-new"; printf -- '---\nname: zz-new\ndescription: A skill added by an upgrade.\n---\n\n# New\n' >"$F/zz-new/SKILL.md"
rm -rf "${F:?}/$first"
out=$("$HELPER" --first-login 2>&1); echo "$out" | sed 's/^/     /'
check "after the upgrade, the new skill is linked at login" '[ -L "$HOME/.agents/skills/zz-new" ] && [ -L "$HOME/.claude/skills/zz-new" ]'
check "after the upgrade, the removed skill's links are gone ($first)" '[ ! -e "$HOME/.agents/skills/$first" ] && [ ! -L "$HOME/.agents/skills/$first" ]'
check "a skill whose header is one line is not linked" '[ ! -e "$HOME/.agents/skills/zz-broken" ]'
out=$("$HELPER" link 2>&1)
check "and the helper says why it skipped it" 'grep -q "zz-broken" <<<"$out"'

check "list gives each skill with its description" 'out=$("$HELPER" list 2>/dev/null); grep -q "^zz-new: A skill added by an upgrade.$" <<<"$out"'
"$HELPER" export "$T/skills.zip" >/dev/null
zipn=$(python3 -c 'import sys, zipfile; print(sum(1 for n in zipfile.ZipFile(sys.argv[1]).namelist() if n.count("/") == 1 and n.endswith("/SKILL.md")))' "$T/skills.zip")
check "the Open WebUI archive holds one folder with a SKILL.md per valid skill ($zipn)" '[ "$zipn" -eq "$valid" ]'

mkdir -p "$T/project"
"$HELPER" --project "$T/project" link >/dev/null
check "--project links into the project's .agents/skills and .claude/skills" '[ -L "$T/project/.agents/skills/zz-new" ] && [ -L "$T/project/.claude/skills/zz-new" ]'
check "--project leaves the state of the home alone" 'grep -qx "LINKED=agents claude" "$XDG_CONFIG_HOME/sparky-stereo-skills/state"'

"$HELPER" unlink claude >/dev/null
check "unlink claude removes only our links there" '[ -z "$(find "$HOME/.claude/skills" -maxdepth 1 -type l)" ] && [ -d "$HOME/.claude/skills/audio" ]'
check "and keeps the other folder linked" '[ -L "$HOME/.agents/skills/zz-new" ]'
check "and the state forgets claude" 'grep -qx "LINKED=agents" "$XDG_CONFIG_HOME/sparky-stereo-skills/state"'
"$HELPER" unlink >/dev/null
check "unlink with no name removes every link of ours" '[ -z "$(find "$HOME" -type l)" ]'
check "the person's own skill is still there" '[ -f "$HOME/.claude/skills/audio/SKILL.md" ]'

# The package gate with dpkg's own database (no SPARKY_STEREO_PACKAGES): dpkg is installed on every system
mkdir "$F/zz-dpkg" "$F/zz-dpkg-absent"
printf -- '---\nname: zz-dpkg\ndescription: A skill gated by dpkg itself.\n  requires-packages: zz-absent-package | dpkg\n---\n\n# Dpkg\n' >"$F/zz-dpkg/SKILL.md"
printf -- '---\nname: zz-dpkg-absent\ndescription: A skill gated by a package that does not exist.\n  requires-packages: zz-absent-package\n---\n\n# Absent\n' >"$F/zz-dpkg-absent/SKILL.md"
env -u SPARKY_STEREO_PACKAGES "$HELPER" link >/dev/null 2>&1
check "with dpkg's database, a skill whose package is installed is linked" '[ -L "$HOME/.agents/skills/zz-dpkg" ] && [ -L "$HOME/.claude/skills/zz-dpkg" ]'
check "with dpkg's database, a skill whose package is absent is not linked" '[ ! -e "$HOME/.agents/skills/zz-dpkg-absent" ] && [ ! -e "$HOME/.claude/skills/zz-dpkg-absent" ]'
"$HELPER" unlink >/dev/null
# dpkg's states, from a database of our own (DPKG_ADMINDIR): one package installed for two architectures, one held,
# one removed with its configuration kept
mkdir -p "$T/dpkg" "$F/zz-multi" "$F/zz-held" "$F/zz-config"
for arch in amd64 i386; do
	printf 'Package: zz-multi\nStatus: install ok installed\nArchitecture: %s\nMulti-Arch: same\nVersion: 1\nDescription: test\n\n' "$arch"
done >"$T/dpkg/status"
printf 'Package: zz-held\nStatus: hold ok installed\nArchitecture: all\nVersion: 1\nDescription: test\n\n' >>"$T/dpkg/status"
printf 'Package: zz-config-only\nStatus: deinstall ok config-files\nArchitecture: all\nVersion: 1\nDescription: test\n\n' >>"$T/dpkg/status"
for s in zz-multi zz-held; do
	printf -- '---\nname: %s\ndescription: A skill gated by a package in a test database.\n  requires-packages: %s\n---\n\n# Test\n' "$s" "$s" >"$F/$s/SKILL.md"
done
printf -- '---\nname: zz-config\ndescription: A skill gated by a removed package.\n  requires-packages: zz-config-only\n---\n\n# Test\n' >"$F/zz-config/SKILL.md"
env -u SPARKY_STEREO_PACKAGES DPKG_ADMINDIR="$T/dpkg" "$HELPER" link >/dev/null 2>&1
check "a package installed for two architectures opens its gate" '[ -L "$HOME/.agents/skills/zz-multi" ]'
check "a held package opens its gate" '[ -L "$HOME/.agents/skills/zz-held" ]'
check "a package removed with its configuration kept does not" '[ ! -e "$HOME/.agents/skills/zz-config" ]'
"$HELPER" unlink >/dev/null

# A second skill set (queue row 808): another package names its folder in paths.d; at login it is linked with nothing asked
# into the folders of the partner programs found, the person's own skill of a name wins in every folder, a skill the
# person's Claude account synced keeps its name in ~/.claude/skills, unlink --source keeps it away, a removed set's links go
A=$T/second
mkdir -p "$A/zz-a" "$A/zz-b" "$A/zz-mine" "$A/zz-new" "$A/zz-bad"
for s in zz-a zz-b zz-mine zz-new; do printf -- '---\nname: %s\ndescription: A skill of a second set.\n---\n\n# Second\n' "$s" >"$A/$s/SKILL.md"; done
printf -- '---\nname: zz-other\ndescription: Its name is not its folder.\n---\n' >"$A/zz-bad/SKILL.md"
printf '# a second set\nuser %s\n' "$A" >"$AGENT_SKILLS_PATHS/zz-second.conf"
rm -f "$XDG_CONFIG_HOME/sparky-stereo-skills/state"
mkdir -p "$HOME/.agents/skills/zz-mine" "$HOME/.claude/skills/synced/ZZ-B"
echo 'my own zz-mine' >"$HOME/.agents/skills/zz-mine/SKILL.md"
printf -- '---\nname: zz-b\ndescription: the account copy\n---\n' >"$HOME/.claude/skills/synced/ZZ-B/SKILL.md"
"$HELPER" --first-login >/dev/null 2>&1
check "login links a second set into the folders of the programs found, nothing asked" '[ -L "$HOME/.agents/skills/zz-a" ] && [ -L "$HOME/.claude/skills/zz-a" ] && [ -L "$HOME/.agents/skills/zz-new" ]'
check "login links no edition skill without the person's yes" '[ ! -e "$HOME/.agents/skills/zz-dpkg" ] && [ -z "$(find "$HOME/.agents/skills" -maxdepth 1 -lname "$F/*")" ]'
check "the person's own zz-mine in ~/.agents/skills keeps the name in every folder" '[ ! -L "$HOME/.agents/skills/zz-mine" ] && [ ! -e "$HOME/.claude/skills/zz-mine" ] && grep -qx "my own zz-mine" "$HOME/.agents/skills/zz-mine/SKILL.md"'
check "a skill the Claude account synced (ZZ-B) keeps its name in Claude Code's folder" '[ ! -e "$HOME/.claude/skills/zz-b" ] && [ -L "$HOME/.agents/skills/zz-b" ]'
check "a skill whose name is not its folder is not linked" '[ ! -e "$HOME/.agents/skills/zz-bad" ]'
out=$("$HELPER" status 2>&1)
check "status names the set, its folders and why zz-mine and zz-b are left out" 'grep -q "Skill set zz-second: 4 skills" <<<"$out" && grep -q "zz-mine: your own copy in ~/.agents/skills wins" <<<"$out" && grep -q "zz-b: your Claude account" <<<"$out" && grep -q "linked in ~/.claude/skills: 2" <<<"$out"'
check "sources --json is one JSON object with both sets" '"$HELPER" sources --json | python3 -c "import json, sys; d = json.load(sys.stdin); n = [s[\"name\"] for s in d[\"sets\"]]; sys.exit(n != [\"sparky-stereo-skills\", \"zz-second\"])"'
mkdir "$F/zz-a"; printf -- '---\nname: zz-a\ndescription: The edition has one of this name too.\n---\n' >"$F/zz-a/SKILL.md"
out=$("$HELPER" link 2>&1)
check "a name in both sets: the edition's comes first and the second is said" '[ "$(readlink "$HOME/.agents/skills/zz-a")" = "$F/zz-a" ] && grep -q "zz-a: already linked from sparky-stereo-skills" <<<"$out"'
rm -rf "${F:?}/zz-a"
"$HELPER" unlink --source zz-second >/dev/null
check "unlink --source removes only that set's links" '[ ! -e "$HOME/.agents/skills/zz-b" ] && [ -n "$(find "$HOME/.agents/skills" -maxdepth 1 -lname "$F/*")" ]'
"$HELPER" --first-login >/dev/null 2>&1
check "and the set stays away at the next login" '[ -z "$(find "$HOME" -lname "$A/*")" ] && grep -q "^OFF=zz-second$" "$XDG_CONFIG_HOME/sparky-stereo-skills/state"'
"$HELPER" link --source zz-second >/dev/null 2>&1
check "link --source brings it back" '[ -L "$HOME/.agents/skills/zz-b" ] && ! grep -q "^OFF=zz-second$" "$XDG_CONFIG_HOME/sparky-stereo-skills/state"'
"$HELPER" unlink --source zz-second claude >/dev/null
"$HELPER" --first-login >/dev/null 2>&1
check "a folder unlinked for one set stays without it at login, the others keep it" '[ -z "$(find "$HOME/.claude/skills" -lname "$A/*")" ] && [ -L "$HOME/.agents/skills/zz-a" ]'
check "an unknown set is refused" '! "$HELPER" link --source zz-nothing >/dev/null 2>&1'
printf 'user relative/path\n' >"$AGENT_SKILLS_PATHS/zz-broken.conf"
out=$("$HELPER" status 2>&1)
check "a paths.d line that is not a kind and an absolute path is said and ignored" 'grep -q "zz-broken.conf" <<<"$out" && ! grep -q "Skill set zz-broken" <<<"$out"'
rm -f "$AGENT_SKILLS_PATHS/zz-broken.conf" "$AGENT_SKILLS_PATHS/zz-second.conf"
"$HELPER" --first-login >/dev/null 2>&1
check "when the package that named the set is removed, its links go at the next login" '[ -z "$(find "$HOME" -lname "$A/*")" ]'
check "and the person's own skills are untouched" '[ -f "$HOME/.agents/skills/zz-mine/SKILL.md" ] && [ -f "$HOME/.claude/skills/synced/ZZ-B/SKILL.md" ] && [ -f "$HOME/.claude/skills/audio/SKILL.md" ]'
"$HELPER" unlink >/dev/null
rm -rf "${HOME:?}/.agents/skills/zz-mine" "${HOME:?}/.claude/skills/synced"

check "Polish for pl_PL" 'says LANG=pl_PL.UTF-8 "Dowiązane:"'
check "French for fr_CA (the bare language)" 'says LANG=fr_CA.UTF-8 "compétences liées sur"'
check "Brazilian Portuguese for pt_BR" 'says LANG=pt_BR.UTF-8 "habilidades vinculadas"'
check "German for de_AT" 'says LANG=de_AT.UTF-8 "Skills verknüpft"'
check "Japanese for ja_JP" 'says LANG=ja_JP.UTF-8 "リンク済み"'
check "Korean for ko_KR" 'says LANG=ko_KR.UTF-8 "링크됨"'
check "Simplified Chinese for zh_CN" 'says LANG=zh_CN.UTF-8 "已链接"'
check "Traditional Chinese for zh_TW" 'says LANG=zh_TW.UTF-8 "已連結"'
check "English for zh_HK (Chinese keeps its territory)" 'says LANG=zh_HK.UTF-8 "skills linked"'
check "LC_ALL wins over LANG" 'out=$(LANG=pl_PL.UTF-8 LC_ALL=fr_FR.UTF-8 "$HELPER" status 2>/dev/null); grep -q "compétences liées sur" <<<"$out"'
check "an unknown folder name is refused" '! "$HELPER" link nowhere 2>/dev/null'

# find: a symptom in the person's words, answered offline from the installed reference tree
REF=$(dirname "$SYSTEM")
check "find ranks the skill for a symptom first, with the context command to run next" 'out=$(SPARKY_STEREO_REFERENCE=$REF "$HELPER" find --limit 1 an apt pin that ignores i386 2>&1); grep -q "^1\. edition-packaging " <<<"$out" && grep -q "Next: sparky-stereo-skills context edition-packaging" <<<"$out" && ! grep -q "^2\. " <<<"$out"'
check "find without words is refused" '! SPARKY_STEREO_REFERENCE=$REF "$HELPER" find >/dev/null 2>&1'
check "the help names find in all ten languages" '(for l in en_US pl_PL pt_BR fr_FR de_DE es_ES ja_JP ko_KR zh_CN zh_TW; do out=$(LANG=$l.UTF-8 "$HELPER" --help); grep -q "^  find \[--limit N\] " <<<"$out" || exit 1; done)'
# reviewed wording (ORDER 447): the same approval setting has one word inside a language, and a Japanese help line that reads
STRINGS=${SPARKY_STEREO_SKILLS_STRINGS:-/usr/share/sparky/sparky-stereo-skills}
# shellcheck disable=SC2329 # called through check's eval
word_in() { local code=$1 word=$2 a b; a=$(. "$STRINGS/$code"; printf '%s' "$LOCAL30"); b=$(. "$STRINGS/$code"; printf '%s' "$LOCAL32"); grep -q -- "$word" <<<"$a" && grep -q -- "$word" <<<"$b"; }
check "Polish says zatwierdzenie (any case ending) in both approval labels (LOCAL30 and LOCAL32)" 'word_in pl zatwierdzeni'
check "Polish no longer says zgoda for the approval" '! (. "$STRINGS/pl"; grep -q zgod <<<"$LOCAL30")'
check "French says approbation in both approval labels (LOCAL30 and LOCAL32)" 'word_in fr approbation'
check "French no longer says accord for the approval" '! (. "$STRINGS/fr"; grep -q accord <<<"$LOCAL30")'
check "Japanese help line: the registration is made and cancelled with its own verbs" 'out=$(LANG=ja_JP.UTF-8 "$HELPER" --help); grep -q "サーバーをアシスタントに登録したり、登録を解除したり、状態を表示したり、コマンドを誰が承認するかを選んだりします" <<<"$out" && ! grep -q "登録・削除" <<<"$out"'
exit $fail
