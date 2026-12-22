#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""Plants one English text in a copy of the recipe, one form at a time, and expects the check that owns it to stop with that
form named; what may stand (an allow-listed literal, a log line) must pass. A new way to translate or to show a text gets its
line here before it is used. Exit status: the number of forms that did not do what is expected.
Usage: words-forms.py [RECIPE_DIR]"""
import concurrent.futures
import os
import shutil
import subprocess
import sys
import tempfile

RECIPE = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
NEW = "A new shown sentence."
CLI, SERVICE, SESSION, PAGE = "src/cli.cpp", "src/daemon.cpp", "src/throwsession.cpp", "kcm/ui/main.qml"
AT = {CLI: "    throwd.setTimeout(30000);", SERVICE: "    if (!device) {\n        return i18nc(", PAGE: '            icon.name: "network-wireless"',
      SESSION: '    setState(QStringLiteral("starting"));', "src/networkscreen.cpp": "    Q_EMIT failed(i18nc(\"@info whole sentences",
      "src/discovery.cpp": "        return false;", "src/upnp.cpp": "            c->why = Upnp::Failure::NoAnswer;", "kcm/throwkcm.cpp": "    m_infoId = id;",
      "kcm/kcm_sparkystereo_throw.json": '        "FormFactors"', "data/sparkystereothrow.notifyrc": None, "data/org.sparky.throw.desktop.in": None,
      "po/tools/not-sentences.txt": None}
READ, UNKNOWN, NO_CONTEXT, PLAIN = "{}(): not in the table", "{}() is a translation this check does not know", "{}() has no context", "shown without a translation ({})"
FORMS = []  # (name, [(file, text)], what the stop says; None: it must pass)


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
for call, args in (("i18nc", f'"@info", "{NEW}"'), ("i18ndc", f'"sparky-stereo-throw", "@info", "{NEW}"'), ("xi18nc", f'"@info", "{NEW}"'),
                   ("i18ncp", '"@info", "One new.", "%1 new sentences.", 2'), ("i18ndcp", '"sparky-stereo-throw", "@info", "One new.", "%1 new sentences.", 2')):
    plant(PAGE, "QML " + call, f"text: {call}({args})", READ.format(call))
plant(PAGE, "QML i18nc in single quotes", f"text: i18nc('@info', '{NEW}')", READ.format("i18nc"))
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
plant(CLI, "a quote with no pair", 'err << "A new shown sentence.;', "a quote with no pair")
FORMS.append(("a new folder src/more", [("src/more/new.cpp", f'void f() {{ err << i18nc("@info", "{NEW}"); }}\n')], READ.format("i18nc")))
FORMS.append(("a new folder kcm/ui/more", [("kcm/ui/more/New.qml", f'Item {{ Label {{ text: "{NEW}" }} }}\n')], PLAIN.format("text:")))
FORMS.append(("a kind of file it does not know", [("kcm/ui/New.ui", "<ui/>\n")], "a kind of file this check does not know"))

# the files a desktop reads without the catalogue (make-po.py --check)
plant("data/sparkystereothrow.notifyrc", "a new notification", "\n[Event/new]\nName=A new shown event\nAction=Popup\n", "[Event/new] Name is read by a person and is not in the table")
plant("data/org.sparky.throw.desktop.in", "a new key of the desktop entry", "GenericName=A new shown name\n", "[Desktop Entry] GenericName is read by a person and is not in the table")
plant("kcm/kcm_sparkystereo_throw.json", "a new key of the page's JSON", '        "Comment": "A new shown sentence",', "[KPlugin] Comment is read by a person and is not in the table")

# what may stand
plant("src/outputformat.cpp", "an allow-listed literal in its file", 'static const QString again = QStringLiteral("side by side");\n', None)
FORMS.append(("a literal with its line in not-sentences.txt", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/cli.cpp\ta test\n')], None))
FORMS.append(("the same literal, the line of another file", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/tell.cpp\ta test\n')], PLAIN.format("err <<")))
FORMS.append(("a line of not-sentences.txt that names nothing", [("po/tools/not-sentences.txt", '"No such words"\tsrc/cli.cpp\ta test\n')], "names nothing in src/cli.cpp"))
FORMS.append(("a line of not-sentences.txt with no reason", [(CLI, f'err << "{NEW}";'), ("po/tools/not-sentences.txt", f'"{NEW}"\tsrc/cli.cpp\t\n')], "not a literal, a file and a reason"))
plant(SERVICE, "a log line", f'qCInfo(THROW) << "{NEW}" << (id.isEmpty() ? "with no" : "with one");', None)
plant(SERVICE, "a state word compared", 'const bool said = id == QStringLiteral("failed");', None)


def run(form):
    name, texts, says = form
    with tempfile.TemporaryDirectory() as at:
        for part in ("src", "kcm", "data", "po", "debian"):
            shutil.copytree(os.path.join(RECIPE, part), os.path.join(at, part))
        check = "check-sources.py"
        for where, text in texts:
            path = os.path.join(at, where)
            if not os.path.exists(path):
                os.makedirs(os.path.dirname(path), exist_ok=True)
                open(path, "w").close()
            elif where.startswith("data/") or where.endswith(".json"):
                check = "make-po.py"
            old, marker = open(path, encoding="utf-8").read(), AT.get(where)
            assert marker is None or marker in old, (where, marker)
            with open(path, "w", encoding="utf-8") as f:
                f.write(old + text if marker is None else old.replace(marker, text + "\n" + marker, 1))
        command = [sys.executable, "-B", os.path.join(at, "po", "tools", check)] + (["--check"] if check == "make-po.py" else [at])
        r = subprocess.run(command, capture_output=True, text=True)
    lines = [x for x in r.stdout.splitlines() if x.startswith("FAIL")]
    if says is None:
        good, seen = r.returncode == 0, "passes" if r.returncode == 0 else "STOPPED"
    else:
        hit = [x for x in lines if says in x]
        good, seen, lines = r.returncode != 0 and bool(hit), "SEEN" if hit and r.returncode else "MISSED" if not r.returncode else "OTHER", hit or lines
    return good, f"{'PASS' if good else 'FAIL'} {seen:7}{name} | {check} exit {r.returncode} | {(lines or r.stderr.strip().splitlines()[-1:] or [''])[0][:170]}"


with concurrent.futures.ThreadPoolExecutor(min(8, os.cpu_count() or 1)) as pool:
    results = list(pool.map(run, FORMS))
for _, line in results:
    print(line)
bad = sum(1 for good, _ in results if not good)
print(f"RESULT: {'FAIL' if bad else 'PASS'} ({len(results)} forms, {bad} not as expected)")
sys.exit(min(bad, 100))
