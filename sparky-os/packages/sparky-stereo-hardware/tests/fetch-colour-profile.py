#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/09
# Copyright 2026 under the GNU GPL3 License
"""The MacBookPro9,2 panel's record and its fetch program (0.1.55).

1. The record share/display-profiles/macbookpro9-2.json parses by Stereo KWin's rules (+stereo3d76,
   src/utils/displayprofilerecords.cpp): version 1; a record has only the keys id, match, icc and offer; a match only
   eisa_id, product_code, monitor_name, serial, edid_hash, dmi_product_name and internal, at least one of the first
   five; an icc or an offer command. And it names exactly the two panels (APP 9CC3, 9CC5), a built-in connector and the
   product MacBookPro9,2, with the program payload.sh installs as its command.
2. The program's strings exist in the ten languages with English's %s count and no other directive, and the steps name
   the buttons as the buttons are named.
3. The program on fixtures, with no display (its sentences printed): each refusal with its reason and nothing changed,
   the profile set and said, removed and said, the review's address said when no browser opens, the person's language.
   Doubles: id, kscreen-doctor (its -o output and its settings kept in a folder), xdg-open, xdg-user-dir. The profile
   file is never Notebookcheck's: a made header, and the set path runs a copy of the program that names that header's
   hash. Run it anywhere python3, bash and coreutils are; nothing outside a temporary folder is read or written.
"""
import hashlib
import json
import os
import pathlib
import re
import subprocess
import tempfile

recipe = pathlib.Path(__file__).resolve().parent.parent
program = recipe / 'bin/sparky-stereo-fetch-colour-profile'
LANGS = ['en', 'pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW']
PUBLISHED = '9611d2c61ea5a1afeb1a3fce7433939661f114cab38ec38b32444b624ec24039'
REVIEW = 'https://www.notebookcheck.net/Review-Apple-MacBook-Pro-13-2-5-GHz-Mid-2012-Notebook.79640.0.html'
failures = 0


def check(condition, what):
    global failures
    print(('PASS ' if condition else 'FAIL ') + what)
    if not condition:
        failures += 1


# 1. The record, by KWin's rules
record_file = recipe / 'share/display-profiles/macbookpro9-2.json'
document = json.loads(record_file.read_text())
check(document.get('version') == 1 and isinstance(document.get('displays'), list), 'record: version 1 with a displays list')
EDID_KEYS = {'eisa_id', 'product_code', 'monitor_name', 'serial', 'edid_hash'}
MATCH_KEYS = EDID_KEYS | {'dmi_product_name', 'internal'}
codes = []
for record in document['displays']:
    rid = record.get('id', '?')
    check(set(record) <= {'id', 'match', 'icc', 'offer'}, f'record {rid}: only the keys KWin reads')
    match = record.get('match', {})
    check(set(match) <= MATCH_KEYS and bool(set(match) & EDID_KEYS), f'record {rid}: match keys known, one names the screen')
    check(match.get('eisa_id') == 'APP' and isinstance(match.get('product_code'), int), f'record {rid}: maker APP and a numeric product code')
    check(match.get('internal') is True and match.get('dmi_product_name') == ['MacBookPro9,2'], f'record {rid}: built-in connector of a MacBookPro9,2 only')
    command = record.get('offer', {}).get('command', [])
    check('icc' not in record and command == ['/usr/bin/sparky-stereo-fetch-colour-profile'], f'record {rid}: an offer of the program, no profile file')
    codes.append(match.get('product_code'))
check(sorted(codes) == [0x9CC3, 0x9CC5], 'record: the panels LP133WX3-TLA3 (9CC3) and -TLA4 (9CC5), no other')
payload = (recipe / 'payload.sh').read_text()
check('"$HERE/bin/sparky-stereo-fetch-colour-profile" "$D/usr/bin/sparky-stereo-fetch-colour-profile"' in payload,
      'payload: the program is installed where the record names it')
check('"$D/usr/share/sparky-stereo-hardware/display-profiles/' in payload,
      'payload: the record goes to a data folder KWin searches (sparky-stereo-hardware/display-profiles)')


# 2. The strings
def strings(language):
    text = (recipe / 'lang' / language).read_text(encoding='utf-8')
    return dict(re.findall(r'^(LOCAL\d+)="((?:[^"\\]|\\.)*)"$', text, re.M))


