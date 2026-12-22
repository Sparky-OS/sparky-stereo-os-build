#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# Every sentence the code shows is in the table (strings.py), with its context. The sources are read as tokens, so a
# sentence split over several literals, held in a variable first, chosen by a ?: or handed on by a function's parameter
# is seen as well as one written inside the call. Read are:
#   i18nc, ki18nc (CONTEXT, TEXT) and i18ndc (DOMAIN, CONTEXT, TEXT), in C++ and QML;
#   every pair CONTEXT, TEXT in an argument or initialiser list whose context starts with "@": fail(), Tell::failure(),
#   Tell::words(), Said{} and the kept failures.
# What the program shows and this reader cannot follow is a fault of its own ("cannot be read"), never passed over; so are
# plain English words where the program answers a person (an "error" of an answer, a returned or kept error, the command's
# output). The calls that hand on a context and a text somebody else named are listed below (HANDED_ON), and so are the files
# and functions whose words go to the log alone (LOG_ONLY).
# Usage: check-sources.py [RECIPE_DIR] [--list]; exit status: the number of faults, at most 100.
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
RECIPE = ARGS[0] if ARGS else os.path.join(HERE, "..", "..")

# file, function: the call translates what it was given, and whoever gave it is read at its own place (the device
# table's generation words, data/devices.json, are the table's own business: strings.py says which are names)
HANDED_ON = {("src/tell.cpp", "translated"), ("src/codecs.cpp", "translated"), ("src/daemon.cpp", "words")}
LOG_ONLY = {"src/castmessage.cpp", "src/devicetable.cpp", "src/discovery.cpp", ("src/outputformat.cpp", "words")}
CALLS = {"i18nc": 0, "ki18nc": 0, "i18ndc": 1}
NO_CONTEXT = {"i18n", "ki18n", "i18nd", "i18np", "i18ndp", "tr", "qsTr"}

TOKEN = re.compile(r'''//[^\n]*|/\*.*?\*/|"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|[A-Za-z_]\w*|::|->|\d[\w.]*|\s+|.''', re.S)
OPEN, CLOSE = {"(": ")", "{": "}", "[": "]"}, {")", "}", "]"}


def literal(text):
    return bytes(text[1:-1], "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")


class Source:
    def __init__(self, name, text):
        self.name = name
        self.tokens = []  # (text, line)
        line = 1
        for m in TOKEN.finditer(text):
            t = m.group(0)
            if not (t.isspace() or t.startswith("//") or t.startswith("/*")):
                self.tokens.append((t, line))
            line += t.count("\n")
        self.end = {}
        stack = []
        for i, (t, _) in enumerate(self.tokens):
            if t in OPEN:
                stack.append(i)
            elif t in CLOSE and stack:
                self.end[stack.pop()] = i

        self.lists = list(self.read_lists())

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

    def plain(self):
        """(line, words) of English a person is shown without a translation"""
        t = [x for x, _ in self.tokens]
        for i, x in enumerate(t):
            if x[0] != '"' or t[i - 1][0] == '"' or " " not in literal(x).strip() or literal(x).startswith("<"):
                continue  # not a string, a further piece of one, a name or a code, markup
            at = i - 1
            if t[at] == "(" and t[at - 1] == "QStringLiteral":
                at -= 2
            before = t[max(0, at - 5):at + 1]
            if before[-1] == "return" or before[-2:] == ["m_error", "="] or before[-3:] == ["err", "<", "<"] or before[-3:] == ["out", "<", "<"] \
                    or before[-3:] == ['"error"', ")", ","]:
                if (self.name, self.function(i)[0]) not in LOG_ONLY:
                    yield self.tokens[i][1], literal(x)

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
        if all(x[0] in "\"'" for x in t):
            return ["".join(literal(x) for x in t)]
        if t[0] in ("QStringLiteral", "QString", "QLatin1String") and len(t) > 2 and self.end.get(a + 1) == b - 1:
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


def read(recipe):
    """(found, unread): found is [(where, context, sentence)], unread is [(where, why)]"""
    found, unread = [], []
    for folder, extensions in (("src", (".cpp", ".h")), ("kcm", (".cpp", ".h")), ("kcm/ui", (".qml", ".js"))):
        for name in sorted(os.listdir(os.path.join(recipe, folder))):
            if not name.endswith(extensions):
                continue
            path = f"{folder}/{name}"
            source = Source(path, open(os.path.join(recipe, folder, name), encoding="utf-8").read())
            if path not in LOG_ONLY:
                unread += [(f"{path}:{line}", f"shown without a translation: {words}") for line, words in source.plain()]
            for start, args in sorted(source.lists):
                before = source.tokens[start - 1][0] if start else ""
                where = f"{path}:{source.tokens[start][1]}"
                if before in NO_CONTEXT and source.tokens[start][0] == "(":
                    unread.append((where, f"{before}() has no context for a translator"))
                    continue
                if before in CALLS and source.tokens[start][0] == "(":
                    n = CALLS[before]
                    contexts = source.texts(*args[n], start) if len(args) > n + 1 else None
                    texts = source.texts(*args[n + 1], start) if len(args) > n + 1 else None
                    if contexts and texts and all(c.startswith("@") for c in contexts):
                        found += [(where, c, m) for c in contexts for m in texts]
                    elif (path, source.function(start)[0]) not in HANDED_ON:
                        unread.append((where, f"{before}() with a context or a text this check cannot follow"))
                    continue
                for (a, b), (c, d) in zip(args, args[1:]):
                    if a == b or c == d or source.tokens[a][0] not in ("QStringLiteral",) and not (b - a == 1 and source.tokens[a][0][0].isalpha()):
                        continue
                    if source.handed(a, b, start):
                        continue
                    contexts = source.texts(a, b, start)
                    if not contexts or not all(x.startswith("@") for x in contexts):
                        continue
                    texts = source.texts(c, d, start)
                    if texts:
                        found += [(where, x, m) for x in contexts for m in texts]
                    elif (path, source.function(start)[0]) not in HANDED_ON:
                        unread.append((where, f"[{contexts[0]}] with a text this check cannot follow"))
    return found, unread


def main():
    spec = importlib.util.spec_from_file_location("strings", os.path.join(HERE, "strings.py"))
    strings = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(strings)
    table = {(c, m) for c, m, _ in strings.DAEMON + strings.PAGE}
    found, unread = read(RECIPE)
    if "--list" in sys.argv:
        for where, c, m in found:
            print(f"{where}\t{c}\t{m}")
    missing = [(where, c, m) for where, c, m in found if (c, m) not in table]
    for where, c, m in missing:
        print(f"FAIL {where}: not in the table: [{c}] {m}")
    for where, why in unread:
        print(f"FAIL {where}: cannot be read: {why}")
    print(f"{len(found)} sentences in the sources, {len(missing)} missing from the table "
          f"({len({(c, m) for _, c, m in missing})} different), {len(unread)} that cannot be read")
    return min(len(missing) + len(unread), 100)


if __name__ == "__main__":
    sys.exit(main())
