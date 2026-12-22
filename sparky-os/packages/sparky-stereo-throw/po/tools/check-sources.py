#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# Every sentence the code shows is in the table (strings.py) with its context, and every sentence of the table is shown. The
# sources (src and kcm, their sub-folders too) are read as tokens, so a sentence split over several literals, held in a
# variable first, chosen by a ?: or handed on by a function's parameter is seen as well as one written inside the call.
# Read are:
#   every call of KI18n's family with a context: i18nc, i18ndc, i18ncp, i18ndcp and their k, x, kx, kl and klx forms (of a
#   plural form both sentences), in C++ and QML;
#   every pair CONTEXT, TEXT in an argument or initialiser list whose context starts with "@": fail(), Tell::failure(),
#   Tell::words(), Said{} and the kept failures.
# The catalogue a call reads (its domain): a call of the d forms names it itself, and any other than this package's
# (sparky-stereo-throw) is a fault; a C++ call without the d takes TRANSLATION_DOMAIN, which is read in CMakeLists.txt; a QML
# call without the d takes the domain of the program that opened the page, never this package's, so it is a fault. Whether that
# program then finds the installed catalogue is not checked here.
# A fault, by name:
#   a call of the family without a context, with another domain or, in QML, with none, a name of the family this check does not
#   know, a name of it that is not called, and Qt's own family (tr, qsTr, qsTranslate, QT_TR_NOOP and the rest) or gettext's:
#   their words never reach this catalogue;
#   a call whose context or text cannot be followed to a literal, a quote with no pair, and an escape this check cannot decode;
#   a literal of two or more words anywhere that no such call or pair reads, but for the program's log (qCDebug, qCInfo,
#   qCWarning, qCCritical);
#   a literal of one word in a place that shows it to a person (SHOWN_*, STREAMS, QML_SHOWN below);
#   a kind of file under src or kcm it does not know, and a sentence of the table no source shows.
# A literal that is no sentence (a protocol's words, a state word a script reads, a log line made before it is logged) stands
# in not-sentences.txt with its file and the reason. That line excuses the text anywhere in the file it names, also where a
# person would read it. A line there that names nothing in the sources is a fault too.
# What this check does NOT see, so its "0 missing" says nothing about it. Each form is planted by tests/words-forms.py as
# "passed over, in the header", which fails when this list and what is passed over are not the same:
#   - one word returned by a function: return QStringLiteral("Unavailable"), or in QML text: word();
#   - one word kept first in a variable, a member or a property that is not in the lists below, also when a ?: chooses it there;
#   - one word joined to a placeholder, "Failed: %1", or to another by a hyphen, "not-found", outside the places of the lists;
#   - one word given to a call that is not in SHOWN_CALLS: addItem("Automatic"), addAction("Stop") of a menu or of a
#     notification, new QLabel("Stopped"), std::println("Stopped");
#   - one word in a list or a table: QStringList{"Automatic"}, const char *const T[], and QML's model: ["Automatic"] and
#     ListElement { name: "Automatic" };
#   - one word given to a QML property that is not in QML_SHOWN: displayText: "Automatic";
#   - one word through a macro or a function of ours: TR("Stopped"), say("Stopped");
#   - one word through a translation behind a class of ours or KI18n's: ThrowKcm::tr("Stopped"),
#     KLocalizedString::i18nfoo("Stopped");
#   - one word as an argument put into a translated sentence: the {} of fail(), the arguments of i18nc() after its text;
#   - a literal that begins with "@", which is taken for a context;
#   - words between < and >, which are taken for a tag: "<a device on this network>";
#   - a sentence inside ${...} of a QML template literal;
#   - a sentence between a digit separator, 1'000, and the next ' of its line;
#   - a text of not-sentences.txt in another place of the file its line names;
#   - the same English as the call's own sentence beside it in that call: fail()'s last argument is the sentence for the log;
#   - a KI18n call with a text made at run time in a function of HANDED_ON;
#   - the program's log lines, qCInfo() and the rest, which are English by design.
# Nor what stands outside the sources, so nothing of it can be planted:
#   a text built in another library or by another machine: D-Bus's own error texts, FFmpeg's, PipeWire's and Qt's words after
#   a colon, a television's own answers, and the Cast channel's codes ("heartbeat-lost", "ERROR") where a message shows them;
#   the words of data/devices.json (what a model name tells: "speaker group", "not in the table");
#   the keys of the notification, desktop and settings-page files: make-po.py --check holds those to the table;
#   the systemd unit's Description, the package's description, its manual page and its README.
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
FAMILY = re.compile(r"[a-z]{0,4}i18n\w*$|I18NC?_?\w*$|trUtf8$|translate$|tr$|qsTr\w*$|qtTr\w*$|QT_TR\w*$|\w*gettext\w*$|[NQC]?_$")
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
STREAMS = {"out", "err", "cout", "cerr", "QTextStream", "qDebug", "qInfo", "qWarning", "qCritical"}
QML_SHOWN = {"text", "title", "subtitle", "placeholderText", "label", "description", "explanation", "message", "informativeText",
             "caption", "tooltip", "toolTip", "helpText", "whatsThis"}  # and Accessible.name
