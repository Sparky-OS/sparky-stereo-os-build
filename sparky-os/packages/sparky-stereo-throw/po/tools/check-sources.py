#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# tests/words-forms.py plants 694 forms: this check stops at 608, 66 are known to pass and 20 are allowed. The 66 are in the list
# below. It is no proof that every shown text was found: a form nobody planted may pass. Whoever finds one plants it there and
# stops it here, or adds its line to the list.
# It holds the sentences the code shows to the table (strings.py) with their contexts, and the table to the code. The
# sources (src and kcm, their sub-folders too) are read as tokens, so a sentence split over several literals, held in a
# variable first, chosen by a ?: or handed on by a function's parameter is seen as well as one written inside the call.
# Read are:
#   every call of KI18n's family with a context: i18nc, i18ndc, i18ncp, i18ndcp and their k, x, kx, kl and klx forms (of a
#   plural form both sentences), in C++ and QML;
#   every pair CONTEXT, TEXT in an argument or initialiser list whose context starts with "@", in a place that translates it:
#   PAIR_CALLS below (fail(), Tell::failure(), Tell::words()), Said{} and what is declared as a Said or a list of them.
# The catalogue a call reads (its domain): a call of the d forms names it itself, and any other than this package's
# (sparky-stereo-throw) is a fault, and so is one given by withDomain() or toString(). A C++ call without the d takes
# TRANSLATION_DOMAIN: one add_definitions() of the first CMakeLists.txt sets it, and any other line that names it there, in another
# CMakeLists.txt or .cmake file of the package, in a file one of them includes, in debian/rules or in a source is a fault, and so
# is a definition whose name is put together (-D${D}_DOMAIN). A QML call without the d takes the domain of the program that
# opened the page, never this package's, so it is a fault. Whether that program then finds the installed catalogue is not
# checked here.
# A fault, by name:
#   a call of the family without a context, with another domain or, in QML, with none, a name of the family this check does not
#   know, a name of it that is not called, and Qt's own family (tr, qsTr, qsTranslate, QT_TR_NOOP and the rest) or gettext's:
#   their words never reach this catalogue;
#   what shows the English of a sentence that has its translation, or takes the language from the person: untranslatedText(),
#   toString() with a list of languages, withLanguages(), setLanguages(), and what changes the settings KI18n and Qt read the
#   language from:
#     qputenv(), setenv(), putenv(), qunsetenv(), unsetenv() and GLib's g_setenv() and g_unsetenv() of LANG, LANGUAGE, a variable
#     LC_... or XDG_DATA_DIRS (the folders the catalogues are looked for in), its name written there or held in a variable, and of
#     a name this check cannot follow; clearenv();
#     environ, all of the variables at once, but where it is declared or handed on whole to a program that is started;
#     execle(), execve(), execvpe(), fexecve() and execveat() with other variables than environ: this program goes on with those;
#     setlocale(), uselocale() and std::locale::global(), but for "", which is the person's own: under "C" KI18n gives English;
#     QLocale::setDefault(), but for QLocale::system(): the sentences stay, their numbers and dates change language;
#     Qt.uiLanguage in QML and setUiLanguage(): the language of Qt's own words, on the page for the whole of System Settings;
#     KLocalizedString::setApplicationDomain() with another catalogue: a call that names none reads it, though not ours, whose
#     domain is compiled in;
#     each of these functions named and not called, by a pointer, a macro or a using; std::locale and QLocale are followed through
#     a using, a typedef or a #define of the same file;
#   the same in a systemd unit, a D-Bus service file or a desktop entry of src, kcm, data and debian: an Environment=,
#   UnsetEnvironment= or Exec...= line that names one of those variables, one that starts a program with none of the person's
#   variables (env -i) or gives env its options in one text (env -S), an Environment= that CMake fills in (@...@), and every
#   EnvironmentFile=, which is not read here; one of those variables set in a file of environment.d; and in debian any other file,
#   a script or a file of variables, that names one but to read it ("$LANG") or holds env -i or env -S (not debian/sparky-lean-toolkit,
#   the edition's build tool, which the build puts into the source and no package installs);
#   a call whose context or text cannot be followed to a literal, a quote with no pair, an escape this check cannot decode, a
#   macro that makes a text of what it is given (#x, QT_STRINGIFY), and a file that is not UTF-8;
#   a pair in a place that is not known to translate it, and a variable whose sentence is translated and also shown as it is;
#   a literal of two or more words anywhere that no such call or pair reads, but for the program's log (qCDebug, qCInfo,
#   qCWarning, qCCritical);
#   a literal of one word, or of a unit of one letter ("%1 s"), in a place that shows it to a person (SHOWN_*, STREAMS and
#   the streams the sources declare, QML_SHOWN below);
#   a kind of file under src or kcm it does not know, a .json there or a file in data that make-po.py does not hold to the
#   table, and a sentence of the table no source shows.
# A literal that is no sentence (a protocol's words, a state word a script reads, a log line made before it is logged) stands
# in not-sentences.txt with its file and the reason. That line excuses the text anywhere in the file it names, also where a
# person would read it. A line there that names nothing in the sources is a fault too.
# What this check is known NOT to see, so its "0 missing" says nothing about it. Each form is planted by tests/words-forms.py as
# "passed over, in the header", which fails when this list and the planted ones that pass are not the same:
#   - one word returned by a function: return QStringLiteral("Unavailable"), or in QML text: word();
#   - one word kept first in a variable, a member or a property that is not in the lists below, also when a ?: chooses it there;
#   - one word joined to a placeholder, "Failed: %1" or "Failed:%1", to a number, "5 seconds", or to another word by a hyphen or
#     a slash, "not-found", "Audio/Video", and a unit of one letter, "%1 s", outside the places of the lists;
#   - one word given to a call that is not in SHOWN_CALLS: addItem("Automatic"), addAction("Stop") of a menu or of a
#     notification, new QLabel("Stopped"), std::println("Stopped");
#   - one word in a list or a table: QStringList{"Automatic"}, const char *const T[], and QML's model: ["Automatic"] and
#     ListElement { name: "Automatic" };
#   - one word given to a QML property that is not in QML_SHOWN: displayText: "Automatic";
#   - one word through a macro or a function of ours: TR("Stopped"), say("Stopped");
#   - one word that is a name in the code, shown by asking for the name: an enum's by valueToKey(), a key's by
#     Object.keys({Stopped: 1})[0];
#   - one word through a translation behind a class of ours or KI18n's: ThrowKcm::tr("Stopped"),
#     KLocalizedString::i18nfoo("Stopped");
#   - one word as an argument put into a translated sentence: the {} of fail(), the arguments of i18nc() after its text;
#   - a literal that begins with "@", which is taken for a context;
#   - words between < and >, which are taken for a tag: "<a device on this network>";
#   - a sentence inside ${...} of a QML template literal;
#   - a sentence between a digit separator, 1'000, and the next ' of its line;
#   - in QML, a sentence after a regular expression that ends in an escaped slash or holds /* and stands right behind a ")":
#     if (ok) /a:\//.test(x);
#   - a sentence that is translated in one place and also handed on as it is through a second variable or a call that is not in
#     the lists: const QString w = v; err << w;
#   - a kept pair shown by its parts and not translated: plan.error.message, plan.error.english();
#   - a catalogue or a list of languages named at run time in toString(domain()): the same call is a date's or a number's;
#   - what a CMakeLists.txt does with its lines: one inside if(FALSE) counts as set, a text given as -DWORDS="..." is not read, nor
#     a name put together by string(APPEND ...), a header given by -include or a text put into a source by file(WRITE ...);
#   - the language of another program: QProcessEnvironment's insert("LC_ALL", "C") or posix_spawn() with variables of its own, for
#     one this program starts, which is right where its output is read, and what a program named in Exec= or ExecStart= does to the
#     language before it starts this one;
#   - what changes the language of later starts or of the whole session, by words this check takes for any other text: systemctl
#     --user set-environment, D-Bus's UpdateActivationEnvironment, and KConfig's plasma-localerc, System Settings' own file;
#   - the same by a maintainer script (postinst and its kind), which may write /etc/default/locale: these run while the package is
#     installed, often under a language of their own, so a variable named there is no fault;
#   - ki18n_install(po) commented out: the package then has no catalogue, which its list of files shows and no source does;
#   - Qt's own words by installTranslator(), and one number or date written in a language the code names, QLocale("en_US"),
#     QLocale::c() or in QML Qt.locale("C"): the sentences stay, and a file or a protocol needs such a number;
#   - a line that debian/rules or CMake writes into a unit or an entry when the package is built;
#   - words with another sign than a space between them: "No_television_was_found" with replace(), "No&nbsp;television&nbsp;found";
#   - one word a page's script or a Binding gives to a shown property by its name: label["text"] = "Stopped",
#     Binding { property: "text"; value: "Stopped" };
#   - a text of not-sentences.txt in another place of the file its line names;
#   - the same English as the call's own sentence beside it in that call: fail()'s last argument is the sentence for the log;
#   - a KI18n call with a text made at run time in a function of HANDED_ON;
#   - the program's log lines, qCInfo() and the rest, which are English by design.
# Nor what stands outside the sources, so nothing of it can be planted:
#   a text built in another library or by another machine: D-Bus's own error texts, FFmpeg's, PipeWire's and Qt's words after
#   a colon, a television's own answers, and the Cast channel's codes ("heartbeat-lost", "ERROR") where a message shows them;
#   the words of data/devices.json (what a model name tells: "speaker group", "not in the table");
#   the keys of the notification, desktop and settings-page files. make-po.py --check reads those as their readers do, wherever a
#   key stands on its line: the .json by a JSON parser, the other two by the Desktop Entry rules (spaces around "=" belong to
#   nothing). A key a person reads (its READ_KEYS: Name, GenericName, Comment, Description, Keywords, X-KDE-Keywords) must say what
#   the table gives, any other key must be one it knows a program reads (its MACHINE_KEYS), and a key given twice in one group or a
#   line that is neither a key nor a group is a fault; what a key of MACHINE_KEYS says is not looked at, but for Exec= above;
#   the systemd unit's Description, the package's description, its manual page and its README;
#   a file of words in another folder than src, kcm and data.
# Usage: check-sources.py [RECIPE_DIR] [--list]; exit status: the number of faults, at most 100.
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
RECIPE = ARGS[0] if ARGS else os.path.join(HERE, "..", "..")
DOMAIN = "sparky-stereo-throw"
CPP, QML = (".cpp", ".cc", ".cxx", ".c", ".h", ".hpp"), (".qml", ".js", ".mjs")
OTHER = ("CMakeLists.txt", ".json", ".qrc", "qmldir")  # no words of a program, or read by make-po.py