used = sorted(set(re.findall(r'\$LOCAL(\d+)', program.read_text())), key=int)
english = strings('en')
for language in LANGS:
    table = strings(language)
    bad = []
    for number in used:
        key = 'LOCAL' + number
        value = table.get(key)
        if value is None:
            bad.append(key + ' missing')
            continue
        if value.count('%s') != english[key].count('%s') or value.count('%') != value.count('%s'):
            bad.append(key + ' directives')
        if language != 'en' and int(number) >= 220 and value == english[key]:
            bad.append(key + ' is the English text')
    for button in ('LOCAL225', 'LOCAL226'):
        if table.get(button, '\0') not in table.get('LOCAL223', ''):
            bad.append('LOCAL223 does not name ' + button)
    if 'Download ICC File (X-Rite i1Display 2)' not in table.get('LOCAL223', ''):
        bad.append("LOCAL223 does not quote the review's link")
    check(not bad, f'strings {language}: the program\'s {len(used)} strings' + (': ' + ', '.join(bad) if bad else ''))


# 3. The program on fixtures
def edid(maker='APP', product=0x9CC3):
    base = bytearray(128)
    base[0:8] = b'\x00\xff\xff\xff\xff\xff\xff\x00'
    m = ((ord(maker[0]) - 64) << 10) | ((ord(maker[1]) - 64) << 5) | (ord(maker[2]) - 64)
    base[8:10] = m.to_bytes(2, 'big')
    base[10:12] = product.to_bytes(2, 'little')
    base[18:20] = b'\x01\x04'
    base[127] = (-sum(base[:127])) % 256
    return bytes(base)


def icc_header(tail=b''):
    head = bytearray(128)
    head[0:4] = (128 + len(tail)).to_bytes(4, 'big')
    head[12:16] = b'mntr'
    head[16:20] = b'RGB '
    head[20:24] = b'XYZ '
    head[36:40] = b'acsp'
    return bytes(head) + tail


DOCTOR = r'''#!/bin/bash
# kscreen-doctor's double: -o prints the outputs from $KSD/outputs and each output's settings; a setting is kept
state=$KSD
echo "$*" >> "$state/calls"
# no desktop session: kscreen-doctor's own answer (Qt finds no platform and aborts, 134), measured in a container
if [[ -e $state/nosession ]]; then
	printf '%s\n' 'qt.qpa.xcb: could not connect to display ' \
		'This application failed to start because no Qt platform plugin could be initialized. Reinstalling the application may fix this problem.' \
		'' 'Aborted' >&2
	exit 134
fi
# no answer, or the tool's sentence when it cannot read the screens; "after" a setting: from the second reading on
if [[ -e $state/hang || ( -e $state/hangafter && $(grep -c '^-o' "$state/calls") -gt 1 && $1 == -o ) ]]; then exec sleep 60; fi
if [[ -e $state/unread ]]; then
	printf '%s\n' 'kscreen: Invalid key in Output map:  "someKey"' 'Could not read the screen configuration: refused' >&2
	exit 1
fi
if [[ ${1:-} == -o ]]; then
	while read -r id name; do
		printf 'Output: %s %s enabled connected priority 1 Panel\n' "$id" "$name"
		printf '\tHDR ICC profile: none\n'
		[[ -f $state/$name.icc && ! -e $state/hide ]] && printf '\tICC profile: %s\n' "$(cat "$state/$name.icc")"
		printf '\tColor profile source: %s\n' "$(cat "$state/$name.source" 2>/dev/null || echo sRGB)"
	done < "$state/outputs"
	exit 0
fi
[[ -e $state/refuse ]] && { echo 'Wrong input: refused by the double' >&2; exit 1; }
for arg; do
	case $arg in
		output.*.iccprofile.*) rest=${arg#output.}; name=${rest%%.*}; printf '%s' "${rest#*.iccprofile.}" > "$state/$name.icc" ;;
		output.*.colorProfileSource.*) rest=${arg#output.}; name=${rest%%.*}; printf '%s' "${rest##*.}" > "$state/$name.source" ;;
	esac
done
'''


