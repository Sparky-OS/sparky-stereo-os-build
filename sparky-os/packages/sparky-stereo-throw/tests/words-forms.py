#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Plants one English text in a copy of the recipe, one form at a time, and expects the check that owns it to stop with that
form named; what may stand (an allow-listed literal) must pass. A new way to translate or to show a text gets its line here
before it is used. Two lists of check-sources.py are held to the forms: each name of its shown places has a form of its own, and
each line of its header's list of what it does not see has one that is passed over; a form planted here that passes stands in
that list. A form that is not planted here is not known to anybody: it may pass. The header's count of forms is held too.
Exit status: the number of forms that did not do what is expected.
Usage: [WORDS_JOBS=N] words-forms.py [RECIPE_DIR]    (N copies are checked at a time, 8 by default)"""
import concurrent.futures
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile

RECIPE = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
NEW = "A new shown sentence."
CLI, SERVICE, SESSION, PAGE = "src/cli.cpp", "src/daemon.cpp", "src/throwsession.cpp", "kcm/ui/main.qml"
AT = {CLI: "    throwd.setTimeout(30000);", SERVICE: "    if (!device) {\n        return i18nc(", PAGE: '            icon.name: "network-wireless"',
      SESSION: '    setState(QStringLiteral("starting"));', "src/networkscreen.cpp": "    Q_EMIT failed(i18nc(\"@info whole sentences",
      "src/tell.cpp": "    KLocalizedString text = ki18nc(c.constData(), m.constData());", "src/discovery.cpp": "        return false;", "src/upnp.cpp": "            c->why = Upnp::Failure::NoAnswer;", "kcm/throwkcm.cpp": "    m_infoId = id;",
      "src/devicetable.cpp": "    return {QSize(match.captured(1)", "kcm/kcm_sparkystereo_throw.json": '        "FormFactors"', "data/sparkystereothrow.notifyrc": None, "data/org.sparky.throw.desktop.in": None,
      "data/sparky-stereo-throw.service.in": "[Service]\n", "data/org.sparky.Throw.service.in": None, "po/tools/not-sentences.txt": None, "CMakeLists.txt": None, "src/CMakeLists.txt": None, "kcm/CMakeLists.txt": None, "debian/rules": None}
READ, UNKNOWN, NO_CONTEXT, PLAIN = "{}(): not in the table", "{}() is a translation this check does not know", "{}() has no context", "shown without a translation ({})"
DOMAIN, IN_QML = '{}() with the domain {}: the catalogue is sparky-stereo-throw', "{}() in QML names no domain"
LINE = open(os.path.join(RECIPE, CLI), encoding="utf-8").read().split(AT[CLI])[0].count("\n") + 1  # where a form is planted there
FORMS = []  # (name, [(file, text)], what the stop says; None: it must pass)
HELD = {"SHOWN_CALLS": set(), "SHOWN_NAMES": set(), "SHOWN_KEYS": set(), "QML_SHOWN": set(), "STREAMS": set()}  # the names with a form of one word
PASSED = {}  # the form's name: its words in the header's list of what check-sources.py does not see


def plant(where, name, text, says):
    FORMS.append((name, [(where, text)], says))


# point 1: the family of translation calls, in C++ and QML
for call, args in (("i18nc", f'"@info", "{NEW}"'), ("i18ndc", f'"sparky-stereo-throw", "@info", "{NEW}"'),
                   ("i18ncp", '"@info", "One new sentence.", "%1 new sentences.", 2'),
                   ("i18ndcp", '"sparky-stereo-throw", "@info", "One new sentence.", "%1 new sentences.", 2')):
    for prefix in ("", "k", "x", "kx", "kl", "klx"):
        plant(CLI, prefix + call, f"err << {prefix}{call}({args});", READ.format(prefix + call))
for call, args in (("i18n", f'"{NEW}"'), ("i18nd", f'"sparky-stereo-throw", "{NEW}"'), ("i18np", '"One new sentence.", "%1 new sentences.", 2'),
                   ("i18ndp", '"sparky-stereo-throw", "One new sentence.", "%1 new sentences.", 2')):
    for prefix in ("", "k", "x", "kx", "kl", "klx"):
        plant(CLI, prefix + call, f"err << {prefix}{call}({args});", NO_CONTEXT.format(prefix + call))
for call in ("tr", "trUtf8", "qtTrId", "QT_TR_NOOP", "QT_TR_NOOP_UTF8", "QT_TR_N_NOOP", "QT_TRANSLATE_NOOP", "QT_TRANSLATE_N_NOOP", "QT_TRID_NOOP",
             "I18N_NOOP", "I18NC_NOOP", "gettext", "dgettext", "ngettext", "pgettext", "_", "N_", "i18nq", "i18ncq"):
    plant(CLI, call, f'err << {call}("{NEW}");', UNKNOWN.format(call))
plant(CLI, "QObject::tr", f'err << QObject::tr("{NEW}");', UNKNOWN.format("tr"))
plant(CLI, "QCoreApplication::translate", f'err << QCoreApplication::translate("cli", "{NEW}");', UNKNOWN.format("translate"))
plant(CLI, "i18nc named, not called", "auto say = i18nc;", "i18nc is named and not called")
plant(CLI, "i18nc, a context without @", f'err << i18nc("a note", "{NEW}");', "i18nc() with a context or a text this check cannot follow")
plant(CLI, "i18nc, a text put together", 'err << i18nc("@info", "A new shown " + x);', "i18nc() with a context or a text this check cannot follow")
plant(CLI, "i18ncp, its second sentence unread", 'err << i18ncp("@info", "One new sentence.", many, 2);', "i18ncp() with a context or a text this check cannot follow")
plant(CLI, "i18nc, a raw string", f'err << i18nc("@info", R"({NEW})");', READ.format("i18nc"))
plant(CLI, "ki18nc().subs()", 'err << ki18nc("@info", "A new shown %1.").subs(1).toString();', READ.format("ki18nc"))
plant(CLI, "a static kli18nc", f'static const KLazyLocalizedString z = kli18nc("@info", "{NEW}");', READ.format("kli18nc"))
for call, args in (("i18ndc", f'"sparky-stereo-throw", "@info", "{NEW}"'), ("xi18ndc", f'"sparky-stereo-throw", "@info", "{NEW}"'),
                   ("i18ndcp", '"sparky-stereo-throw", "@info", "One new.", "%1 new sentences.", 2')):
    plant(PAGE, "QML " + call, f"text: {call}({args})", READ.format(call))
plant(PAGE, "QML i18ndc in single quotes", f"text: i18ndc('sparky-stereo-throw', '@info', '{NEW}')", READ.format("i18ndc"))
# the catalogue a call reads: the sentence is in the table, and only the domain is wrong
IN_TABLE = '"@info:status a Throw is being set up", "Starting…"'
for call, args in (("i18nc", IN_TABLE), ("xi18nc", IN_TABLE), ("KI18n.i18nc", IN_TABLE), ("i18ncp", '"@info", "One new.", "%1 new sentences.", 2')):
    plant(PAGE, "QML " + call + ", no domain", f"text: {call}({args})", IN_QML.format(call.split(".")[-1]))
for where, name, text, says in ((PAGE, "QML i18ndc", "text: i18ndc({})", "sparky-stereo"), (CLI, "i18ndc", "err << i18ndc({});", "kde"), (CLI, "ki18ndc", "err << ki18ndc({}).toString();", "kde")):
    plant(where, name + ", another domain", text.format(f'"{says}", {IN_TABLE}'), DOMAIN.format(name.split()[-1], says))
plant(CLI, "i18ndcp, another domain", 'err << i18ndcp("kde", "@info", "One new sentence.", "%1 new sentences.", 2);', DOMAIN.format("i18ndcp", "kde"))
plant(CLI, "i18ndc, a domain made at run time", f"err << i18ndc(domain(), {IN_TABLE});", "i18ndc() with a domain this check cannot follow")
plant(CLI, "a file with a domain of its own", '#define TRANSLATION_DOMAIN "kde"', "TRANSLATION_DOMAIN is set in CMakeLists.txt alone")
plant("CMakeLists.txt", "another domain in CMakeLists.txt", 'add_definitions(-DTRANSLATION_DOMAIN=\\"kde\\")\n', "CMakeLists.txt: TRANSLATION_DOMAIN is sparky-stereo-throw and kde")
# the catalogue named behind the call, by the other spellings of the call and in every file of the build
WITH, SET = "{}() with {}: the catalogue is sparky-stereo-throw", "TRANSLATION_DOMAIN is {} here: it is set once"
plant(CLI, "withDomain(), another domain", f'err << ki18nc({IN_TABLE}).withDomain("kde").toString();', WITH.format("withDomain", "the domain kde"))
plant(CLI, "withDomain(), a domain made at run time", f"err << ki18nc({IN_TABLE}).withDomain(domain()).toString();", WITH.format("withDomain", "a domain this check cannot follow"))
plant(CLI, "withDomain(), this package's domain", f'err << ki18nc({IN_TABLE}).withDomain("sparky-stereo-throw").toString();', None)
plant(CLI, "toString(), another domain", f'err << ki18nc({IN_TABLE}).toString("kde");', WITH.format("toString", "the domain kde"))
plant(CLI, "toString(), another domain kept in a variable", f'const char *const d = "kde"; err << ki18nc({IN_TABLE}).toString(d);', WITH.format("toString", "the domain kde"))
plant(CLI, "::i18ndc, another domain", f'err << ::i18ndc("kde", {IN_TABLE});', DOMAIN.format("i18ndc", "kde"))
plant(CLI, "::i18nc", f'err << ::i18nc("@info", "{NEW}");', READ.format("i18nc"))
plant(CLI, "::i18nc, one word", 'err << ::i18nc("@info", "Stopped");', READ.format("i18nc"))
plant(SERVICE, "return ::i18nc", f'if (!device) {{ return ::i18nc("@info", "{NEW}"); }}', READ.format("i18nc"))
plant(CLI, "::tr, one word", 'err << ::tr("Stopped");', UNKNOWN.format("tr"))
plant(CLI, "NC_", 'err << NC_("info", "Stopped");', UNKNOWN.format("NC_"))
for where, name, text in (("CMakeLists.txt", "target_compile_definitions()", 'target_compile_definitions(sparky-stereo-throwd PRIVATE TRANSLATION_DOMAIN="kde")\n'),
                          ("CMakeLists.txt", "set_source_files_properties()", 'set_source_files_properties(src/daemon.cpp PROPERTIES COMPILE_DEFINITIONS TRANSLATION_DOMAIN="kde")\n'),
                          ("src/CMakeLists.txt", "add_definitions() in src", 'add_definitions(-DTRANSLATION_DOMAIN=\\"kde\\")\n'), ("kcm/CMakeLists.txt", "add_definitions() in kcm", 'add_definitions(-DTRANSLATION_DOMAIN=\\"kde\\")\n'),
                          ("debian/rules", "debian/rules", 'export DEB_CXXFLAGS_MAINT_APPEND = -DTRANSLATION_DOMAIN=\\"kde\\"\n')):
    plant(where, "another domain by " + name, text, SET.format("kde"))
FORMS.append(("another domain by a .cmake file", [("src/words.cmake", 'add_definitions(-DTRANSLATION_DOMAIN=\\"kde\\")\n')], SET.format("kde")))
plant("CMakeLists.txt", "the domain taken away again", "remove_definitions(-DTRANSLATION_DOMAIN)\n", SET.format("named"))
FORMS.append(("another domain by a file that is included", [("cmake/domain.cmake", 'add_compile_definitions(TRANSLATION_DOMAIN="kde")\n'), ("CMakeLists.txt", "include(cmake/domain.cmake)\n")], "cmake/domain.cmake:1: " + SET.format("kde")))
FORMS.append(("another domain by an included file of any name", [("cmake/words.txt", 'add_compile_definitions(TRANSLATION_DOMAIN="kde")\n'), ("CMakeLists.txt", "include(${CMAKE_SOURCE_DIR}/cmake/words.txt)\n")], "cmake/words.txt:1: " + SET.format("kde")))
TOGETHER = "a definition whose name is put together, {}: it may be TRANSLATION_DOMAIN"
plant("CMakeLists.txt", "the definition's name put together", 'set(D TRANSLATION)\nadd_definitions(-D${D}_DOMAIN=\\"kde\\")\n', TOGETHER.format("-D${D}_DOMAIN"))
plant("CMakeLists.txt", "the definition's name put together, without -D", 'set(D TRANSLATION)\nadd_compile_definitions(${D}_DOMAIN="kde")\n', TOGETHER.format("${D}_DOMAIN"))
plant("CMakeLists.txt", "the definition's name put together at its end", 'set(D DOMAIN)\nadd_compile_definitions(TRANSLATION_${D}="kde")\n', TOGETHER.format("TRANSLATION_${D}"))
# a sentence that has its translation, shown in English, or every sentence taken from the person's language
plant(CLI, "untranslatedText()", f"err << ki18nc({IN_TABLE}).untranslatedText();", "untranslatedText() is the English sentence")
for name, text in (("toString() with languages", 'toString(QStringList{"en_US"})'), ("toString() with languages in braces", 'toString({"en_US"})'), ("toString() with a domain and languages", 'toString("sparky-stereo-throw", QStringList{"en_US"})')):
    plant(CLI, name, f"err << ki18nc({IN_TABLE}).{text};", "toString() with a list of languages")
plant(CLI, "toString() with languages kept in a variable", f'const QStringList l{{"en_US"}}; err << ki18nc({IN_TABLE}).toString(l);', "toString() with a list of languages")
plant(CLI, "toString() of a number", "err << QString::number(n) << date.toString(Qt::ISODate) << QLocale().toString(n);", None)
plant(CLI, "setLanguages()", 'KLocalizedString::setLanguages({"en_US"});', "setLanguages() takes every sentence from the person's language")
for call, name in (('qputenv("LANGUAGE", "en_US")', "LANGUAGE"), ('setenv("LC_ALL", "C", 1)', "LC_ALL"), ('setenv("LC_MESSAGES", "C", 1)', "LC_MESSAGES"), ('putenv("LANG=C")', "LANG")):
    plant(CLI, call.split("(")[0] + "() of " + name, call + ";", f"{call.split('(')[0]}() of {name} takes every sentence from the person's language")
# the settings the language is read from: every variable by its name, by a name held in a variable, and by one that cannot be followed
AWAY, A_PART = "{}() of {} takes every sentence from the person's language", "{}() of {} takes a part of a sentence, a number or a date, from the person's language"
for name in ("LANG", "LANGUAGE", "LC_ALL", "LC_MESSAGES", "LC_CTYPE", "LC_NUMERIC", "LC_TIME", "LC_COLLATE", "LC_MONETARY", "LC_MEASUREMENT", "LC_PAPER", "LC_NAME", "LC_ADDRESS", "LC_TELEPHONE", "LC_IDENTIFICATION"):
    says = AWAY if name in ("LANG", "LANGUAGE", "LC_ALL", "LC_MESSAGES") else A_PART
    for call, rest in (("qputenv", ', "C"'), ("setenv", ', "C", 1'), ("qunsetenv", ""), ("unsetenv", "")):
        if (call, name) not in (("qputenv", "LANGUAGE"), ("setenv", "LC_ALL"), ("setenv", "LC_MESSAGES")):
            plant(CLI, f"{call}() of {name}", f'{call}("{name}"{rest});', says.format(call, name))
        plant(CLI, f"{call}() of {name}, held in a variable", f'const char *const n = "{name}"; {call}(n{rest});', says.format(call, name))
UNSEEN = "{}() of a variable whose name this check cannot follow"
plant(CLI, "putenv() of LC_TIME", 'putenv("LC_TIME=C");', A_PART.format("putenv", "LC_TIME"))
plant(CLI, "std::setenv()", 'std::setenv("LANG", "C", 1);', AWAY.format("setenv", "LANG"))
plant(CLI, "qputenv() of one of two names", 'qputenv(ok ? "PATH" : "LANG", "C");', AWAY.format("qputenv", "LANG"))
plant(CLI, "qunsetenv() of each name of a list", 'for (const char *const n : {"LANG", "LC_ALL"}) { qunsetenv(n); }', UNSEEN.format("qunsetenv"))
plant(CLI, "qputenv() of a macro's name", '#define NAME "LANG"\nqputenv(NAME, "C");', UNSEEN.format("qputenv"))
plant(CLI, "setenv() of a name put together", 'setenv((std::string("LC_") + "ALL").c_str(), "C", 1);', UNSEEN.format("setenv"))
plant(CLI, "putenv() of a text held in a variable", 'char v[] = "LANG=C"; putenv(v);', UNSEEN.format("putenv"))
plant(CLI, "clearenv()", "clearenv();", "clearenv() takes every sentence from the person's language")
plant(CLI, "qputenv() of another variable", 'qputenv("QT_SCALE_FACTOR", "1"); unsetenv("LANGUAGES"); qunsetenv("LANG_FILE");', None)
# continuation 18: the catalogues' folders, all the variables at once, and a function of the family that is named and not called
FROM_FOLDERS = "{}() of XDG_DATA_DIRS takes every sentence from the person's language"
for call, rest in (("qputenv", ', "/nowhere"'), ("setenv", ', "/nowhere", 1'), ("qunsetenv", ""), ("unsetenv", "")):
    plant(CLI, f"{call}() of XDG_DATA_DIRS", f'{call}("XDG_DATA_DIRS"{rest});', FROM_FOLDERS.format(call))
plant(CLI, "qputenv() of XDG_DATA_DIRS, held in a variable", 'const char *const n = "XDG_DATA_DIRS"; qputenv(n, "/nowhere");', FROM_FOLDERS.format("qputenv"))
plant(CLI, "putenv() of XDG_DATA_DIRS", 'putenv("XDG_DATA_DIRS=/nowhere");', FROM_FOLDERS.format("putenv"))
plant(CLI, "g_setenv()", 'g_setenv("LANGUAGE", "en", TRUE);', AWAY.format("g_setenv", "LANGUAGE"))
plant(CLI, "g_unsetenv()", 'g_unsetenv("LC_TIME");', A_PART.format("g_unsetenv", "LC_TIME"))
ALL_OF_THEM = "{} is all of the person's variables, the language's too"
for name, text in (("one written", 'environ[0] = const_cast<char *>("LANG=C");'), ("another list", "environ = mine;"), ("none", "environ = nullptr;"), ("::environ", "::environ = mine;"),
                   ("through a pointer", "char **const all = environ; all[0] = mine;"), ("through a reference", "char **&all = environ;"), ("declared with a list", "char **environ = mine;"),
                   ("given to a function of ours", "change(environ);"), ("given to another than the last place", "posix_spawn(&pid, path, environ, nullptr, args, mine);")):
    plant(CLI, "environ: " + name, text, ALL_OF_THEM.format("environ"))
plant(CLI, "__environ", "__environ = mine;", ALL_OF_THEM.format("__environ"))
plant(CLI, "environ handed on whole", 'extern char **environ;\nexecle(path, "throw", nullptr, environ); execve(path, args, environ); execveat(AT_FDCWD, path, args, environ, 0); posix_spawnp(&pid, path, nullptr, nullptr, args, environ);', None)
for call in ('execle(path, "throw", nullptr, mine)', "execve(path, args, mine)", "execvpe(path, args, mine)", "fexecve(fd, args, mine)", "execveat(AT_FDCWD, path, args, mine, 0)", 'execle(path, "throw", nullptr, nullptr)'):
    plant(CLI, call, call + ";", f"{call.split('(')[0]}() with variables of its own: the program goes on without the person's language")
NOT_CALLED = "{} is named and not called: what it does to the person's language cannot be followed"
for name in ("qputenv", "setenv", "putenv", "qunsetenv", "unsetenv", "g_setenv", "g_unsetenv", "clearenv", "setlocale", "uselocale", "setLanguages", "setApplicationDomain", "setUiLanguage", "execle", "execve", "execvpe", "fexecve", "execveat"):
    plant(CLI, f"a pointer to {name}", f"const auto f = &{name};", NOT_CALLED.format(name))
for name, text, says in (("setenv by a macro", '#define SET_IT setenv\nSET_IT("LANG", "C", 1);', NOT_CALLED.format("setenv")), ("setlocale by a using", "using std::setlocale;", NOT_CALLED.format("setlocale")),
                         ("setLanguages by a pointer to it", "const auto f = &KLocalizedString::setLanguages;", NOT_CALLED.format("setLanguages")), ("setenv given to a function", "each(names, unsetenv);", NOT_CALLED.format("unsetenv")),
                         ("std::locale::global by a pointer", "const auto f = &std::locale::global;", NOT_CALLED.format("global")), ("QLocale::setDefault by a pointer", "const auto f = &QLocale::setDefault;", NOT_CALLED.format("setDefault"))):
    plant(CLI, name, text, says)
for name, text in (("a using", "using L = std::locale; L::global(L::classic());"), ("a typedef", "typedef std::locale L; L::global(L::classic());"), ("a macro", "#define L std::locale\nL::global(L::classic());"), ("a namespace", "using namespace std; locale::global(locale::classic());")):
    plant(CLI, "std::locale::global() behind " + name, text, "std::locale::global() takes the sentences from the person's language")
for name, text in (("a using", "using L = QLocale; L::setDefault(L::c());"), ("a typedef", "typedef QLocale L; L::setDefault(L::c());")):
    plant(CLI, "QLocale::setDefault() behind " + name, text, "QLocale::setDefault() takes the numbers and the dates")
plant(CLI, "another class's global and setDefault", "Settings::global(); button->setDefault(true); const auto f = &Settings::global;", None)
plant(CLI, "withLanguages()", f'err << ki18nc({IN_TABLE}).withLanguages({{QStringLiteral("en")}}).toString();', "withLanguages takes the sentence from the person's language")
LOCALE = "{}() takes the sentences from the person's language: under another locale KI18n reads another catalogue, or none"
for name, text in (("setlocale", 'setlocale(LC_ALL, "C");'), ("setlocale", 'std::setlocale(LC_MESSAGES, "en_US.UTF-8");'), ("setlocale", "setlocale(LC_ALL, name);"),
                   ("uselocale", 'uselocale(newlocale(LC_ALL_MASK, "C", nullptr));'), ("std::locale::global", "std::locale::global(std::locale::classic());"),
                   ("std::locale::global", 'std::locale::global(std::locale("C"));')):
    plant(CLI, "the locale: " + text, text, LOCALE.format(name))
plant(CLI, "the person's own locale", 'setlocale(LC_ALL, ""); std::locale::global(std::locale("")); const char *const now = setlocale(LC_ALL, nullptr);', None)
plant(CLI, "QLocale::setDefault()", "QLocale::setDefault(QLocale(QLocale::English));", "QLocale::setDefault() takes the numbers and the dates")
plant(CLI, "QLocale::setDefault(), QLocale::c()", "QLocale::setDefault(QLocale::c());", "QLocale::setDefault() takes the numbers and the dates")
plant(CLI, "QLocale::setDefault() of the system's", "QLocale::setDefault(QLocale::system());", None)
QT_WORDS = "{} takes Qt's own words from the person's language"
plant(PAGE, "QML Qt.uiLanguage", 'onClicked: { Qt.uiLanguage = "en" }', QT_WORDS.format("uiLanguage"))
plant(PAGE, 'QML Qt["uiLanguage"]', 'onClicked: { Qt["uiLanguage"] = "en" }', QT_WORDS.format("uiLanguage"))
plant(PAGE, "QML a Binding of uiLanguage", 'Binding { target: Qt; property: "uiLanguage"; value: "en" }', QT_WORDS.format("uiLanguage"))
plant("kcm/throwkcm.cpp", "setUiLanguage()", 'engine()->setUiLanguage(QStringLiteral("en"));', QT_WORDS.format("setUiLanguage"))
for name, given in (("another", '"kde"'), ("one made at run time", "domain()")):
    plant(CLI, f"setApplicationDomain(), {name}", f"KLocalizedString::setApplicationDomain({given});", "setApplicationDomain() with another catalogue than sparky-stereo-throw")
plant(CLI, "setApplicationDomain(), this package's", 'KLocalizedString::setApplicationDomain("sparky-stereo-throw");', None)
# the same in the files that start the program
UNIT_FILE, BUS_FILE, ENTRY = "data/sparky-stereo-throw.service.in", "data/org.sparky.Throw.service.in", "data/org.sparky.throw.desktop.in"
BUS_LINE, ENTRY_LINE = "Exec=@KDE_INSTALL_FULL_LIBEXECDIR@", "Exec=@KDE_INSTALL_FULL_LIBEXECDIR@"
UNIT_LINE, LINE_NAMES = "ExecStart=@KDE_INSTALL_FULL_LIBEXECDIR@", "{}= names {}: it takes the program it starts from the person's language"
def unit(name, line, says):
    FORMS.append((f"the unit: {name}", [(UNIT_FILE, ("[Service]\n", f"[Service]\n{line}\n"))], says))
for name in ("LANG", "LANGUAGE", "LC_ALL", "LC_MESSAGES", "LC_TIME", "LC_NUMERIC", "XDG_DATA_DIRS"):
    unit(f"Environment= of {name}", f"Environment={name}=C", LINE_NAMES.format("Environment", name))
for name, line, says in (("spaces around the sign", "Environment = LC_ALL=C", LINE_NAMES.format("Environment", "LC_ALL")), ("the second of a line, quoted", 'Environment=A=b "LC_ALL=C"', LINE_NAMES.format("Environment", "LC_ALL")),
                         ("on a line that goes on", "Environment=A=b \\\n  LANG=C", LINE_NAMES.format("Environment", "LANG")), ("env -i on a line that goes on", "ExecStartPre=/usr/bin/env -u A \\\n  -u B -i /usr/bin/true", "ExecStartPre= starts its program with none of the person's variables"), ("an escape", "Environment=LC\\x5fALL=C", LINE_NAMES.format("Environment", "LC_ALL")),
                         ("filled in by CMake", "Environment=@THROW_ENVIRONMENT@", "Environment= is filled in when the package is built"), ("UnsetEnvironment=", "UnsetEnvironment=PATH LANG", LINE_NAMES.format("UnsetEnvironment", "LANG")),
                         ("EnvironmentFile=", "EnvironmentFile=-/etc/default/sparky-stereo-throw", "EnvironmentFile= sets variables this check does not read"), ("EnvironmentFile = ", "EnvironmentFile = /etc/locale.conf", "EnvironmentFile= sets variables this check does not read"),
                         ("ExecStartPre=", "ExecStartPre=/usr/bin/systemctl --user set-environment LANG=C", LINE_NAMES.format("ExecStartPre", "LANG"))):
    unit(name, line, says)
unit("a comment that names the language", "# Environment=LC_ALL=C was here", None)
unit("Environment= of another variable", "Environment=QT_SCALE_FACTOR=1", None)
for where, kind, line, key in ((UNIT_FILE, "the unit", UNIT_LINE, "ExecStart"), (BUS_FILE, "the D-Bus file", BUS_LINE, "Exec"), (ENTRY, "the desktop entry", ENTRY_LINE, "Exec")):
    for name, command, says in (("env LC_ALL=C", "/usr/bin/env LC_ALL=C ", LINE_NAMES.format(key, "LC_ALL")), ("env LANGUAGE=en", "env LANGUAGE=en ", LINE_NAMES.format(key, "LANGUAGE")), ("sh -c with LANG", "sh -c 'LANG=C exec \"$0\"' ", LINE_NAMES.format(key, "LANG")),
                                ("env -u LANG", "env -u LANG ", LINE_NAMES.format(key, "LANG")), ("env -i", "env -i ", f"{key}= starts its program with none of the person's variables")):
        FORMS.append((f"{kind}: {key}={name}", [(where, (line, f"{key}={command}@KDE_INSTALL_FULL_LIBEXECDIR@"))], says))
    FORMS.append((f"{kind}: {key} = env LANG=C, spaces around the sign", [(where, (line, f"{key} = env LANG=C @KDE_INSTALL_FULL_LIBEXECDIR@"))], LINE_NAMES.format(key, "LANG")))
SPLIT = "{}= gives env its options in one text (-S)"
for name, command in (("env -S of -i", '/usr/bin/env -S "-i" '), ('env -S"-i', '/usr/bin/env -S"-i '), ("env -vS", "env -vS '-i A=b' "), ("env --split-string", "env --split-string='-i' ")):
    FORMS.append((f"the unit: ExecStart={name}", [(UNIT_FILE, (UNIT_LINE, f"ExecStart={command}@KDE_INSTALL_FULL_LIBEXECDIR@"))], SPLIT.format("ExecStart")))
# environment.d, and the other files of debian that a rule could install
IN_FILE, IN_SCRIPT = "{}= stands in a file of variables: what is started with it", "{} is named in a script or a file of variables: what it starts is taken from the person's language"
for path in ("debian/90-throw.conf", "data/90-throw.conf", "debian/environment.d/90-throw.conf"):
    FORMS.append((f"{path}: LANG=", [(path, "A=b\nLANG=C\n")], f"{path}:2: " + IN_FILE.format("LANG")))
FORMS.append(("debian/90-throw.conf: XDG_DATA_DIRS =", [("debian/90-throw.conf", "XDG_DATA_DIRS = /nowhere\n")], IN_FILE.format("XDG_DATA_DIRS")))
NONE_OF_THEM = "env starts a program with none of the person's variables, or with options in one text (-S)"
for path, text, says in (("debian/start.sh", "LANGUAGE=en exec sparky-stereo-throwd", IN_SCRIPT.format("LANGUAGE")), ("debian/throw-env", "export LC_ALL=C", IN_SCRIPT.format("LC_ALL")), ("debian/bin/start", "unset LANG", IN_SCRIPT.format("LANG")),
                         ("debian/start.py", 'os.environ["LC_MESSAGES"] = "C"', IN_SCRIPT.format("LC_MESSAGES")), ("debian/start.sh", "export XDG_DATA_DIRS=/nowhere", IN_SCRIPT.format("XDG_DATA_DIRS")),
                         ("debian/start.sh", "exec env -i sparky-stereo-throwd", NONE_OF_THEM), ("debian/start.sh", "exec env -S '-i' sparky-stereo-throwd", NONE_OF_THEM)):
    FORMS.append((f"{path}: {text}", [(path, f"#!/bin/sh\n{text}\n")], f"{path}:2: " + says))
FORMS.append(("a script in debian that reads the language", [("debian/start.sh", '#!/bin/sh\n# LANG=C was here\necho "$LANG ${LC_ALL}" "$XDG_DATA_DIRS"\n')], None))
FORMS.append(("the build's own tool, put into the source by the build", [("debian/sparky-lean-toolkit/lean/lang_c.py", 'env["LC_ALL"] = "C"\n'), ("debian/sparky-lean-toolkit/lean/__pycache__/lang_c.cpython-314.pyc", b"\x2b\x0e\r\n\xa1LANGUAGE")], None))
FORMS.append(("the same name in another folder of debian", [("debian/bin/sparky-lean-toolkit/start.sh", "export LC_ALL=C\n")], IN_SCRIPT.format("LC_ALL")))
FORMS.append(("a unit in debian", [("debian/sparky-stereo-throw.service", "[Service]\nEnvironment=LANG=C\n")], "debian/sparky-stereo-throw.service:2: " + LINE_NAMES.format("Environment", "LANG")))
FORMS.append(("the line of the domain commented out", [("CMakeLists.txt", ("add_definitions(-DTRANSLATION_DOMAIN", "# add_definitions(-DTRANSLATION_DOMAIN"))], "TRANSLATION_DOMAIN is not set"))
FORMS.append(("a comment that names the domain", [("CMakeLists.txt", '# TRANSLATION_DOMAIN="kde" was here\n')], None))
plant(PAGE, "QML i18n", f'text: i18n("{NEW}")', NO_CONTEXT.format("i18n"))
plant(PAGE, "QML i18ndc, put together", 'text: i18ndc("sparky-stereo-throw", "@info", "A new" + " shown sentence.")', "i18ndc() with a context or a text this check cannot follow")
for call in ("qsTr", "qsTranslate", "qsTrId", "QT_TR_NOOP", "QT_TRANSLATE_NOOP"):
    plant(PAGE, "QML " + call, f'text: {call}("x", "{NEW}")', UNKNOWN.format(call))

# point 2: plain text handed to a person
for name, text, place in (
        ("err <<", f'err << "{NEW}\\n";', "err <<"), ("out <<", f'out << "{NEW}\\n";', "out <<"), ("err << one word", 'err << "Failed!\\n";', "err <<"),
        ("err <<, second in the chain", 'err << id << " has a new shown sentence.\\n";', "err <<"),
        ("err << a ?:", 'err << (ok ? "A new shown sentence." : "Another shown one.");', "err <<"),
        ("err << QStringLiteral", f'err << QStringLiteral("{NEW}") << id;', "err <<"), ("err << QString", f'err << QString("{NEW}");', "err <<"),
        ("err << QStringLiteral().arg", 'err << QStringLiteral("A new shown %1").arg(1);', "err <<"),
        ("err << a raw string", f'err << R"({NEW})";', "err <<"), ('err << u""_s', f'err << u"{NEW}"_s;', "err <<"),
        ("fprintf(stderr)", f'fprintf(stderr, "{NEW}\\n");', "fprintf()"), ("QTextStream(stderr)", f'QTextStream(stderr) << "{NEW}\\n";', "QTextStream <<"),
        ("qInfo()", f'qInfo() << "{NEW}";', "qInfo <<")):
    plant(CLI, name, text, PLAIN.format(place))
plant(CLI, "a variable, then err", f'const QString w = QStringLiteral("{NEW}"); err << w;', "words with no translation")
for name, text, place in (
        ("an answer's error", f'if (!device) {{ return json(QJsonObject{{{{QStringLiteral("error"), QStringLiteral("{NEW}")}}}}); }}', '"error" of an answer'),
        ("an answer's error, fromLatin1", f'if (!device) {{ return json(QJsonObject{{{{QStringLiteral("error"), QString::fromLatin1("{NEW}")}}}}); }}', '"error" of an answer'),
        ("an answer's error, one word", 'if (!device) { return json(QJsonObject{{QStringLiteral("error"), QStringLiteral("Failed")}}); }', '"error" of an answer'),
        ("an answer's said", f'if (!device) {{ return json(QJsonObject{{{{QStringLiteral("said"), QStringLiteral("{NEW}")}}}}); }}', '"said" of an answer'),
        ("insert(planError)", f'o.insert(QStringLiteral("planError"), QStringLiteral("{NEW}"));', '"planError" of an answer'),
        ("sendErrorReply()", f'sendErrorReply(QDBusError::Failed, QStringLiteral("{NEW}"));', "sendErrorReply()"),
        ("Tell::event()", f'Tell::event(QStringLiteral("throwWarning"), QStringLiteral("{NEW}"));', "event()"),
        ("Tell::event(), one word", 'Tell::event(QStringLiteral("throwWarning"), QStringLiteral("Stopped"));', "event()"),
        ("Tell::words(), no @", f'Tell::words(QStringLiteral("info"), QStringLiteral("{NEW}"), {{}});', "words()"),
        ("setText()", f'notification->setText(QStringLiteral("{NEW}"));', "setText()"), ("setTitle()", 'notification->setTitle(QStringLiteral("A new title"));', "setTitle()"),
        ("KNotification::event()", f'KNotification::event(QStringLiteral("x"), QStringLiteral("A new title"), QStringLiteral("{NEW}"));', "event()"),
        ("sd_journal_send()", f'sd_journal_send("MESSAGE={NEW}", "PRIORITY=4", nullptr);', "sd_journal_send()"),
        ("m_said =", f'm_said = QStringLiteral("{NEW}");', "m_said ="), ("m_warning =", f'm_warning = QStringLiteral("{NEW}");', "m_warning ="),
        ("m_error =", f'm_error = QStringLiteral("{NEW}");', "m_error ="), ("m_error =, one word", 'm_error = QStringLiteral("Broken");', "m_error =")):
    plant(SERVICE, name, text, PLAIN.format(place))
plant(SERVICE, "return QStringLiteral", f'if (!device) {{ return QStringLiteral("{NEW}"); }}', "words with no translation")
plant(SERVICE, "return a ?:", f'if (!device) {{ return id.isEmpty() ? QStringLiteral("{NEW}") : QStringLiteral("Another shown one."); }}', "words with no translation")
plant(SERVICE, "built by +", 'const QString s = QStringLiteral("The Throw ") + id + QStringLiteral(" has a new shown end."); Q_EMIT x(s);', "words with no translation")
for name, text in (("Tell::words()", f'Tell::words(QStringLiteral("@info"), QStringLiteral("{NEW}"), {{}});'), ('Tell::words(""), bare', f'Tell::words("@info", "{NEW}", {{}});'),
                   ('Tell::words(u""_s)', f'Tell::words(u"@info"_s, u"{NEW}"_s, {{}});')):
    plant(SERVICE, name, text, "words(): not in the table")
plant(SESSION, "fail()", f'fail(QStringLiteral("@info a Throw failed"), QStringLiteral("{NEW}"), {{}}, QString());', "fail(): not in the table")
plant(SESSION, "fail(), a context kept before", 'fail(CtxDevice, QStringLiteral("%1 has a new shown sentence."), {}, QString());', "fail(): not in the table")
plant(SESSION, "fail(), its log sentence another", 'fail(CtxDevice, QStringLiteral("%1 refused the stream: %2"), {}, QStringLiteral("Not that sentence"));', PLAIN.format("fail()"))
plant("src/networkscreen.cpp", "Q_EMIT failed()", f'Q_EMIT failed(QStringLiteral("{NEW}"));', PLAIN.format("failed()"))
plant("src/discovery.cpp", "m_error = i18nc in a file with its own log words", f'm_error = i18nc("@info", "{NEW}");', READ.format("i18nc"))
plant("src/upnp.cpp", "a.error =", f'a.error = QStringLiteral("{NEW}");', PLAIN.format("error ="))
plant("src/upnp.cpp", "c->whyText =", f'c->whyText = QStringLiteral("{NEW}");', PLAIN.format("whyText ="))
plant("kcm/throwkcm.cpp", "the page's setError()", f'setError(QStringLiteral("{NEW}"));', PLAIN.format("setError()"))
for name in ("text", "title", "subtitle", "placeholderText", "label", "description", "Accessible.name", "Accessible.description", "ToolTip.text", "QQC2.ToolTip.text", "toolTip"):
    last = name if name.startswith("Accessible") else name.split(".")[-1]
    plant(PAGE, f"QML {name}:", f'{name}: "{NEW}"', PLAIN.format(last + ":"))
plant(PAGE, "QML text:, one word", 'text: "Stopped"', PLAIN.format("text:"))
plant(PAGE, "QML text: a ?:, one word", 'text: list.count > 0 ? list.currentText : "None"', PLAIN.format("text:"))
plant(PAGE, "QML text: a ?:, its second word after a sum", 'text: list.count > 0 ? list.a + list.currentText : "None"', PLAIN.format("text:"))
plant(PAGE, "QML a template literal", "text: `A new shown ${list.count} sentence.`", PLAIN.format("text:"))
plant(PAGE, "QML .text =", 'onClicked: { label.text = "Stopped" }', PLAIN.format("text ="))
plant(CLI, "exactly two words, kept in a variable", 'const QString w = QStringLiteral("Not found"); show(w);', "words with no translation")
plant(CLI, "an escape that cannot be decoded", 'err << "Waiting for it\\u2026";', f"{CLI}:{LINE}: an escape this check cannot decode")
plant(PAGE, "QML an escape that cannot be decoded", 'text: "Stopped\\u2026"', "an escape this check cannot decode")
# a whole sentence in a place where it is no translation, beside one or behind signs that hide it
NOWHERE, TWICE = "given to a place this check does not know to translate", "shown without a translation ({}): the sentence of v, which is translated elsewhere"
plant(CLI, "a variable translated once and shown plain", f'const char *const v = "Throwing to %1."; err << v; err << i18nc("@info:status a Throw runs; %1 is the Cast device\'s name", v);', TWICE.format("err <<"))
KEPT = f'const char *const v = "Throwing to %1."; err << i18nc("@info:status a Throw runs; %1 is the Cast device\'s name", v);'
plant(CLI, "a namespace's variable, translated once and shown by its whole name", "namespace Words { " + KEPT.split("; ")[0] + "; }\nusing Words::v;\nerr << Words::v; " + KEPT.split("; ", 1)[1], TWICE.format("err <<"))
plant(CLI, "a namespace's variable, translated once and shown by its name", "namespace Words { " + KEPT.split("; ")[0] + "; }\nusing Words::v;\nerr << v; " + KEPT.split("; ", 1)[1], TWICE.format("err <<"))
plant(CLI, "a member's, shown through this->", KEPT + " err << this->v;", TWICE.format("err <<"))
plant(SESSION, "a pair's variable, shown plain besides", 'const auto v = QStringLiteral("%1 refused the stream: %2"); fail(CtxDevice, v, {m_device.name}, v); m_error = v;', TWICE.format("m_error ="))
plant(SESSION, "a pair's variable, for the log besides", 'const auto v = QStringLiteral("%1 refused the stream: %2"); fail(CtxDevice, v, {m_device.name}, v.arg(m_device.name)); qCInfo(THROW) << v;', None)
plant(CLI, "a pair given to a call that translates nothing", f"err << pick({IN_TABLE});", NOWHERE)
plant(CLI, "a pair in a list of texts", f"const QStringList p{{{IN_TABLE}}}; err << p.at(1);", NOWHERE)
plant("src/devicetable.cpp", "a pair returned by a function of another type", f"if (!match.hasMatch()) {{ return {{{IN_TABLE}}}; }}", NOWHERE)
for name, text in (("//", 'url.replace(/^http:\\/\\//, "")'), ("/*", 'url.replace(/[/*]/, "")'), ("a quote", "url.replace(/\"/g, id)"), ("a class with a slash", 'url.split(/[/"]/)[0]')):
    plant(PAGE, "QML a regular expression that holds " + name, f'text: {text} + "{NEW}"', PLAIN.format("text:"))
plant(PAGE, "QML a division is no regular expression", 'width: (parent.width / 2) + list.count / 2; text: "Stopped"', PLAIN.format("text:"))
for sign in ("++", "--"):
    plant(PAGE, f"QML a division behind {sign} is no regular expression", f'text: n{sign} / 2 + "{NEW}" + n / 3', PLAIN.format("text:"))
plant(PAGE, "QML a regular expression behind else", f'onClicked: {{ if (a) b(); else /[/*]/.test(c); label.text = "{NEW}" }} /* c */', PLAIN.format("text ="))
for call in ("QT_STRINGIFY", "QT_STRINGIFY2", "Q_STRINGIFY", "STRINGIFY", "G_STRINGIFY"):
    plant(CLI, f"{call}()", f"err << {call}(No television was found);", f"{call}() makes a text of what it is given")
plant(CLI, "a macro's #x", "#define SAY(x) #x\n err << SAY(A new shown sentence);", f"{CLI}:{LINE}: a macro that makes a text of what it is given")
plant(CLI, "a macro's #x on its second line", "#define SAY(x) \\\n    # x\n err << SAY(A new shown sentence);", "a macro that makes a text of what it is given")
plant(CLI, "a macro that joins names", "#define NAME(x) m_##x\n#define SAID(x) x##_said", None)
for path, text in (("kcm/ui/words.json", f'{{"said": "{NEW}"}}\n'), ("src/words.json", f'{{"said": "{NEW}"}}\n'), ("data/other.desktop", f"[Desktop Entry]\nName={NEW}\n"), ("data/more/words.txt", NEW)):
    FORMS.append((f"a file of words, {path}", [(path, text)], f"{path}: a file of words that make-po.py does not hold to the table"))
# one word, or a unit of one letter, in the places of the lists, spelled another way
for where, name, text, place in (
        (SERVICE, 'o["error"] =', 'o[QStringLiteral("error")] = QStringLiteral("Failed");', '"error" of an answer'), (SERVICE, 'o["said"_L1] =', 'o["said"_L1] = "Stopped"_L1;', '"said" of an answer'),
        (SERVICE, "m_error +=", 'm_error += QStringLiteral("Stopped");', "m_error +="), (SERVICE, "QString error{}", 'QString error{QStringLiteral("Stopped")};', "error ="),
        (SERVICE, "QString error()", 'QString error(QStringLiteral("Stopped"));', "error ="), (SERVICE, "m_said.append()", 'm_said.append(QStringLiteral("Stopped"));', "m_said.append()"),
        (SERVICE, "m_said.insert()", 'm_said.insert(0, QStringLiteral("Stopped"));', "m_said.insert()"), (SERVICE, "std::exchange(m_error)", 'std::exchange(m_error, QStringLiteral("Stopped"));', "m_error ="),
        (CLI, "a stream of another name", 'QTextStream say(stderr); say << "Stopped\\n";', "say <<"), (CLI, "operator<<(err)", 'operator<<(err, "Stopped");', "err <<"),
        (PAGE, "QML text: { return }", 'text: { if (list.count) { return "Stopped" } else { return "Running" } }', "text:"), (PAGE, "QML text: a list and its key", 'text: ["Stopped", "Running"][list.count]', "text:"),
        (PAGE, "QML text: a function in its place", 'text: (() => "Stopped")()', "text:"), (PAGE, "QML .text +=", 'onClicked: { label.text += "Stopped" }', "text +="),
        (PAGE, "QML Accessible { name: }", 'Accessible { name: "Stopped" }', "Accessible.name:"), (PAGE, "QML label.text:", 'PropertyChanges { label.text: "Stopped" }', "text:"),
        (PAGE, "QML a unit of one letter", 'text: "%1 s"', "text:"), (PAGE, "QML a number and its unit", 'text: "5 h"', "text:"),
        (SERVICE, "setText({})", 'x->setText({QStringLiteral("Stopped")});', "setText()"), (SERVICE, "setText(QString{})", 'x->setText(QString{"Stopped"});', "setText()"),
        (SERVICE, "event(), its text in braces", 'x->event(id, {QStringLiteral("Stopped")});', "event()"), (SERVICE, "insert(error, QString{})", 'o.insert(QStringLiteral("error"), QString{QStringLiteral("Failed")});', '"error" of an answer'),
        (CLI, "err << QLatin1StringView{}", 'err << QLatin1StringView{"Stopped"};', "err <<"), (CLI, "err << QStringLiteral in QString{}", 'err << QString{QStringLiteral("Stopped")};', "err <<"),
        (CLI, "err << a unit of one letter", 'err << seconds << " s\\n";', "err <<"), (SERVICE, "setText() of a unit", 'x->setText(QStringLiteral("%1 m").arg(n));', "setText()")):
    plant(where, "one word, " + name, text, PLAIN.format(place))
plant(PAGE, "QML text: a list's key", 'text: list["currentText"]', None)
FORMS.append(("a file that is not UTF-8", [(CLI, b"// caf\xe9\n")], f"{CLI}:{LINE}: this file is not UTF-8 (the byte 0xe9)"))
plant(CLI, "a quote with no pair", 'err << "A new shown sentence.;', "a quote with no pair")

# every name of the check's shown places, each with one word, which only its name can catch
def shown(names, group, where, text, place):
    for name in names.split():
        HELD[group].add(name)
        plant(where, f"{name}, one word ({group})", text.format(name), PLAIN.format(place.format(name)))


shown("fail failed words setError setText setTitle setToolTip setWindowTitle setLabel setPlaceholderText setStatusTip setWhatsThis", "SHOWN_CALLS",
      SERVICE, 'x->{}(QStringLiteral("Stopped"));', "{}()")
shown("sd_journal_send printf puts fputs qDebug qInfo qWarning qCritical qFatal", "SHOWN_CALLS", CLI, '{}("Stopped");', "{}()")
shown("failure event ended sendErrorReply createErrorReply", "SHOWN_CALLS", SERVICE, 'x->{}(id, QStringLiteral("Stopped"));', "{}()")
shown("sd_journal_print fprintf", "SHOWN_CALLS", CLI, '{}(to, "Stopped");', "{}()")
shown("error said warning whyText m_error m_said m_warning m_lastError m_interruption", "SHOWN_NAMES", SERVICE, '{} = QStringLiteral("Stopped");', "{} =")
shown("error said warning planError missing limited notSaid words about", "SHOWN_KEYS", SERVICE,
      'o.insert(QStringLiteral("{}"), QStringLiteral("Stopped"));', '"{}" of an answer')
shown("text title subtitle placeholderText label description explanation message informativeText caption tooltip toolTip helpText whatsThis", "QML_SHOWN",
      PAGE, '{}: "Stopped"', "{}:")
shown("cout cerr clog", "STREAMS", CLI, '{} << "Stopped";', "{} <<")
for name in ("out", "err"):  # the two streams cli.cpp declares: read from their declaration, in no list
    plant(CLI, f"one word, {name} <<", f'{name} << "Stopped";', PLAIN.format(f"{name} <<"))
shown("QTextStream", "STREAMS", CLI, '{}(to) << "Stopped";', "{} <<")
shown("qDebug qInfo qWarning qCritical", "STREAMS", CLI, '{}() << "Stopped";', "{} <<")

FORMS.append(("a new folder src/more", [("src/more/new.cpp", f'void f() {{ err << i18nc("@info", "{NEW}"); }}\n')], READ.format("i18nc")))
FORMS.append(("a new folder kcm/ui/more", [("kcm/ui/more/New.qml", f'Item {{ Label {{ text: "{NEW}" }} }}\n')], PLAIN.format("text:")))
FORMS.append(("a kind of file it does not know", [("kcm/ui/New.ui", "<ui/>\n")], "a kind of file this check does not know"))

# the files a desktop reads without the catalogue (make-po.py --check)
plant("data/sparkystereothrow.notifyrc", "a new notification", "\n[Event/new]\nName=A new shown event\nAction=Popup\n", "[Event/new] Name is read by a person and is not in the table")
plant("data/org.sparky.throw.desktop.in", "a new key of the desktop entry", "GenericName=A new shown name\n", "[Desktop Entry] GenericName is read by a person and is not in the table")
UNKNOWN_KEY = "{} is a key this tool does not know"
for name, line in (("X-Sparky-Hint", '"X-Sparky-Hint": "A new shown sentence",'), ("ExtraInformation", '"ExtraInformation": "A new shown sentence",'), ("Hints", '"Hints": ["A new shown sentence"],'), ("More", '"More": {"Icon": "x"},')):
    plant("kcm/kcm_sparkystereo_throw.json", f"a new plain key of the page's JSON, {name}", "        " + line, UNKNOWN_KEY.format(name))
plant("data/sparkystereothrow.notifyrc", "a new plain key of the notifications", "\n[Event/new]\nHint=A new shown event\n", UNKNOWN_KEY.format("Hint"))
plant("data/org.sparky.throw.desktop.in", "a new plain key of the desktop entry", "X-Sparky-Hint=A new shown name\n", UNKNOWN_KEY.format("X-Sparky-Hint"))
plant("kcm/kcm_sparkystereo_throw.json", "a new key of the page's JSON", '        "Comment": "A new shown sentence",', "[KPlugin] Comment is read by a person and is not in the table")
# the same files as their readers read them: a key beside another on its line, with a space before its sign, or given twice
PAGE_FILE, TWICE_IN, SAYS = "kcm/kcm_sparkystereo_throw.json", "[{}] {} is given twice", "[{}] {} says \"A new shown sentence\", which is not what the table gives"
ICON, SAID = '"Icon": "video-display",', '"A new shown sentence"'
for name, text, says in (("the page's Description again, behind the Icon", f'{ICON} "Description": {SAID},', TWICE_IN.format("KPlugin", "Description")),
                         ("the page's Name again, a space before the colon", f'"Name" : {SAID},\n        {ICON}', TWICE_IN.format("KPlugin", "Name")),
                         ("the page's Name again, an escape in its key", f'"\\u004eame": {SAID},\n        {ICON}', TWICE_IN.format("KPlugin", "Name")),
                         ("the page's German Name, behind the Icon", f'{ICON} "Name[de]": {SAID},', SAYS.format("KPlugin", "Name[de]")),
                         ("a machine's key given twice", f"{ICON} {ICON}", TWICE_IN.format("KPlugin", "Icon")),
                         ("a key of a list's object, on one line", f'{ICON} "FormFactors": [{{"Comment": {SAID}}}],', "[KPlugin|FormFactors] Comment is read by a person and is not in the table")):
    FORMS.append(("the page's JSON: " + name, [(PAGE_FILE, (ICON, text))], says))
FORMS.append(("the page's JSON: its keywords, behind another key", [(PAGE_FILE, ('"X-KDE-Weight": 70', f'"X-KDE-Weight": 70, "X-KDE-Keywords[de]" : {SAID}'))], TWICE_IN.format("", "X-KDE-Keywords[de]")))
FORMS.append(("the page's JSON: no JSON", [(PAGE_FILE, ('"X-KDE-Weight": 70', '"X-KDE-Weight": 70,,'))], "this is no JSON"))
# what the file's reader does not see as a line of its own, and a file that cannot be read: named, never passed and never a traceback
JSON_FILE, NOTIFY = "kcm/kcm_sparkystereo_throw.json", "data/sparkystereothrow.notifyrc"
INSIDE = "a carriage return inside the line"
for name, where, change, says in (("a carriage return inside Icon=", ENTRY, ("Icon=video-display", "Icon=video-display\r#x"), INSIDE), ("Name behind a comment's carriage return", ENTRY, ("Name=Throw\n", "# a note\rName=Throw\n"), INSIDE),
                                  ("a carriage return at the end of the file", ENTRY, "# a note\r", INSIDE), ("a carriage return in the .json", JSON_FILE, ('"KPlugin": {', '"KPlugin":\r{'), INSIDE),
                                  ("a carriage return in a catalogue", "po/de/sparky-stereo-throw.po", "\r", INSIDE), ("a byte that is not UTF-8 in a comment", NOTIFY, b"# caf\xe9\n", "a byte that is not UTF-8 (0xe9)"),
                                  ("a byte that is not UTF-8 in the .json", JSON_FILE, b"\xe9\n", "a byte that is not UTF-8 (0xe9)")):
    old = open(os.path.join(RECIPE, where), "rb").read()
    before = change[0] if isinstance(change, tuple) else AT.get(where)
    n = (old[:old.index(before.encode())] if before else old).count(b"\n") + 1
    FORMS.append((f"{where}: {name}", [(where, change)], f"FAIL {where.removeprefix('po/')}:{n}: {says}"))
for where, first in ((JSON_FILE, "{\n    \"KPlugin\""), (ENTRY, "[Desktop Entry]\n"), (NOTIFY, "[Global]\n")):
    FORMS.append((f"{where}: a byte-order mark", [(where, (first, "\ufeff" + first))], f"FAIL {where}: begins with a byte-order mark"))
FORMS.append((f"{ENTRY}: lines that end as on Windows", [(ENTRY, ("Type=Application\n", "Type=Application\r\n"))], None))
for name, text, says in (("Comment = with spaces", "Comment = A new shown sentence\n", TWICE_IN.format("Desktop Entry", "Comment")), ("a space before the sign", "GenericName =A new shown name\n", "[Desktop Entry] GenericName is read by a person and is not in the table"),
                         ("a key in from the margin", "  GenericName=A new shown name\n", "[Desktop Entry] GenericName is read by a person and is not in the table"), ("a German name of its own", "Name[de] = A new shown sentence\n", SAYS.format("Desktop Entry", "Name[de]")),
                         ("a key for the shell to fill in", "Name[$e]=$HOME\n", UNKNOWN_KEY.format("Name[$e]")), ("a line that is no key", "A new shown sentence\n", "neither a key, a group nor a comment")):
    plant(ENTRY, "the desktop entry: " + name, text, says)
FORMS.append(("the desktop entry: its one Comment, spaces around the sign, changed", [(ENTRY, ("\nComment=Throws the desktop", "\nComment = Throws a new desktop"))], '[Desktop Entry] Comment says "Throws a new desktop'))
plant("data/sparkystereothrow.notifyrc", "the notifications: Name = with spaces", "\n[Event/throwEnded]\nName = A new shown event\n", TWICE_IN.format("Event/throwEnded", "Name"))
plant("data/sparkystereothrow.notifyrc", "the notifications: a new event, Name = with spaces", "\n[Event/new]\nName = A new shown event\n", "[Event/new] Name is read by a person and is not in the table")

# what may stand
plant("src/outputformat.cpp", "an allow-listed literal in its file", 'static const QString again = QStringLiteral("side by side");\n', None)
FORMS.append(("a literal with its line in not-sentences.txt", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/cli.cpp\ta test\n')], None))
FORMS.append(("the same literal, the line of another file", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/tell.cpp\ta test\n')], PLAIN.format("err <<")))
FORMS.append(("a line of not-sentences.txt that names nothing", [("po/tools/not-sentences.txt", '"No such words"\tsrc/cli.cpp\ta test\n')], "names nothing in src/cli.cpp"))
FORMS.append(("a line of not-sentences.txt with no reason", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/cli.cpp\t\n')], "not a literal, a file and a reason"))
plant(SERVICE, "a state word compared", 'const bool said = id == QStringLiteral("failed");', None)


# what is passed over, each with its words in the header's list
def over(where, says, text):
    name = f"passed over, in the header: {says} | {(text if isinstance(text, str) else text[1]).strip()[:60]!r}"
    PASSED[name] = says
    plant(where, name, text, None)


for where, says, text in (
        (SERVICE, 'return QStringLiteral("Unavailable")', 'if (!device) { return QStringLiteral("Unavailable"); }'),
        (PAGE, "text: word()", 'function word() { return "Stopped" }\n text: word()'),
        (CLI, "kept first in a variable", 'const QString w = QStringLiteral("Stopped"); err << w;'),
        (CLI, "when a ?: chooses it there", 'const QString w = ok ? QStringLiteral("Stopped") : QStringLiteral("Running"); err << w;'),
        (SERVICE, '"Failed: %1"', 'if (!device) { return QStringLiteral("Failed: %1").arg(id); }'), (CLI, '"not-found"', 'show("not-found");'),
        (CLI, '"Failed:%1"', 'show("Failed:%1");'), (CLI, '"5 seconds"', 'show("5 seconds");'), (CLI, '"Audio/Video"', 'show("Audio/Video");'), (CLI, 'a unit of one letter, "%1 s"', 'show("%1 s");'),
        (PAGE, 'stands right behind a ")"', f'onClicked: {{ if (ok) /a:\\//.test(url) && show("{NEW}") }}'),
        (CLI, "const QString w = v; err << w;", f'const char *const v = "Starting…"; err << i18nc("@info:status a Throw is being set up", v); const QString w = v; err << w;'),
        (SERVICE, "or a call that is not in the lists", f'const char *const v = "Starting…"; show(i18nc("@info:status a Throw is being set up", v)); show(v);'),
        (SERVICE, "plan.error.message", "m_error = plan.error.message;"), (SERVICE, "plan.error.english()", "m_error = plan.error.english();"),
        (CLI, "a list of languages named at run time in toString(domain())", f"err << ki18nc({IN_TABLE}).toString(languages());"), (CLI, "toString(domain())", f"err << ki18nc({IN_TABLE}).toString(domain());"),
        ("CMakeLists.txt", "one inside if(FALSE) counts as set", ("add_definitions(-DTRANSLATION_DOMAIN=\\\"sparky-stereo-throw\\\")", "if(FALSE)\nadd_definitions(-DTRANSLATION_DOMAIN=\\\"sparky-stereo-throw\\\")\nendif()")),
        ("CMakeLists.txt", "a name put together by string(APPEND ...)", 'set(X TRANSLATION)\nstring(APPEND X _DOMAIN=\\"kde\\")\nadd_compile_definitions(${X})\n'),
        ("src/CMakeLists.txt", "a header given by -include", "add_compile_options(-include domain.h)\n"),
        ("src/CMakeLists.txt", "a text put into a source by file(WRITE ...)", 'file(WRITE ${CMAKE_BINARY_DIR}/words.h "#define W \\"A new shown sentence\\"")\n'), (CLI, 'QProcessEnvironment\'s insert("LC_ALL", "C")', 'env.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));'),
        (CLI, "posix_spawn() with variables of its own", "posix_spawn(&pid, path, nullptr, nullptr, args, mine);"),
        (CLI, "systemctl --user set-environment", 'QProcess::execute(QStringLiteral("systemctl"), {QStringLiteral("--user"), QStringLiteral("set-environment"), QStringLiteral("LANG=C")});'),
        (CLI, "D-Bus's UpdateActivationEnvironment", 'bus.call(QStringLiteral("UpdateActivationEnvironment"), QVariant::fromValue(QMap<QString, QString>{{QStringLiteral("LANG"), QStringLiteral("C")}}));'),
        (CLI, "KConfig's plasma-localerc", 'KConfigGroup(KSharedConfig::openConfig(QStringLiteral("plasma-localerc")), QStringLiteral("Translations")).writeEntry("LANGUAGE", "en");'),
        ("debian/sparky-stereo-throw.postinst", "which may write /etc/default/locale", "#!/bin/sh\necho LANG=C > /etc/default/locale\n"),
        ("CMakeLists.txt", "ki18n_install(po) commented out", ("ki18n_install(po)", "# ki18n_install(po)")),
        (CLI, "installTranslator()", "QCoreApplication::installTranslator(&words);"), (CLI, 'QLocale("en_US")', 'err << QLocale(QStringLiteral("en_US")).toString(1234.5);'), (CLI, "QLocale::c()", "err << QLocale::c().toString(date);"),
        (PAGE, 'in QML Qt.locale("C")', 'property string when: Number(1234.5).toLocaleString(Qt.locale("C"), "f", 1)'),
        (UNIT_FILE, "a program named in Exec= or ExecStart=", (UNIT_LINE, "ExecStart=/usr/libexec/start-it @KDE_INSTALL_FULL_LIBEXECDIR@")),
        ("debian/rules", "a line that debian/rules or CMake writes into a unit", "\nexecute_after_dh_auto_install:\n\tsed -i 's/^Type=/Environment=LANG=C\\nType=/' debian/tmp/usr/lib/systemd/user/*.service\n"),
        (CLI, '"No_television_was_found" with replace()', "show(QString(\"No_television_was_found\").replace(u'_', u' '));"), (PAGE, '"No&nbsp;television&nbsp;found"', 'displayText: "No&nbsp;television&nbsp;found"'),
        (PAGE, 'label["text"] = "Stopped"', 'onClicked: { label["text"] = "Stopped" }'), (PAGE, 'Binding { property: "text"; value: "Stopped" }', 'Binding { target: label; property: "text"; value: "Stopped" }'),
        ("src/CMakeLists.txt", 'a text given as -DWORDS="..."', f'add_definitions(-DWORDS="{NEW}")\n'),
        ("kcm/throwkcm.cpp", 'addItem("Automatic")', 'box->addItem(QStringLiteral("Automatic"));'), ("kcm/throwkcm.cpp", 'addAction("Stop")', 'menu->addAction(QStringLiteral("Stop"));'),
        (SERVICE, "or of a notification", 'auto a = notification->addAction(QStringLiteral("Stop"));'),
        ("kcm/throwkcm.cpp", 'new QLabel("Stopped")', 'auto l = new QLabel(QStringLiteral("Stopped"));'), (CLI, 'std::println("Stopped")', 'std::println("Stopped");'),
        ("kcm/throwkcm.cpp", 'QStringList{"Automatic"}', 'box->addItems(QStringList{QStringLiteral("Automatic"), QStringLiteral("Largest")});'),
        (CLI, "const char *const T[]", 'static const char *const T[] = {"Stopped", "Running"};'), (PAGE, 'model: ["Automatic"]', 'model: ["Automatic", "Largest", "Smallest"]'),
        (PAGE, 'ListElement { name: "Automatic" }', 'ListElement { name: "Automatic" }'), (PAGE, 'displayText: "Automatic"', 'displayText: "Automatic"'),
        (CLI, 'TR("Stopped")', 'show(TR("Stopped"));'), (CLI, 'say("Stopped")', 'say("Stopped");'),
        (CLI, "an enum's by valueToKey()", "err << QMetaEnum::fromType<ThrowSession::State>().valueToKey(1);"), (PAGE, "Object.keys({Stopped: 1})[0]", "text: Object.keys({Stopped: 1})[0]"),
        (CLI, 'ThrowKcm::tr("Stopped")', 'show(ThrowKcm::tr("Stopped"));'), (CLI, 'KLocalizedString::i18nfoo("Stopped")', 'show(KLocalizedString::i18nfoo("Stopped"));'),
        (SESSION, "the {} of fail()", 'fail(CtxDevice, QStringLiteral("%1 refused the stream: %2"), {m_device.name, QStringLiteral("Stopped")}, QString());'),
        (SESSION, "the arguments of i18nc() after its text", 'm_said = i18nc("@info:status a Throw runs; %1 is the Cast device\'s name", "Throwing to %1.", QStringLiteral("somebody"));'),
        (CLI, 'a literal that begins with "@"', 'err << "@home is where a new shown sentence is.";'), (CLI, '"<a device on this network>"', 'show("<a device on this network>");'),
        (PAGE, "a sentence inside ${...}", 'text: `${ok ? "A new shown sentence" : "Another one shown"}`'), (CLI, "a digit separator, 1'000", f"const int n = 1'000; err << \"{NEW}\" << '\\n';"),
        (CLI, "a text of not-sentences.txt in another place", 'setText(QStringLiteral("throwing\\n"));'), (SESSION, "a text of not-sentences.txt in another place", 'm_said = QStringLiteral("nothing");'),
        (SESSION, "the same English as the call's own sentence", 'fail(CtxDevice, QStringLiteral("%1 refused the stream: %2"), {m_device.name}, QStringLiteral("%1 refused the stream: %2"));'),
        ("src/tell.cpp", "in a function of HANDED_ON", 'KLocalizedString other = ki18nc("@info", someText);'),
        (SERVICE, "the program's log lines", f'qCInfo(THROW) << "{NEW}" << (id.isEmpty() ? "with no" : "with one");')):
    over(where, says, text)


def held():
    """(good, line) of what the forms owe to check-sources.py: a form for each name it knows and each line of its header's list"""
    path = os.path.join(RECIPE, "po", "tools", "check-sources.py")
    spec = importlib.util.spec_from_file_location("check_sources", path)
    check = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(check)
    for group, names in HELD.items():
        without = sorted(set(getattr(check, group)) - names)
        yield not without, f"each name of {group} has a form of its own" + (f"; without one: {', '.join(without)}" if without else f" ({len(names)})")
    header = open(path, encoding="utf-8").read()
    count = re.search(r"plants (\d+) forms: this check stops at (\d+), (\d+) are known to pass and (\d+) are allowed", header)
    allowed = sum(1 for f in FORMS if f[2] is None) - len(PASSED)
    are = (len(FORMS), len(FORMS) - len(PASSED) - allowed, len(PASSED), allowed)
    yield bool(count) and tuple(int(n) for n in count.groups()) == are, "the header's counts are those of the forms (%d forms: %d stop, %d known to pass, %d allowed)" % are + (f"; it says {count[0]}" if count else "")
    head = re.search(r"# What this check is known NOT to see.*?\n(#   - .*?)\n# Nor ", header, re.S)
    listed = [" ".join(x.replace("\n#", " ").split()) for x in ("\n" + head[1]).split("\n#   - ")[1:]] if head else []
    missing = [f"not in the header's list: {says}" for says in PASSED.values() if not any(says in x for x in listed)]
    missing += [f"no form for: {x}" for x in listed if not any(says in x for says in PASSED.values())]
    yield bool(listed) and not missing, f"the header's list of what is not seen and the forms passed over are the same ({len(listed)} lines, {len(PASSED)} forms)" + "".join("; " + m for m in missing)