# file, function: the call translates what it was given, and whoever gave it is read at its own place (the device
# table's generation words, data/devices.json, are the table's own business: strings.py says which are names)
HANDED_ON = {("src/tell.cpp", "translated"), ("src/codecs.cpp", "translated"), ("src/daemon.cpp", "words")}
KI18N = re.compile(r"(?:k|x|kx|kl|klx)?i18n(d?)(c?)(p?)$")
FAMILY = re.compile(r"[a-z]{0,4}i18n\w*$|I18NC?_?\w*$|trUtf8$|translate$|tr$|qsTr\w*$|qtTr\w*$|QT_TR\w*$|\w*gettext\w*$|(?:NC|[NQC])?_$")
# who translates a pair CONTEXT, TEXT it is given: these calls, and a list that becomes a Said (codecs.h); in any other place
# the pair is two plain texts
PAIR_CALLS, PAIR_TYPE = {"fail", "failure", "words", "translated"}, "Said"
KEYWORDS = {"return", "else", "case", "throw", "co_return", "co_yield"}  # before "::" they are no class
DATA = {"devices.json", "org.sparky.Throw.service.in", "sparky-stereo-throw.service.in"}  # and the files of strings.py, FILES
DEVICE_WORDS = {"generation": "@info a Cast model's generation, from the device table", "short": "@info a Cast model in a few words, from the device table"}
LOG = {"qCDebug", "qCInfo", "qCWarning", "qCCritical"}
# the places that show a person what they are given: a call and its first argument that is shown, a name that is assigned
# (also behind . or ->), a key of an answer the page or the command shows, a stream, a property of the page
SHOWN_CALLS = {"fail": 0, "failed": 0, "failure": 1, "words": 0, "event": 1, "ended": 1, "setError": 0, "setText": 0, "setTitle": 0,
               "setToolTip": 0, "setWindowTitle": 0, "setLabel": 0, "setPlaceholderText": 0, "setStatusTip": 0, "setWhatsThis": 0,
               "sendErrorReply": 1, "createErrorReply": 1, "sd_journal_send": 0, "sd_journal_print": 1, "printf": 0, "fprintf": 1,
               "puts": 0, "fputs": 0, "qDebug": 0, "qInfo": 0, "qWarning": 0, "qCritical": 0, "qFatal": 0}
SHOWN_NAMES = {"error", "said", "warning", "whyText", "m_error", "m_said", "m_warning", "m_lastError", "m_interruption"}
SHOWN_KEYS = {"error", "said", "warning", "planError", "missing", "limited", "notSaid", "words", "about"}
STREAMS = {"cout", "cerr", "clog", "QTextStream", "qDebug", "qInfo", "qWarning", "qCritical"}
QML_SHOWN = {"text", "title", "subtitle", "placeholderText", "label", "description", "explanation", "message", "informativeText",
             "caption", "tooltip", "toolTip", "helpText", "whatsThis"}  # and Accessible.name