def run(args, *, model='MacBookPro9,2', outputs='1 eDP-1', panel=('APP', 0x9CC3), uid=1000, lang='en_US.UTF-8',
        locale_file=None, program_path=None, setup=None, browser=True, edid_readable=True, yad=None):
    with tempfile.TemporaryDirectory() as work:
        w = pathlib.Path(work)
        sysfs, bindir, ksd, home = w / 'sys', w / 'bin', w / 'ksd', w / 'home'
        for d in (sysfs / 'class/dmi/id', bindir, ksd, home / 'Downloads'):
            d.mkdir(parents=True)
        if model is not None:
            (sysfs / 'class/dmi/id/product_name').write_text(model + '\n')
        (ksd / 'outputs').write_text(outputs + '\n')
        for line in outputs.splitlines():
            name = line.split()[1]
            if name.startswith(('eDP', 'LVDS')) and edid_readable:
                connector = sysfs / f'class/drm/card0-{name}'
                connector.mkdir(parents=True)
                (connector / 'edid').write_bytes(edid(*panel))
        doubles = {
            'kscreen-doctor': DOCTOR,
            # the program's time limit, its seconds cut to one
            'timeout': '#!/bin/bash\n[[ "$1 $2 $3" == "-k 2 20" ]] || exit 99\nexec /usr/bin/timeout -k 1 1 "${@:4}"\n',
            'id': f'#!/bin/sh\n[ "$1" = -u ] && echo {uid}\n',
            'xdg-open': '#!/bin/sh\necho "$@" >> "$KSD/opened"\n' + ('exit 0\n' if browser else 'exit 3\n'),
            'xdg-user-dir': '#!/bin/sh\necho "$HOME/Downloads"\n',
        }
        if yad is not None:
            # yad's double: its arguments kept, each ended by \x1f, and the exit code given (a button's number, 252 for
            # a closed window, 1 when GTK cannot open the display)
            doubles['yad'] = '#!/bin/bash\nprintf "%%s\\x1f" "$@" >> "$KSD/yad"\nexit %d\n' % yad
        for name, body in doubles.items():
            (bindir / name).write_text(body)
            (bindir / name).chmod(0o755)
        env = {'PATH': f'{bindir}:/usr/bin:/bin', 'HOME': str(home), 'KSD': str(ksd), 'LANG': lang,
               'SPARKY_STEREO_SYSFS': str(sysfs), 'SPARKY_STEREO_HARDWARE_SHARE': str(recipe / 'lang')}
        if yad is not None:
            env['WAYLAND_DISPLAY'] = 'wayland-test'
        if locale_file is not None:
            (w / 'locale').write_text(locale_file)
            env['LOCALE_FILE'] = str(w / 'locale')
        if setup:
            setup(w, home, ksd)
        argv = ['bash', str(program_path(w) if program_path else program)] + [a.replace('@W', str(w)) for a in args]
        result = subprocess.run(argv, env=env, capture_output=True, text=True, timeout=60)
        calls = (ksd / 'calls').read_text() if (ksd / 'calls').exists() else ''
        icc_dir = home / '.local/share/icc'
        kept = sorted(p.name for p in icc_dir.iterdir()) if icc_dir.exists() else []
        opened = (ksd / 'opened').read_text() if (ksd / 'opened').exists() else ''
        if yad is not None:
            opened = (ksd / 'yad').read_text() if (ksd / 'yad').exists() else ''
        return result, calls, kept, opened


def say(language, number, *args):
    value = strings(language)['LOCAL%d' % number]
    for a in args:
        value = value.replace('%s', a, 1)
    return value


def no_set(calls):
    return 'iccprofile' not in calls and 'colorProfileSource' not in calls


def save(name, data):
    def setup(w, home, ksd):
        (home / 'Downloads' / name).write_bytes(data)
        (w / 'given').write_bytes(data)
    return setup


html = b'<!DOCTYPE html><html><head><title>Notebookcheck</title></head><body>' + b'x' * 200 + b'</body></html>'
other_profile = icc_header(b'another unit')

r, calls, kept, _ = run(['install', '@W/given'], uid=0, setup=save('Monitor_21.07.2012_1.icc', other_profile))
check(r.returncode == 1 and say('en', 242) in r.stderr and calls == '' and kept == [], 'refused as root, nothing asked or written')

r, calls, kept, _ = run(['install', '@W/given'], model='iMac14,1', setup=save('Monitor_21.07.2012_1.icc', other_profile))
check(r.returncode == 1 and say('en', 232, 'iMac14,1') in r.stderr and no_set(calls) and kept == [], 'refused on another model (iMac14,1), said with its name')

r, calls, kept, _ = run(['install', '@W/given'], model=None, setup=save('Monitor_21.07.2012_1.icc', other_profile))
check(r.returncode == 1 and 'class/dmi/id/product_name' in r.stderr and no_set(calls), 'refused when the model cannot be read, with the file named')