WRAPPERS = {"QStringLiteral", "QString", "QLatin1String", "QLatin1StringView", "QByteArrayLiteral", "QByteArray", "fromLatin1", "fromUtf8",
            "arg", "join", "append", "prepend", "return", "String"}

TOKEN = re.compile(r'''//[^\n]*|/\*.*?\*/|(?:u8|[uUL])?R"(?P<fence>[^(\s"]*)\((?P<raw>.*?)\)(?P=fence)"(?:_\w+)?|`(?P<template>(?:[^`\\]|\\.)*)`'''
                   r'''|(?:u8|[uUL])?(?P<string>"(?:[^"\\\n]|\\.)*")(?:_\w+)?|'(?:[^'\\\n]|\\.)*'|[A-Za-z_]\w*|::|->|\d[\w.]*|\s+|.''', re.S)
OPEN, CLOSE = {"(": ")", "{": "}", "[": "]"}, {")", "}", "]"}
WORD = re.compile(r"[^\W\d_]{2}")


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


class Source:
    def __init__(self, name, text):
        self.name = name
        self.qml = name.endswith(QML)
        self.tokens = []  # (text, line)
        self.escapes = []  # (line, why)
        line = 1
        for m in TOKEN.finditer(text):
            t = m.group(0)
            if not (t.isspace() or t.startswith("//") or t.startswith("/*")):
                t = token(m, self.qml)
                try:
                    literal(t)
                except UnicodeError:  # "\u2026", or bytes that are no UTF-8
                    self.escapes.append((line, f"an escape this check cannot decode, write the character itself: {t}"))
                    t = '""'
                self.tokens.append((t, line))
            line += m.group(0).count("\n")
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

    def place(self, at):
        """what the literal at token `at` is for: "log", the name of a place that shows it to a person, or None"""
        t = [x for x, _ in self.tokens]
        after = t[at + 1:at + 3] if t[at + 1:at + 2] != [")"] else t[at + 2:at + 4]
        compared = after in (["=", "="], ["!", "="])
        first = True
        while True:
            line = self.before(at)
            words = [t[i] for i in line]
            if any(w in LOG for w in words):
                return "log"
            if words[-2:] in (["=", "="], ["!", "="]) or first and compared:
                return None
            streams = [w for w in words if w in STREAMS]
            if streams and any(words[i:i + 2] == ["<", "<"] for i in range(words.index(streams[0]), len(words))):
                return streams[0] + " <<"
            for i, w in enumerate(words):
                if w == "=" and i and words[i - 1] not in ("=", "!", "<", ">") and words[i + 1:i + 2] != ["="] \
                        and (words[i - 1] in SHOWN_NAMES or self.qml and words[i - 1] in QML_SHOWN):
                    return words[i - 1] + " ="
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
                        break
            up = self.parent[at]
            if up is None:
                return None
            name = t[up - 1] if up else ""
            n = next((i for i, (a, b) in enumerate(self.arguments[up]) if a <= at < b), 0)
            key = [literal(x) for x in t[self.arguments[up][0][0]:self.arguments[up][0][1]] if x[0] == '"']
            if n and key and key[0] in SHOWN_KEYS and (t[up] == "{" or name in ("insert", "append")):
                return f'"{key[0]}" of an answer'
            if t[up] == "(" and name in SHOWN_CALLS and n >= SHOWN_CALLS[name]:
                return name + "()"
            if t[up] == "(" and (name in WRAPPERS or not re.match(r"[A-Za-z_]", name)) or t[up] == "{" and name in ("=", "return"):
                at, first = up, False
                if name in WRAPPERS and t[up] == "(":  # the expression goes on before the wrapper's name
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
            if not many and not WORD.search(told):
                continue
            place = self.place(start)
            if place == "log" or not many and place is None:
                continue
            if (words, self.name) in allowed:
                allowed[(words, self.name)].append(line)
                continue
            shown = f"shown without a translation ({place})" if place else "words with no translation and no line in not-sentences.txt"
            yield line, f"{shown}: {words}"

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
    found, unread = [], []
    for path, known, other in sources(recipe):
        if not known:
            if not other:
                unread.append((path, "a kind of file this check does not know"))
            continue
        source = Source(path, open(os.path.join(recipe, path), encoding="utf-8").read())
        text = [t for t, _ in source.tokens]

        def take(start, contexts, sentences, call):
            """the pair was read: its literals are translated, and so is the same English beside it in the call (fail()'s last
            argument is the sentence for the log)"""
            source.read.update(source.trail)
            texts = {m for s in sentences for m in (s if isinstance(s, tuple) else (s,))}
            for i in range(start, source.end[start]):
                if text[i][0] == '"' and text[i - 1][0] != '"':
                    end = i
                    while text[end][0] == '"':
                        end += 1
                    if "".join(literal(x) for x in text[i:end]) in texts:
                        source.read.update(range(i, end))
            found.extend((where, c, m, call) for c in contexts for m in sentences)

        for i, name in enumerate(text):
            form = KI18N.match(name)
            where = f"{path}:{source.tokens[i][1]}"
            if name == "TRANSLATION_DOMAIN":
                unread.append((where, "TRANSLATION_DOMAIN is set in CMakeLists.txt alone"))
            if not FAMILY.match(name) or name.startswith('"') or text[i - 1:i] == ["::"] and text[i - 2] not in ("QObject", "QCoreApplication"):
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
                source.trail = []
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
                source.trail = []
                contexts = source.texts(a, b, start)
                if not contexts or not all(x.startswith("@") for x in contexts):
                    continue
                texts = source.texts(c, d, start)
                if texts:
                    take(start, contexts, texts, text[start - 1] + "()" if text[start] == "(" else "a kept sentence")
                elif not {(path, source.function(start)[0]), (path, text[start - 1])} & HANDED_ON:
                    unread.append((where, f"[{contexts[0]}] with a text this check cannot follow"))
        unread += [(f"{path}:{line}", why) for line, why in source.escapes + list(source.plain(allowed))]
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
        allowed[(json.loads(parts[0]), parts[1])] = []
    return allowed, faults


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
    named = re.findall(r'-DTRANSLATION_DOMAIN=\\?"([^"\\]*)', open(os.path.join(RECIPE, "CMakeLists.txt"), encoding="utf-8").read())
    if named != [DOMAIN]:
        unread.append(("CMakeLists.txt", f"TRANSLATION_DOMAIN is {' and '.join(named) or 'not set'}: the catalogue is {DOMAIN}"))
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