CHANGES = {"append", "prepend", "insert", "replace", "push_back"}  # of a shown name: m_said.append("...")
WRAPPERS = {"QStringLiteral", "QString", "QLatin1String", "QLatin1StringView", "QByteArrayLiteral", "QByteArray", "fromLatin1", "fromUtf8",
            "arg", "join", "append", "prepend", "return", "String"}

TOKEN = re.compile(r'''//[^\n]*|/\*.*?\*/|(?:u8|[uUL])?R"(?P<fence>[^(\s"]*)\((?P<raw>.*?)\)(?P=fence)"(?:_\w+)?|`(?P<template>(?:[^`\\]|\\.)*)`'''
                   r'''|(?:u8|[uUL])?(?P<string>"(?:[^"\\\n]|\\.)*")(?:_\w+)?|'(?:[^'\\\n]|\\.)*'|[A-Za-z_]\w*|::|->|\d[\w.]*|\s+|.''', re.S)
# a regular expression of QML and JavaScript, where a value can begin (after any other token "/" divides)
REGEX = re.compile(r"/(?![/*])(?:[^/\\\[\n]|\\.|\[(?:[^\]\\\n]|\\.)*\])+/[a-z]*")
VALUE_AFTER = set("(,=:[!&|?{};+-*%<>~^") | {"return", "typeof", "case", "in", "of", "else"}
DEFINE = re.compile(r"^[ \t]*#[ \t]*define\b((?:\\.|[^\\\n])*)", re.M | re.S)
STREAM = re.compile(r"\b(?:QTextStream|QDebug|ostream)\s*[&*]?\s*(?!operator\b)([A-Za-z_]\w*)\s*[({;=,)]")
MAKES_TEXT = {"QT_STRINGIFY", "QT_STRINGIFY2", "Q_STRINGIFY", "STRINGIFY", "G_STRINGIFY"}  # a macro of a library that is #x
LANGUAGE = {"LANGUAGE", "LANG", "LC_ALL", "LC_MESSAGES"}  # the variables KI18n reads the person's languages from
PART = re.compile(r"LC_\w+")  # the others: a part of it, the numbers, the dates
FOLDERS = "XDG_DATA_DIRS"  # the folders KI18n looks for the catalogues in
VARIABLES = {"qputenv", "setenv", "putenv", "qunsetenv", "unsetenv", "g_setenv", "g_unsetenv"}
OWN_ENVIRONMENT = {"execle": -1, "execve": -1, "execvpe": -1, "fexecve": -1, "execveat": -2}  # which argument is the variables
# functions that can take the language: named without a call, by a pointer, a macro or a using, what they are given cannot be read
GLOBAL = {"global": "locale", "setDefault": "QLocale"}  # a function of a class that changes it for the whole program
ONLY_CALLED = VARIABLES | set(OWN_ENVIRONMENT) | {"clearenv", "setlocale", "uselocale", "setLanguages", "setApplicationDomain", "setUiLanguage"}
NAMES_LANGUAGE = re.compile(r"(?<!\w)(?:LANG|LANGUAGE|LC_[A-Z]+|XDG_DATA_DIRS)(?!\w)")
BARE_ENV = re.compile(r"(?:^|[\s/])env\s(?:.*\s)?(?:-|-[a-zA-Z]*i[a-zA-Z]*|--ignore-environment)(?:\s|$)")
SPLIT_ENV = re.compile(r"(?:^|[\s/])env\s(?:.*\s)?(?:-[i0v]*S|--split-string)")
TOOLKIT = "debian/sparky-lean-toolkit"  # put there by the build, for the build
MAINTAINER = re.compile(r"(?:^|\.)(?:preinst|postinst|prerm|postrm|config)$")
UNIT = re.compile(r"\.(?:service|socket|timer|path|target|desktop|conf)(?:\.in)?$")  # a file whose lines start a program
PUT_TOGETHER = re.compile(r"-D\w*\$\{[^}]*\}\w*|\$\{[^}]*\}\w*DOMAIN\b|\bTRANSLATION\w*\$\{[^}]*\}")
CMAKE = re.compile(r'#\[(?P<n>=*)\[.*?\](?P=n)\]|#[^\n]*|"(?:[^"\\]|\\.)*"|\\.', re.S)
OPEN, CLOSE = {"(": ")", "{": "}", "[": "]"}, {")", "}", "]"}


def literal(text):
    """the text of a "..." token, and nothing for another token"""
    return "" if text[0] != '"' or len(text) < 2 else bytes(text[1:-1], "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")


def token(m, qml):
    """a string of any spelling as one plain "..." token; what a template literal puts in is a hole"""
    if m.group("string"):
        return m.group("string")
    if qml and len(m.group(0)) > 1 and m.group(0)[0] == "'":
        return '"' + m.group(0)[1:-1].replace('"', '\\"') + '"'
    if m.group("raw") is not None or m.group("template") is not None:
        text = m.group("raw") if m.group("raw") is not None else re.sub(r"\$\{[^}]*\}", "%…", m.group("template"))
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    return m.group(0)


def contents(recipe, path, faults):
    """the text of a file; one that is not UTF-8 or cannot be opened is a fault with its name, and what can be read of it is read"""
    try:
        raw = open(os.path.join(recipe, path), "rb").read()
    except OSError as e:
        faults.append((path, f"this file cannot be opened ({e.strerror})"))
        return ""
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError as e:
        faults.append((f"{path}:{raw.count(bytes([10]), 0, e.start) + 1}", f"this file is not UTF-8 (the byte 0x{raw[e.start]:02x}), so it cannot be checked: save it as UTF-8"))
        return raw.decode("utf-8", "replace")