r, calls, kept, _ = run([], outputs='1 HDMI-A-1')
check(r.returncode == 1 and say('en', 234) in r.stderr and no_set(calls), 'refused with no built-in screen (only HDMI-A-1)')

r, calls, kept, _ = run([], panel=('APP', 0x9C9F))
check(r.returncode == 1 and say('en', 235, 'eDP-1', 'APP 9C9F') in r.stderr and no_set(calls), 'refused for another panel of the model (APP 9C9F)')

r, calls, kept, _ = run([], edid_readable=False)
check(r.returncode == 1 and 'The EDID of the built-in screen eDP-1 could not be read' in r.stderr and no_set(calls), 'refused when the panel EDID cannot be read')

r, calls, kept, _ = run(['install', '@W/given'], panel=('APP', 0x9CC5), outputs='1 LVDS-1', setup=save('Monitor_21.07.2012_1.icc', html))
check(r.returncode == 1 and 'is not a colour profile' in r.stderr and no_set(calls) and kept == [],
      'a web page saved in place of the file: not a colour profile (TLA4 panel on LVDS-1)')

r, calls, kept, _ = run(['install', '@W/given'], setup=save('Monitor_21.07.2012_1.icc', other_profile))
got = hashlib.sha256(other_profile).hexdigest()
check(r.returncode == 1 and got in r.stderr and PUBLISHED in r.stderr and 'is not the profile Notebookcheck publishes' in r.stderr
      and no_set(calls) and kept == [], 'another colour profile: refused by its SHA-256, both sums said')

r, calls, kept, _ = run(['install', '@W/missing.icc'])
check(r.returncode == 1 and 'cannot be read, or it is not a file' in r.stderr and no_set(calls), 'a file that is not there: said')

r, calls, kept, _ = run(['install'])
check(r.returncode == 1 and 'No saved Monitor_21.07.2012_1.icc was found in' in r.stderr and no_set(calls), 'nothing saved in Downloads: said what to save')

# the set path: a copy of the program that names the made header's hash (the published file is never in a test)
made = icc_header(b'made for the test')


def patched(w):
    copy = w / 'program'
    copy.write_text(program.read_text().replace(PUBLISHED, hashlib.sha256(made).hexdigest()))
    return copy


target = '/home/.local/share/icc/MacBookPro9-2-Notebookcheck-LP133WX3-TLA4-2012-07-21.icc'
r, calls, kept, _ = run(['install'], program_path=patched, setup=save('Monitor_21.07.2012_1.icc', made))
check(r.returncode == 0 and 'eDP-1 now uses the colour profile' in r.stdout and say('en', 237) in r.stdout
      and 'output.eDP-1.colorProfileSource.ICC' in calls and target.split('/home')[1] in calls
      and kept == ['MacBookPro9-2-Notebookcheck-LP133WX3-TLA4-2012-07-21.icc'],
      'the saved file from Downloads: copied, set as ICC on eDP-1, said with how to go back')

r, calls, kept, _ = run(['install', '@W/given'], program_path=patched, setup=save('x.icc', made), lang='pt_BR.UTF-8')
check(r.returncode == 0 and 'eDP-1 agora usa o perfil de cor' in r.stdout, "the session's language (pt_BR) is spoken")

r, calls, kept, _ = run(['install', '@W/given'], program_path=patched, setup=save('x.icc', made), lang='C',
                        locale_file='LANG="de_DE.UTF-8"\n')
check(r.returncode == 0 and 'eDP-1 verwendet jetzt das Farbprofil' in r.stdout, "with LANG=C the system's language (de) from the locale file")


def refusing(w, home, ksd):
    save('x.icc', made)(w, home, ksd)
    (ksd / 'refuse').write_text('')


r, calls, kept, _ = run(['install', '@W/given'], program_path=patched, setup=refusing)
check(r.returncode == 1 and 'did not take the profile' in r.stderr and 'refused by the double' in r.stderr, "Display Configuration's refusal said with its answer")


def hidden(w, home, ksd):
    save('x.icc', made)(w, home, ksd)
    (ksd / 'hide').write_text('')


r, calls, kept, _ = run(['install', '@W/given'], program_path=patched, setup=hidden)
check(r.returncode == 1 and 'does not show it in use on eDP-1' in r.stderr and 'now uses' not in r.stdout,
      'a setting Display Configuration does not show is not said to be in use')