def run(form):
    name, texts, says = form
    with tempfile.TemporaryDirectory() as at:
        for part in ("src", "kcm", "data", "po", "debian"):
            shutil.copytree(os.path.join(RECIPE, part), os.path.join(at, part))
        shutil.copy(os.path.join(RECIPE, "CMakeLists.txt"), at)
        checks = ["check-sources.py"]
        for where, text in texts:
            path = os.path.join(at, where)
            if not os.path.exists(path):
                os.makedirs(os.path.dirname(path), exist_ok=True)
                open(path, "w").close()
            elif where.startswith(("data/", "po/")) or where == "kcm/kcm_sparkystereo_throw.json":
                checks = ["make-po.py", "check-sources.py"]
            old, marker = open(path, "rb").read(), AT.get(where)
            if isinstance(text, tuple):  # what stands there, and what takes its place
                marker, text = text
                assert old.count(marker.encode()) == 1, (where, marker)
                new = old.replace(marker.encode(), text.encode())
            else:
                text = text if isinstance(text, bytes) else text.encode()
                assert marker is None or marker.encode() in old, (where, marker)
                new = old + text if marker is None else old.replace(marker.encode(), text + b"\n" + marker.encode(), 1)
            open(path, "wb").write(new)
        for check in checks:  # the first that stops
            command = [sys.executable, "-B", os.path.join(at, "po", "tools", check)] + (["--check"] if check == "make-po.py" else [at])
            r = subprocess.run(command, capture_output=True, text=True)
            if r.returncode:
                break
    lines = [x for x in r.stdout.splitlines() if x.startswith("FAIL")]
    if says is None:
        good, seen = r.returncode == 0, "STOPPED" if r.returncode else "OVER" if name in PASSED else "passes"
    else:
        hit = [x for x in lines if says in x]
        good, seen, lines = r.returncode != 0 and bool(hit), "SEEN" if hit and r.returncode else "MISSED" if not r.returncode else "OTHER", hit or lines
    return good, f"{'PASS' if good else 'FAIL'} {seen:7}{name} | {check} exit {r.returncode} | {(lines or r.stderr.strip().splitlines()[-1:] or [''])[0][:170]}"


with concurrent.futures.ThreadPoolExecutor(min(int(os.environ.get("WORDS_JOBS", 8)), os.cpu_count() or 1)) as pool:
    results = list(pool.map(run, FORMS))
owed = [(good, f"{'PASS' if good else 'FAIL'} {line}") for good, line in held()]
for _, line in results + owed:
    print(line)
bad = sum(1 for good, _ in results + owed if not good)
allowed = sum(1 for f in FORMS if f[2] is None) - len(PASSED)
print(f"RESULT: {'FAIL' if bad else 'PASS'} ({len(results)} forms: {len(results) - len(PASSED) - allowed} stop, {len(PASSED)} known to pass, in the header, {allowed} allowed; {bad} not as expected)")
sys.exit(min(bad, 100))