class Source:
    def __init__(self, name, text, streams=()):
        self.name = name
        self.qml = name.endswith(QML)
        self.streams = STREAMS | set(streams)
        self.tokens = []  # (text, line)
        self.escapes = []  # (line, why): what cannot be read
        line, at = 1, 0
        while at < len(text):
            m = TOKEN.match(text, at)
            t = m.group(0)
            last = [x for x, _ in self.tokens[-3:]]  # n++ / 2 divides: behind a name or a bracket, ++ and -- end a value
            ended = last[1:] in (["+", "+"], ["-", "-"]) and re.match(r"[\w)\]]", last[0])
            regex = REGEX.match(text, at) if self.qml and text[at] == "/" and (not last or last[-1] in VALUE_AFTER) and not ended else None
            if regex:
                m = regex
                self.tokens.append(("/regex/", line))
            elif not (t.isspace() or t.startswith("//") or t.startswith("/*")):
                t = token(m, self.qml)
                try:
                    literal(t)
                except UnicodeError:  # "\u2026", or bytes that are no UTF-8
                    self.escapes.append((line, f"an escape this check cannot decode, write the character itself: {t}"))
                    t = '""'
                self.tokens.append((t, line))
            line += m.group(0).count("\n")
            at = m.end()
        if not self.qml:
            for m in DEFINE.finditer(text):
                part = [x.group(0) for x in TOKEN.finditer(m.group(1)) if not x.group(0).isspace()]
                if any(x == "#" and re.match(r"[A-Za-z_]", y) and w != "#" for w, x, y in zip([""] + part, part, part[1:])):
                    self.escapes.append((text.count("\n", 0, m.start()) + 1, "a macro that makes a text of what it is given (#): its words cannot be read here, write them as a literal"))
        self.end = {}
        self.parent = []  # of each token, the bracket it stands in, or None
        stack = []
        for i, (t, _) in enumerate(self.tokens):
            if t in CLOSE and stack:
                self.end[stack.pop()] = i
            self.parent.append(stack[-1] if stack else None)
            if t in OPEN:
                stack.append(i)
        self.lists = list(self.read_lists())
        self.arguments = dict(self.lists)
        self.read = set()  # the literals a translation that was read is made of
        self.trail = []  # those of the expression being read
        self.followed = []  # the variables it was read through: (token, name, where the name holds: first and last token)
        self.kept = {}  # (name, first, last) of a variable that holds a translated sentence: the tokens and brackets that translate it

    def read_lists(self):
        """every bracketed list as (index of its bracket, [(start, end) of each argument])"""
        for start, end in self.end.items():
            args, at, i = [], start + 1, start + 1
            while i < end:
                t = self.tokens[i][0]
                if t in OPEN:
                    i = self.end.get(i, i)
                elif t in (",", ";"):
                    args.append((at, i))
                    at = i + 1
                i += 1
            args.append((at, end))
            yield start, args

    def before(self, at):
        """the tokens of the same bracket from the start of its argument or statement up to `at`, nested brackets left out"""
        i, start = at - 1, (self.parent[at] if self.parent[at] is not None else -1)
        got = []
        opener = {e: o for o, e in self.end.items()} if not hasattr(self, "opener") else self.opener
        self.opener = opener
        while i > start:
            t = self.tokens[i][0]
            if t in (",", ";"):
                break
            if t in CLOSE and i in opener:
                i = opener[i]
                if t == "}" and self.tokens[i - 1][0] in (")", "else", "do", "try", "const", "override", "}", ";"):
                    break  # a block that ended, not a part of this expression
                got.append(i)
            elif not (t == ":" and self.tokens[i - 1][0] in ("public", "private", "protected", "default")):
                got.append(i)
            i -= 1
        return got[::-1]

    def block(self, at):
        """the shown property whose block { ... return "..." } token `at` stands in, in QML, or an empty string"""
        up = self.parent[at]
        while up:
            before = self.tokens[up - 1][0]
            if self.tokens[up][0] != "{":
                return ""
            if before == ":" and self.tokens[up - 2][0] in QML_SHOWN:
                return self.tokens[up - 2][0]
            if before == ")":
                start = next((o for o, e in self.end.items() if e == up - 1), 0)
                if self.tokens[start - 1][0] not in ("if", "for", "while", "switch"):
                    return ""
            elif before != "else":
                return ""
            up = self.parent[up]
        return ""

    def place(self, at):
        """what the literal at token `at` is for: "log", the name of a place that shows it to a person, or None"""
        t = [x for x, _ in self.tokens]
        after = t[at + 1:at + 3] if t[at + 1:at + 2] != [")"] else t[at + 2:at + 4]
        compared = after in (["=", "="], ["!", "="])
        first, braced = True, False  # braced: the literal stands in the braces of a value, setText({"..."})
        while True:
            line = self.before(at)
            words = [t[i] for i in line]
            if any(w in LOG for w in words):
                return "log"
            if words[-2:] in (["=", "="], ["!", "="]) or first and compared:
                return None
            streams = [w for w in words if w in self.streams]
            if streams and any(words[i:i + 2] == ["<", "<"] for i in range(words.index(streams[0]), len(words))):
                return streams[0] + " <<"
            for i, w in enumerate(words):
                if w == "=" and i and words[i - 1] not in ("=", "!", "<", ">") and words[i + 1:i + 2] != ["="]:
                    n = i - 1 - (words[i - 1] == "+" and i > 1)
                    if words[n] in SHOWN_NAMES or self.qml and words[n] in QML_SHOWN:
                        return " ".join((words[n], "".join(words[n + 1:i + 1])))
                    key = [literal(x) for x in t[line[n]:self.end.get(line[n], 0)] if x[0] == '"'] if words[n] == "[" else []
                    if key and key[0] in SHOWN_KEYS:
                        return f'"{key[0]}" of an answer'
            if self.qml:
                for i in range(len(line) - 1, 0, -1):
                    if words[i] == ":" and re.match(r"[A-Za-z_]", words[i - 1]):
                        n = i - 1
                        while n > 1 and words[n - 1] == ".":
                            n -= 2
                        if n and words[n - 1] in "?+-*/%<>=&|!":
                            continue  # the ":" of a ?:, not a property's
                        if words[i - 1] in QML_SHOWN or words[max(0, i - 3):i] == ["Accessible", ".", "name"]:
                            return ("Accessible." if words[max(0, i - 3)] == "Accessible" else "") + words[i - 1] + ":"
                        if words[i - 1] == "name" and self.parent[at] and t[self.parent[at] - 1] == "Accessible":
                            return "Accessible.name:"
                        break
                if "return" in words and self.block(at):
                    return self.block(at) + ":"
            up = self.parent[at]
            if up is None:
                return None
            name = t[up - 1] if up else ""
            n = next((i for i, (a, b) in enumerate(self.arguments[up]) if a <= at < b), 0)
            key = [literal(x) for x in t[self.arguments[up][0][0]:self.arguments[up][0][1]] if x[0] == '"']
            if n and key and key[0] in SHOWN_KEYS and (t[up] == "{" or name in ("insert", "append")):
                return f'"{key[0]}" of an answer'
            # the braces behind the shown argument of fail() and words() are what is put into the sentence
            if t[up] == "(" and name in SHOWN_CALLS and (n == SHOWN_CALLS[name] if braced else n >= SHOWN_CALLS[name]):
                return name + "()"
            if name in SHOWN_NAMES and t[up] in ("(", "{"):  # QString error{"..."}
                return name + " ="
            if t[up] == "(" and name in CHANGES and t[up - 2] in (".", "->") and t[up - 3] in SHOWN_NAMES:
                return f"{t[up - 3]}.{name}()"
            given = t[self.arguments[up][0][0]:self.arguments[up][0][1]]
            if t[up] == "(" and name == "exchange" and n and given and given[-1] in SHOWN_NAMES:
                return given[-1] + " ="
            if t[up] == "(" and t[max(0, up - 3):up] == ["operator", "<", "<"] and n and self.streams & set(given):
                return given[-1] + " <<"
            if self.qml and t[up] == "[" and not re.match(r"[\w)\]]", name):  # a list written in the place, not a key of one
                at, first = up, False
                continue
            argument = t[up] == "{" and not self.qml and name in ("(", ",") and self.parent[up] is not None and t[self.parent[up]] == "("
            made = t[up] == "{" and name in WRAPPERS - {"return"} or argument  # QString{"..."}, setText({"..."})
            if t[up] == "(" and (name in WRAPPERS or not re.match(r"[A-Za-z_]", name)) or t[up] == "{" and name in ("=", "return") or made:
                at, first, braced = up, False, braced or argument
                if name in WRAPPERS and (t[up] == "(" or made):  # the expression goes on before the wrapper's name
                    at = up - 1
                    while t[at - 1] in (".", "->", "::") and re.match(r"[A-Za-z_]", t[at - 2]):
                        at -= 2
                continue
            return None

    def plain(self, allowed):
        """(line, why) of English a person is shown, or may be, without a translation; `allowed`: {(literal, file): [times used]}"""
        i = 0
        while i < len(self.tokens):
            x, line = self.tokens[i]
            if x in ('"', "`") or self.qml and x == "'":
                yield line, "a quote with no pair: the rest of the file cannot be read"
                return
            if x[0] != '"':
                i += 1
                continue
            start = i
            words = ""
            while i < len(self.tokens) and self.tokens[i][0][0] == '"':
                words += literal(self.tokens[i][0])
                i += 1
            if start in self.read or words.startswith("@"):
                continue  # translated, or a context
            told = re.sub(r"<[^>]*>", " ", words)
            many = sum(1 for w in told.split() if re.search(r"[^\W\d_]", w)) > 1
            if not re.search(r"[^\W\d_]", told):
                continue
            place = self.place(start)  # a unit of one letter counts where a place shows it
            if place == "log" or not many and place is None:
                continue
            if (words, self.name) in allowed:
                allowed[(words, self.name)].append(line)
                continue
            shown = f"shown without a translation ({place})" if place else "words with no translation and no line in not-sentences.txt"
            yield line, f"{shown}: {words}"

    def plain_too(self):
        """(line, why) of a variable whose sentence a translation reads and which is shown as it is in another place"""
        t = [x for x, _ in self.tokens]
        for (name, first, last), read in self.kept.items():
            for i in range(first, last):
                if t[i] != name or t[i - 1] in (".", "->") and t[i - 2] != "this" or any(a <= i <= b for a, b in read) or t[i + 1] == "=" and t[i + 2] != "=":
                    continue
                if t[i + 1] in ("(", "{") and re.match(r"[A-Za-z_*&>]", t[i - 1]) and t[i - 1] not in KEYWORDS:
                    continue  # where it is made: const QString name("...")
                place = self.place(i)
                if place and place != "log":
                    yield self.tokens[i][1], f"shown without a translation ({place}): the sentence of {name}, which is translated elsewhere"

    def function(self, at):
        """the function whose body holds token `at`: (name, {parameter: position}, where its body starts)"""
        best = None
        for start, end in self.end.items():
            if self.tokens[start][0] != "{" or not start < at < end:
                continue
            i = start - 1
            while i > 0 and self.tokens[i][0] in ("const", "override", "noexcept"):
                i -= 1
            opener = next((s for s, e in self.end.items() if e == i and self.tokens[s][0] == "("), None)
            if opener is None or not re.match(r"[A-Za-z_]", self.tokens[opener - 1][0]):
                continue
            name = self.tokens[opener - 1][0]
            if name in ("if", "for", "while", "switch", "catch", "connect"):
                continue
            if best is None or start < best[0]:
                parameters = {}
                for n, (a, b) in enumerate(dict(self.lists).get(opener, [])):
                    words = [t for t, _ in self.tokens[a:b] if re.match(r"[A-Za-z_]", t)]
                    if words:
                        parameters[words[-1]] = n
                best = (start, name, parameters)
        return (best[1], best[2], best[0]) if best else ("", {}, 0)

    def assigned(self, name, before, after, depth):
        """the sentences the nearest `name = ...;`, `name(...)` or `name{...}` between two places gives, or None"""
        for i in range(before - 1, after, -1):
            if self.tokens[i][0] == name and i + 1 < before:
                if self.tokens[i + 1][0] == "=":
                    end = i + 2
                    while end < len(self.tokens) and self.tokens[end][0] not in (";", ",") and self.tokens[end][0] not in CLOSE:
                        end = self.end[end] + 1 if self.tokens[end][0] in OPEN else end + 1
                    return self.texts(i + 2, end, i, depth + 1)
                if self.tokens[i + 1][0] in ("(", "{"):
                    got = self.texts(i + 2, self.end[i + 1], i, depth + 1)
                    if got is not None:
                        return got
        return None

    def handed(self, a, b, at):
        """tokens a..b are one parameter of the function around them: its callers are read at their own places"""
        name, parameters, body = self.function(at)
        word = self.tokens[a][0]
        return b - a == 1 and word in parameters and not any(
            self.tokens[i][0] == word and self.tokens[i + 1][0] == "=" for i in range(body, at))

    def texts(self, a, b, at, depth=0):
        """the sentences the expression in tokens a..b can be, or None when it cannot be read"""
        t = [x for x, _ in self.tokens[a:b]]
        if not t or depth > 4:
            return None
        if "?" in t and ":" in t:
            q = t.index("?")
            level = 0
            for i in range(q + 1, len(t)):
                level += (t[i] in OPEN) - (t[i] in CLOSE)
                if t[i] == ":" and level == 0:
                    left, right = self.texts(a + q + 1, a + i, at, depth + 1), self.texts(a + i + 1, b, at, depth + 1)
                    return None if left is None or right is None else left + right
            return None
        if all(x[0] == '"' for x in t):
            self.trail += range(a, b)
            return ["".join(literal(x) for x in t)]
        if t[0] in ("QStringLiteral", "QString", "QLatin1String", "QLatin1StringView") and len(t) > 2 and self.end.get(a + 1) == b - 1:
            return self.texts(a + 2, b - 1, at, depth + 1)
        if len(t) == 1 and re.match(r"[A-Za-z_]\w*$", t[0]):
            # the nearest assignment above it in its function, then a parameter of the function, then the file's constants
            name, parameters, body = self.function(at)
            got = self.assigned(t[0], at, body, depth)
            if got is not None or t[0] not in parameters:
                self.followed.append((a, t[0], body if got is not None else 0, self.end.get(body, len(self.tokens) - 2) if got is not None else len(self.tokens) - 2))
                return got if got is not None else self.assigned(t[0], body, 0, depth)
            got = []
            for start, args in self.lists:
                if self.tokens[start][0] == "(" and self.tokens[start - 1][0] == name and self.tokens[start - 2][0] != "::":
                    if len(args) > parameters[t[0]]:
                        one = self.texts(*args[parameters[t[0]]], start, depth + 1)
                        if one is None:
                            return None
                        got += one
            return got or None
        return None


