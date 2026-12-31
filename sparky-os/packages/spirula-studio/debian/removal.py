#!/usr/bin/python3
# Copyright 2026 Daniel Ramos (Capitain Jack), GPL-3.0-or-later.
"""The removal script of the program and of each model package. apt removes every package of a command before it purges the first one, so the
installer's helper can be gone when the script runs (Debian Policy, Maintainer Scripts and dependencies: a postrm skips what needs a missing dependency)."""
import shlex

SCRIPT = '''#!/bin/sh
# Written by debian/removal.py at the build.
set -eu
[ "${1:-}" = purge ] || exit 0
helper=/usr/lib/sparky-stereo-apt/@HELPER@
if [ -x "$helper" ] && [ -x /usr/lib/sparky-stereo-apt/model-profilectl ] && [ -x /usr/bin/python3 ]; then
    @CALL@
    exit 0
fi
# Without the helper no model file is deleted.
@DEBCONF@if @INSTALLED@; then
    set -f
    IFS=:
    said=
    # The language as sparky_install_downloads.language() chooses it.
    for value in ${LANGUAGE:-} "${LC_ALL:-${LC_MESSAGES:-${LANG:-C}}}"; do
        value=${value%%.*}
        value=${value%%@*}
        case $value in
            pt*) value=pt_BR ;;
            zh_TW | zh_HK | zh_MO) value=zh_TW ;;
            zh*) value=zh_CN ;;
        esac
        case $value in
@CASES@            *) continue ;;
        esac
        break
    done
    [ -n "$said" ] || said=@ENGLISH@
    printf '%s\\n' "$said" >&2
fi
@PURGE@'''

DEBCONF = '''if [ -e /usr/share/debconf/confmodule ]; then
    . /usr/share/debconf/confmodule
fi
'''


def script(package, folder, messages, application=False):
    said = {code: shlex.quote(words['left'].format(package=package, folder=folder)) for code, words in messages.items()}
    # pt and zh have one form each by now; every other language is found with any country.
    cases = ''.join('            %s) said=%s ;;\n' % (code if '_' in code else code + ' | ' + code + '_*', text) for code, text in said.items())
    receipts = '/var/lib/sparky-install-models/receipts/'
    values = dict(
        HELPER='model-profilectl' if application else 'model-postrm',
        CALL='"$helper" purge-group ' + package if application else '. "$helper"',
        INSTALLED="grep -qs '\"group\": \"%s\"' %s*.json" % (package, receipts) if application else '[ -f %s%s.json ]' % (receipts, package),
        DEBCONF='' if application else DEBCONF,
        PURGE='' if application else 'if command -v db_purge >/dev/null 2>&1; then db_purge; fi\n',
        CASES=cases, ENGLISH=said['en'])
    text = SCRIPT
    for name, value in values.items():
        text = text.replace('@' + name + '@', value)
    return text