def installed(w, home, ksd):
    icc = home / '.local/share/icc'
    icc.mkdir(parents=True)
    (icc / 'MacBookPro9-2-Notebookcheck-LP133WX3-TLA4-2012-07-21.icc').write_bytes(made)
    (ksd / 'eDP-1.source').write_text('ICC')


r, calls, kept, _ = run(['remove'], setup=installed)
check(r.returncode == 0 and 'eDP-1 is back on the standard sRGB colours' in r.stdout and 'output.eDP-1.colorProfileSource.sRGB' in calls
      and kept == [], 'remove: back on sRGB and the file removed, said')

def no_session(w, home, ksd):
    installed(w, home, ksd)
    (ksd / 'nosession').write_text('')


def no_session_saved(w, home, ksd):
    (ksd / 'nosession').write_text('')
    save('Monitor_21.07.2012_1.icc', made)(w, home, ksd)


r, calls, kept, _ = run(['install', '@W/given'], setup=no_session_saved, program_path=patched)
check(r.returncode == 1 and say('en', 247, '').split(' Its answer:')[0] in r.stderr and 'Aborted' in r.stderr
      and say('en', 234) not in r.stderr and no_set(calls) and kept == [],
      'install with no desktop session (kscreen-doctor aborts): said as that, with its answer, never as "no built-in screen"; nothing set')

r, calls, kept, _ = run(['remove'], setup=no_session)
check(r.returncode == 1 and 'Aborted' in r.stderr and 'sRGB' not in calls
      and kept == ['MacBookPro9-2-Notebookcheck-LP133WX3-TLA4-2012-07-21.icc'],
      'remove with no desktop session: refused with the answer, the file KWin may use is kept')

NO_ANSWER = 'kscreen-doctor did not answer within 20 seconds'
for state, sentence in (('hang', NO_ANSWER), ('unread', 'Could not read the screen configuration: refused')):
    def setup(w, home, ksd):
        installed(w, home, ksd)
        (ksd / state).write_text('')
        (w / 'given').write_bytes(made)
    for args in (['install', '@W/given'], ['remove']):
        r, calls, kept, _ = run(args, setup=setup, program_path=patched)
        check(r.returncode == 1 and sentence in r.stderr and no_set(calls)
              and kept == ['MacBookPro9-2-Notebookcheck-LP133WX3-TLA4-2012-07-21.icc'],
              '%s, kscreen-doctor %s: ended with the sentence, nothing set' % (args[0], 'does not answer' if state == 'hang' else 'cannot read the screens'))


def hang_after(w, home, ksd):
    (ksd / 'hangafter').write_text('')
    (w / 'given').write_bytes(made)


r, calls, kept, _ = run(['install', '@W/given'], setup=hang_after, program_path=patched)
check(r.returncode == 1 and say('en', 239).split('%s')[0] in r.stderr and NO_ANSWER in r.stderr,
      'install, kscreen-doctor does not answer after the setting: the profile is said as set and not seen, with the sentence')

r, calls, kept, opened = run(['open'], browser=False)
check(r.returncode == 0 and say('en', 227) in r.stderr and REVIEW in r.stderr and REVIEW in opened,
      'no browser opens: the address is said')

r, calls, kept, _ = run([])
check(r.returncode == 0 and 'eDP-1, the built-in screen of this MacBook Pro' in r.stdout and REVIEW in r.stdout and no_set(calls),
      'no display: the explanation and the address printed, nothing set')

r, calls, kept, windows = run([], yad=4)
first = windows.split('\x1f')
check(r.returncode == 0 and windows.count('--title=') == 1 and '--button=%s:2' % say('en', 225) in first and '--button=%s:0' % say('en', 226) in first
      and '--button=%s:4' % say('en', 2) in first and any('eDP-1, the built-in screen of this MacBook Pro' in a for a in first) and no_set(calls),
      'with a display: one window with Open the review, Use the saved file and Cancel; Cancel ends it, nothing set')

r, calls, kept, windows = run([], yad=1)
check(r.returncode == 1 and 'eDP-1, the built-in screen of this MacBook Pro' in r.stderr and REVIEW in r.stderr and no_set(calls),
      'a window that cannot open (yad exits 1) is not taken for Cancel: the text and the address said, exit 1')

print('%d failing' % failures)
raise SystemExit(1 if failures else 0)