def sources(recipe):
    """(path, extension known) of every file under src and kcm, sub-folders too"""
    for top in ("src", "kcm"):
        for folder, folders, names in os.walk(os.path.join(recipe, top)):
            folders.sort()
            for name in sorted(names):
                yield os.path.relpath(os.path.join(folder, name), recipe), name.endswith(CPP + QML), name.endswith(OTHER)


def read(recipe, allowed):
    """(found, unread): found is [(where, context, sentence, the call)], a plural's sentence is (one, many); unread is [(where, why)]"""
    found, unread, texts = [], [], {}
    for path, known, other in sources(recipe):
        if known:
            texts[path] = contents(recipe, path, unread)
        elif not other:
            unread.append((path, "a kind of file this check does not know"))
    every = "\n".join(texts.values())
    streams = set(STREAM.findall(every))  # a stream has its name in one file and is written to in another
    kept = set(re.findall(rf"\b{PAIR_TYPE}>?\s+(?:\w+::)*(\w+)\s*[;={{(]", every))  # what is a Said or a list of them: names and functions

    def translates(source, start):
        """whether the bracket at token `start` belongs to a place that translates a pair it is given"""
        t = [x for x, _ in source.tokens[max(0, start - 3):start]]
        if source.tokens[start][0] == "(":
            return t[-1:] and t[-1] in PAIR_CALLS
        return t[-1:] == [PAIR_TYPE] or t[-1:] == ["="] and t[-2] in kept or t[-1:] == ["return"] and source.function(start)[0] in kept \
            or t[-2:] == ["append", "("] and source.tokens[start - 4][0] in kept

    for path, body in texts.items():
        source = Source(path, body, streams)
        text = [t for t, _ in source.tokens]

        def take(start, contexts, sentences, call):
            """the pair was read: its literals are translated, and so is the same English beside it in the call (fail()'s last
            argument is the sentence for the log)"""
            source.read.update(source.trail)
            for a, name, first, last in source.followed:
                source.kept.setdefault((name, first, last), []).append((start, source.end[start]))
            texts = {m for s in sentences for m in (s if isinstance(s, tuple) else (s,))}
            for i in range(start, source.end[start]):
                if text[i][0] == '"' and text[i - 1][0] != '"':
                    end = i
                    while text[end][0] == '"':
                        end += 1
                    if "".join(literal(x) for x in text[i:end]) in texts:
                        source.read.update(range(i, end))
            found.extend((where, c, m, call) for c in contexts for m in sentences)

        # another name of a class: using L = std::locale, typedef QLocale L, #define L std::locale
        other = dict([(m[1], m[2]) for m in re.finditer(r"(?:\busing\s+(?=\w+\s*=)|#\s*define\s+)(\w+)\s*=?\s*(?:::)?(?:std::)?(locale|QLocale)\b", body)]
                     + [(m[2], m[1]) for m in re.finditer(r"\btypedef\s+(?:::)?(?:std::)?(locale|QLocale)\s+(\w+)", body)])

        def kind(name):
            return other.get(name, name)

        for i, name in enumerate(text):
            form = KI18N.match(name)
            where = f"{path}:{source.tokens[i][1]}"
            if name == "TRANSLATION_DOMAIN":
                unread.append((where, "TRANSLATION_DOMAIN is set in CMakeLists.txt alone"))
            if name in ("withDomain", "toString") and text[i + 1:i + 2] == ["("] and i and text[i - 1] in (".", "->"):
                a, b = source.arguments[i + 1][0]
                domain = source.texts(a, b, i + 1) if a < b else None
                if a < b and domain != [DOMAIN] and (domain or name == "withDomain"):
                    unread.append((where, f"{name}() with {'the domain ' + ' or '.join(domain) if domain else 'a domain this check cannot follow'}: the catalogue is {DOMAIN}"))
            call = text[i + 1:i + 2] == ["("]
            if name in MAKES_TEXT and call:
                unread.append((where, f"{name}() makes a text of what it is given: its words cannot be read here, write them as a literal"))
            if name == "untranslatedText" and call:
                unread.append((where, "untranslatedText() is the English sentence, whatever the person's language is"))
            if name == "setLanguages" and call:
                unread.append((where, "setLanguages() takes every sentence from the person's language"))
            if name == "withLanguages":
                unread.append((where, "withLanguages takes the sentence from the person's language"))
            if name in VARIABLES and call:
                named = source.texts(*source.arguments[i + 1][0], i + 1)
                if named is None:
                    unread.append((where, f"{name}() of a variable whose name this check cannot follow: it may be the language's"))
                for one in dict.fromkeys(x.split("=")[0] for x in named or ()):
                    if one == FOLDERS:
                        unread.append((where, f"{name}() of {one} takes every sentence from the person's language: KI18n looks for the catalogues there"))
                    if one in LANGUAGE or PART.fullmatch(one):
                        unread.append((where, f"{name}() of {one} takes {'every sentence' if one in LANGUAGE else 'a part of a sentence, a number or a date,'} from the person's language"))
            if name in ("environ", "__environ") and not source.qml:
                declared = text[max(0, i - 4):i + 2] == ["extern", "char", "*", "*", name, ";"]
                handed = any((text[a - 1] in OWN_ENVIRONMENT or text[a - 1].startswith("posix_spawn")) and (i, i + 1) == args[OWN_ENVIRONMENT.get(text[a - 1], -1)]
                             for a, args in source.arguments.items() if a and len(args) > 2)
                if not declared and not handed:
                    unread.append((where, f"{name} is all of the person's variables, the language's too: this check cannot follow what is written to it"))
            if name in OWN_ENVIRONMENT and call:
                args = source.arguments[i + 1]
                a, b = args[OWN_ENVIRONMENT[name]] if len(args) > 2 else (0, 0)
                if text[a:b] not in (["environ"], ["__environ"]):
                    unread.append((where, f"{name}() with variables of its own: the program goes on without the person's language"))
            if name in ONLY_CALLED and not call or name in GLOBAL and text[i + 1:i + 2] != ["("] and text[i - 1] == "::" and kind(text[i - 2]) == GLOBAL[name]:
                unread.append((where, f"{name} is named and not called: what it does to the person's language cannot be followed"))
            if name == "clearenv" and call:
                unread.append((where, "clearenv() takes every sentence from the person's language"))
            if call and (name in ("setlocale", "uselocale") or name == "global" and text[i - 1] == "::" and kind(text[i - 2]) == "locale"):
                given = text[i + 2:source.end.get(i + 1, i + 2)]
                own = [literal(x) for x in given if x[0] == '"'] == [""]  # "" is what the person set; nullptr and 0 only ask
                if not own and given[-1:] != ["nullptr"] and given[-1:] != ["NULL"] and given != ["0"]:
                    unread.append((where, f"{'std::locale::' * (name == 'global')}{name}() takes the sentences from the person's language: under another locale KI18n reads another catalogue, or none"))
            if name == "setDefault" and call and text[i - 1] == "::" and kind(text[i - 2]) == "QLocale" and text[i + 2:i + 5] != ["QLocale", "::", "system"]:
                unread.append((where, "QLocale::setDefault() takes the numbers and the dates from the person's language"))
            if name in ("uiLanguage", '"uiLanguage"', "setUiLanguage"):
                unread.append((where, f"{name.strip(chr(34))} takes Qt's own words from the person's language"))
            if name == "setApplicationDomain" and call and source.texts(*source.arguments[i + 1][0], i + 1) != [DOMAIN]:
                unread.append((where, f"setApplicationDomain() with another catalogue than {DOMAIN}, or with one this check cannot follow"))
            if name == "toString" and call and i and text[i - 1] in (".", "->"):
                for a, b in source.arguments[i + 1]:
                    if a < b and (text[a] in ("{", "QStringList") or b - a == 1 and re.search(rf"\bQStringList\s*[&*]?\s*{text[a]}\b", body)):
                        unread.append((where, "toString() with a list of languages takes the sentence from the person's language"))
            # behind the name of a class it is that class's own; behind "::" alone it is the same function
            if not FAMILY.match(name) or name.startswith('"') or i > 1 and text[i - 1] == "::" and re.match(r"[A-Za-z_]", text[i - 2]) \
                    and text[i - 2] not in KEYWORDS | {"QObject", "QCoreApplication"}:
                continue
            if not form:
                unread.append((where, f"{name}() is a translation this check does not know: its words never reach this catalogue"))
            elif text[i + 1:i + 2] != ["("]:
                unread.append((where, f"{name} is named and not called: what it translates cannot be followed"))
            elif not form.group(2):
                unread.append((where, f"{name}() has no context for a translator"))
            else:
                start, args = i + 1, source.arguments[i + 1]
                n = 1 if form.group(1) else 0
                last = n + (2 if form.group(3) else 1)
                domain = source.texts(*args[0], start) if n else None
                if n and domain != [DOMAIN]:
                    unread.append((where, f"{name}() with {'the domain ' + ' or '.join(domain) if domain else 'a domain this check cannot follow'}: the catalogue is {DOMAIN}"))
                elif not n and source.qml:
                    unread.append((where, f"{name}() in QML names no domain, and the page's own is not {DOMAIN}: use the form with d"))
                source.trail, source.followed = [], []
                parts = [source.texts(*args[k], start) if len(args) > k else None for k in range(n, last + 1)]
                if all(parts) and all(c.startswith("@") for c in parts[0]):
                    take(start, parts[0], [(one, many) for one in parts[1] for many in parts[2]] if form.group(3) else parts[1], name + "()")
                elif (path, source.function(start)[0]) not in HANDED_ON:
                    unread.append((where, f"{name}() with a context or a text this check cannot follow"))
        for start, args in sorted(source.lists):
            where = f"{path}:{source.tokens[start][1]}"
            if text[start] == "(" and start and KI18N.match(text[start - 1]):
                continue
            for (a, b), (c, d) in zip(args, args[1:]):
                if a == b or c == d or text[a] not in ("QStringLiteral", "QString", "QLatin1String") and text[a][0] != '"' \
                        and not (b - a == 1 and text[a][0].isalpha()):
                    continue
                if source.handed(a, b, start):
                    continue
                source.trail, source.followed = [], []
                contexts = source.texts(a, b, start)
                if not contexts or not all(x.startswith("@") for x in contexts):
                    continue
                texts = source.texts(c, d, start)
                if texts:
                    if not translates(source, start):
                        unread.append((where, f"a context and a text given to a place this check does not know to translate them: {' / '.join(texts)}"))
                    take(start, contexts, texts, text[start - 1] + "()" if text[start] == "(" else "a kept sentence")
                elif not {(path, source.function(start)[0]), (path, text[start - 1])} & HANDED_ON:
                    unread.append((where, f"[{contexts[0]}] with a text this check cannot follow"))
        unread += [(f"{path}:{line}", why) for line, why in source.escapes + list(source.plain(allowed)) + list(source.plain_too())]
    return found, unread


def not_sentences(path):
    """{(literal, file): []} of the allow list; a line is a JSON literal, the file and the reason, with a tab between"""
    allowed, faults = {}, []
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        if line.startswith("#") or not line.strip():
            continue
        parts = line.rstrip("\n").split("\t")
        if len(parts) != 3 or not parts[2].strip():
            faults.append((f"po/tools/not-sentences.txt:{n}", "not a literal, a file and a reason with a tab between them"))
            continue
        try:
            allowed[(json.loads(parts[0]), parts[1])] = []
        except ValueError:
            faults.append((f"po/tools/not-sentences.txt:{n}", "its first part is no JSON literal"))
    return allowed, faults


def words_files(recipe, table):
    """[(where, why)]: a file that can hold words for a person and that no check holds to the table"""
    faults = []
    for path, _, other in sources(recipe):
        if path.endswith(".json") and path not in table:
            faults.append((path, "a file of words that make-po.py does not hold to the table (strings.py, FILES)"))
    for folder, _, names in os.walk(os.path.join(recipe, "data")):
        for name in sorted(names):
            path = os.path.relpath(os.path.join(folder, name), recipe)
            if path not in table and path.removeprefix("data/") not in DATA:
                faults.append((path, "a file of words that make-po.py does not hold to the table (strings.py, FILES)"))
    return faults


def domain(recipe):
    """[(where, why)]: TRANSLATION_DOMAIN is set once for the whole build, by add_definitions() of the first CMakeLists.txt; a comment
    sets nothing"""
    faults, named = [], []
    files = ["CMakeLists.txt", os.path.join("debian", "rules")]
    for folder, inside, names in os.walk(recipe):
        if "CMakeCache.txt" in names:  # a build folder: what CMake wrote there comes from the files read here
            inside.clear()
            continue
        files += sorted(path for n in names if n == "CMakeLists.txt" or n.endswith(".cmake") for path in [os.path.relpath(os.path.join(folder, n), recipe)] if path not in files)
    for path in files:  # it grows by what they include
        text = contents(recipe, path, faults)
        text = CMAKE.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)) if m.group(0)[0] == "#" else m.group(0), text)
        for m in re.finditer(r"\binclude\(\s*\"?(?:\$\{\w+\}/)?([^\s\")]+)", text) if path != os.path.join("debian", "rules") else ():
            for base in (os.path.dirname(path), ""):
                more = os.path.normpath(os.path.join(base, m.group(1)))
                if more not in files and not more.startswith("..") and os.path.isfile(os.path.join(recipe, more)):
                    files.append(more)
        for m in PUT_TOGETHER.finditer(text):
            faults.append((f"{path}:{text.count(chr(10), 0, m.start()) + 1}", f"a definition whose name is put together, {m.group(0)}: it may be TRANSLATION_DOMAIN, write its name"))
        for m in re.finditer(r'(add_definitions\(\s*-D)?TRANSLATION_DOMAIN\s*=?\s*(?:\\?")?([^"\\\s)]*)', text):
            if path == "CMakeLists.txt" and m.group(1):
                named.append(m.group(2))
            else:
                faults.append((f"{path}:{text.count(chr(10), 0, m.start()) + 1}", f"TRANSLATION_DOMAIN is {m.group(2) or 'named'} here: it is set once, by add_definitions() in CMakeLists.txt"))
    if named != [DOMAIN]:
        faults.append(("CMakeLists.txt", f"TRANSLATION_DOMAIN is {' and '.join(named) or 'not set'}: the catalogue is {DOMAIN}"))
    return faults


def environment(recipe):
    """[(where, why)]: a line of a unit, a D-Bus service file or a desktop entry that starts a program in another language than the
    person's. Both kinds are KEY = VALUE, spaces around "=" part of neither; a unit's line goes on after a backslash at its end"""
    faults = []
    for top in ("src", "kcm", "data", "debian"):
        for folder, folders, names in os.walk(os.path.join(recipe, top)):
            folders.sort()
            for path in [os.path.relpath(os.path.join(folder, name), recipe) for name in sorted(names) if UNIT.search(name)]:
                text = contents(recipe, path, faults)
                for m in re.finditer(r"^[ \t]*(\w[\w-]*)[ \t]*=((?:\\\n|[^\n])*)", text, re.M):
                    key, value = m.group(1), re.sub(r"\\x([0-9a-fA-F]{2})", lambda x: chr(int(x[1], 16)), m.group(2).replace("\\\n", " "))
                    value = re.sub(r"[\\\"']", "", value)  # LC_ALL is named, however it is quoted
                    where = f"{path}:{text.count(chr(10), 0, m.start()) + 1}"
                    if NAMES_LANGUAGE.fullmatch(key):
                        faults.append((where, f"{key}= stands in a file of variables: what is started with it is taken from the person's language"))
                    if key == "EnvironmentFile":
                        faults.append((where, f"EnvironmentFile= sets variables this check does not read, and the language may be one: write them as Environment= ({value.strip()})"))
                    if not re.match(r"Environment$|UnsetEnvironment$|Exec", key):
                        continue
                    for named in dict.fromkeys(NAMES_LANGUAGE.findall(value)):
                        faults.append((where, f"{key}= names {named}: it takes the program it starts from the person's language"))
                    if key.startswith("Exec") and BARE_ENV.search(value):
                        faults.append((where, f"{key}= starts its program with none of the person's variables, the language's neither"))
                    if key.startswith("Exec") and SPLIT_ENV.search(value):
                        faults.append((where, f"{key}= gives env its options in one text (-S), which this check does not take apart: write them one by one"))
                    if key == "Environment" and "@" in value:
                        faults.append((where, f"Environment= is filled in when the package is built ({value.strip()}): this check cannot read it"))
    return faults


def scripts(recipe):
    """[(where, why)]: a script or a file of variables of debian/ that names the language, or starts a program without the person's
    variables. Not read: debian/rules, whose variables are the build's, and the maintainer scripts, which start nothing of this package,
    and the build's own tool"""
    faults = []
    for folder, folders, names in os.walk(os.path.join(recipe, "debian")):
        folders[:] = sorted(name for name in folders if os.path.relpath(os.path.join(folder, name), recipe) != TOOLKIT)
        for path in [os.path.relpath(os.path.join(folder, name), recipe) for name in sorted(names)]:
            if path in ("debian/changelog", "debian/control", "debian/copyright", "debian/rules") or UNIT.search(path) or MAINTAINER.search(path):
                continue
            for n, line in enumerate(contents(recipe, path, faults).split("\n"), 1):
                if line.lstrip().startswith("#"):
                    continue
                for named in dict.fromkeys(m.group(0) for m in NAMES_LANGUAGE.finditer(line) if not re.search(r"\$\{?$", line[:m.start()])):
                    faults.append((f"{path}:{n}", f"{named} is named in a script or a file of variables: what it starts is taken from the person's language"))
                if BARE_ENV.search(line) or SPLIT_ENV.search(line):
                    faults.append((f"{path}:{n}", "env starts a program with none of the person's variables, or with options in one text (-S) that this check does not take apart"))
    return faults


def elsewhere(recipe):
    """the sentences of the table shown from another file than a source: the device table's words, which the service translates
    where the table has them, and the subject of a kept problem, which debian/rules names"""
    def words(node):
        if isinstance(node, dict):
            for key, value in node.items():
                if key in DEVICE_WORDS and isinstance(value, str):
                    yield DEVICE_WORDS[key], value
                yield from words(value)
        elif isinstance(node, list):
            for value in node:
                yield from words(value)
    shown = set(words(json.load(open(os.path.join(recipe, "data", "devices.json"), encoding="utf-8"))))
    rules = os.path.join(recipe, "debian", "rules")
    return shown | {tuple(m.split("|", 1)) for m in re.findall(r'--subject "([^"]+)"', open(rules, encoding="utf-8").read())}


def main():
    spec = importlib.util.spec_from_file_location("strings", os.path.join(HERE, "strings.py"))
    strings = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(strings)
    table = [(c, m) for c, m, _ in strings.DAEMON + strings.PAGE]
    allowed, unread = not_sentences(os.path.join(HERE, "not-sentences.txt"))
    found, more = read(RECIPE, allowed)
    unread += more
    unread += domain(RECIPE) + environment(RECIPE) + scripts(RECIPE) + words_files(RECIPE, {place.split("|")[0] for place, *_ in strings.FILES})
    unread += [("po/tools/not-sentences.txt", f"names nothing in {name}: {words!r}") for (words, name), used in allowed.items() if not used]
    if "--list" in sys.argv:
        for where, c, m, _ in found:
            print(f"{where}\t{c}\t{m}")
    missing = [e for e in found if (e[1], e[2]) not in set(table)]
    for where, c, m, call in missing:
        print(f"FAIL {where}: {call}: not in the table: [{c}] {' / '.join(m) if isinstance(m, tuple) else m}")
    for where, why in unread:
        print(f"FAIL {where}: cannot be read: {why}" if "cannot follow" in why else f"FAIL {where}: {why}")
    shown = {(c, m) for _, c, m, _ in found} | elsewhere(RECIPE)
    dead = [e for e in dict.fromkeys(table) if e not in shown]
    for c, m in dead:
        print(f"FAIL strings.py: shown by no source: [{c}] {m}")
    print(f"{len(found)} sentences in the sources, {len(missing)} missing from the table "
          f"({len({(c, m) for _, c, m, _ in missing})} different), {len(unread)} other faults, {len(dead)} of the table shown by no source")
    return min(len(missing) + len(unread) + len(dead), 100)


if __name__ == "__main__":
    sys.exit(main())
