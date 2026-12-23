#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""The translators' page-maker (po/tools/make-input.py) stopped in each way: afterwards its three files are byte for byte the old ones or
byte for byte the new ones, and nothing of the run stands beside them. The first part stops the writing (po/tools/together.py) and
runs anywhere; the second stops the page-maker for what it reads, and needs the programs' catalogues in /usr/share/locale and a clone
of the repository, as the page-maker does. Exit status: the number of rows that did not do what is expected.
Usage: page-maker.py [--writing-alone]"""
import os
import re
import resource
import shutil
import signal
import subprocess
import sys
import tempfile
import time

RECIPE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(RECIPE, "po", "tools")
NAMES = ["throw-sentences-owed.json", "translators-context-throw.md", "throw-other-texts.json"]
BIG = 200000
OLD, NEW, OTHER = ({n: f"{word} {n}\n" + word * (BIG // len(word)) for n in NAMES} for word in ("old", "new", "other"))
RUN = f"""
import os, resource, signal, sys
resource.setrlimit(resource.RLIMIT_CORE, (0, 0))  # SIGQUIT ends a program with a core file
sys.dont_write_bytecode = True
sys.path.insert(0, {TOOLS!r})
import together
signal.signal(signal.SIGHUP, signal.SIG_DFL)  # this test may itself run under nohup
names, word, how, folder = {NAMES!r}, *sys.argv[1:4]
text = {{n: f"{{word}} {{n}}\\n" + word * ({BIG} // len(word)) for n in names}}
replace, opened, count = os.replace, open, [0]
kind, _, at = how.partition(":")
at = at.split(",")
def renamed(a, b):
    count[0] += 1
    if kind == "fail" and str(count[0]) in at:
        raise OSError(16, "Device or resource busy", b)
    if kind == "kill" and str(count[0]) == at[0]:
        os.kill(os.getpid(), int(at[1]))
    replace(a, b)
os.replace = renamed
def written(path, *more, **words):
    count[0] += 1
    if str(count[0]) == at[0]:
        os.kill(os.getpid(), int(at[1]))
    return opened(path, *more, **words)
if len(at) > 2:
    signal.signal(int(at[1]), signal.SIG_IGN)
if kind == "killwrite":
    together.open = written
print("begun", flush=True)
for said in together.left_over(folder):
    print("NOTE", said, flush=True)
try:
    together.write(folder, text)
except (together.Refused, together.Mixed) as e:
    sys.exit(f"{{type(e).__name__}}: {{e}}")
"""
bad = rows = 0


def fill(folder, texts):
    os.makedirs(folder, exist_ok=True)
    for name, text in texts.items():
        with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
            f.write(text)


def holds(folder):
    """what the folder has: {name: its text, or what it is}"""
    got = {}
    for name in sorted(os.listdir(folder)):
        path = os.path.join(folder, name)
        got[name] = f"link to {os.readlink(path)}" if os.path.islink(path) else open(path, encoding="utf-8").read() if os.path.isfile(path) else "no file"
    return got


def row(name, good, said):
    global bad, rows
    rows += 1
    bad += not good
    print(f"{'PASS' if good else 'FAIL'} {name} | {' '.join(str(said).split())[-230:]}", flush=True)


def run(word, how, folder, **more):
    return subprocess.Popen([sys.executable, "-I", "-c", RUN, word, how, folder], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, **more)


def writing(top):
    def one(name, how, before, after, status, says="", prepare=None, **more):
        folder = os.path.join(top, str(rows))
        fill(folder, before)
        if prepare:
            prepare(folder)
        wanted = holds(folder) if after is None else dict(sorted(after.items()))
        p = run("new", how, folder, **more)
        said = p.communicate(timeout=60)[0]
        os.chmod(folder, 0o755)
        row(name, holds(folder) == wanted and p.returncode == status and says in said, f"exit {p.returncode}: {said}")

    def instead(name, make):
        def prepare(folder):
            os.remove(os.path.join(folder, name))
            make(os.path.join(folder, name))
        return prepare
    one("whole, over the old three", "", OLD, NEW, 0)
    one("whole, in an empty folder", "", {}, NEW, 0)
    for name in NAMES:
        one(f"a folder in place of {name}", "", OLD, None, 1, f"{name} is a folder", instead(name, os.mkdir))
        one(f"a link in place of {name}", "", OLD, None, 1, f"{name} is a link (to /etc/hostname)", instead(name, lambda p: os.symlink("/etc/hostname", p)))
    one("a link that leads nowhere", "", OLD, None, 1, "is a link", instead(NAMES[1], lambda p: os.symlink("/nowhere/at/all", p)))
    one("a pipe in place of a file", "", OLD, None, 1, "is no plain file", instead(NAMES[1], os.mkfifo))
    if os.getuid():
        one("a folder that cannot be written", "", OLD, OLD, 1, "nothing was replaced", lambda f: os.chmod(f, 0o555))
    one("a file that grows too large (a full disk's stand-in)", "", OLD, OLD, 1, "nothing was replaced", preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_FSIZE, (BIG // 2, BIG // 2)))
    for n in (1, 2, 3):
        one(f"rename {n} of 3 fails", f"fail:{n}", OLD, OLD, 1, "could not be replaced")
        one(f"rename {n} of 3 fails in an empty folder", f"fail:{n}", {}, {}, 1, "could not be replaced")
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP, signal.SIGQUIT, signal.SIGUSR1, signal.SIGXCPU):
        for n in (1, 2, 3):
            one(f"{s.name} before rename {n} of 3", f"kill:{n},{s:d}", OLD, NEW, -s)
            one(f"{s.name} as file {n} of 3 is written", f"killwrite:{n},{s:d}", OLD, OLD, -s)

    one("SIGHUP as file 2 of 3 is written, ignored as under nohup", f"killwrite:2,{signal.SIGHUP:d},ignored", OLD, NEW, 0)
    one("SIGHUP before rename 2 of 3, ignored as under nohup", f"kill:2,{signal.SIGHUP:d},ignored", OLD, NEW, 0)

    # a replaced file keeps its mode; one that was not there has the mode of any new file
    folder = os.path.join(top, "modes")
    fill(folder, {n: OLD[n] for n in NAMES[:2]})
    for name, mode in zip(NAMES, (0o600, 0o664)):
        os.chmod(os.path.join(folder, name), mode)
    p = run("new", "", folder, umask=0o022)
    said = p.communicate(timeout=60)[0]
    modes = [os.stat(os.path.join(folder, n)).st_mode & 0o7777 for n in NAMES]
    row("a replaced file keeps its mode", p.returncode == 0 and holds(folder) == dict(sorted(NEW.items())) and modes == [0o600, 0o664, 0o644], f"exit {p.returncode}, modes {[oct(m) for m in modes]}: {said}")

    # what no program can catch leaves a folder: the next run names it and what it holds, leaves it, and replaces the three
    folder = os.path.join(top, "killed")
    fill(folder, OLD)
    p = run("new", f"kill:2,{signal.SIGKILL:d}", folder)
    p.communicate(timeout=60)
    left = [n for n in os.listdir(folder) if n.startswith(".together-")]
    row("SIGKILL before rename 2 of 3 leaves one folder", p.returncode == -signal.SIGKILL and len(left) == 1, f"exit {p.returncode}, {left}")
    p = run("other", "", folder)
    said = p.communicate(timeout=60)[0]
    says = f"NOTE {folder}/{left[0] if left else ''} was left by a run that did not end by itself: it holds {', '.join(sorted(NAMES))} as before that run (old-NAME) and {', '.join(sorted(NAMES[1:]))} as that run made it"
    got = holds(folder)
    row("the next run names it, goes on and leaves it", p.returncode == 0 and says in said and said.count("NOTE") == 1 and [got.pop(n) for n in left] == ["no file"] and got == dict(sorted(OTHER.items())), f"exit {p.returncode}: {said}")

    # the way back fails as well: told, and the old files are kept where the words say
    folder = os.path.join(top, "mixed")
    fill(folder, OLD)
    p = run("new", "fail:2,3", folder)
    said = p.communicate(timeout=60)[0]
    kept = re.search(r"are (\S+)/old-NAME", said)
    row("rename 2 fails and so does the way back: told, the old files kept", p.returncode == 1 and "Mixed: " in said and kept is not None
        and os.path.isdir(kept[1]) and all(holds(kept[1]).get("old-" + n) == OLD[n] for n in NAMES), said)

    # a run that waits for another one's lock is stopped
    import fcntl
    folder = os.path.join(top, "locked")
    fill(folder, OLD)
    lock = os.open(folder, os.O_RDONLY)
    fcntl.flock(lock, fcntl.LOCK_EX)
    p = run("new", "", folder)
    p.stdout.readline()
    try:
        p.wait(0.5)
        waited = False
    except subprocess.TimeoutExpired:
        waited = holds(folder) == dict(sorted(OLD.items()))
    p.terminate()
    p.communicate(timeout=60)
    os.close(lock)
    row("SIGTERM while it waits for another run", waited and p.returncode == -signal.SIGTERM and holds(folder) == dict(sorted(OLD.items())), f"exit {p.returncode}")

    # the folder of a run that is still at work is not a leftover: the next run waits for the lock before it looks, and names no other folder
    folder = os.path.join(top, "at-work")
    fill(folder, OLD)
    fill(os.path.join(folder, ".together-at-work"), OLD)
    fill(os.path.join(folder, "drafts"), OLD)
    lock = os.open(folder, os.O_RDONLY)
    fcntl.flock(lock, fcntl.LOCK_EX)
    p = run("new", "", folder)
    p.stdout.readline()
    time.sleep(0.5)
    shutil.rmtree(os.path.join(folder, ".together-at-work"))
    os.close(lock)
    said = p.communicate(timeout=60)[0]
    got = holds(folder)
    row("the folder of a run at work and one of another name are not named", p.returncode == 0 and "NOTE" not in said and got.pop("drafts", None) == "no file" and got == dict(sorted(NEW.items())), f"exit {p.returncode}: {said}")

    for n in range(1, 11):
        folder = os.path.join(top, f"two-{n}")
        fill(folder, OLD)
        both = [run(word, "", folder) for word in ("new", "other")]
        said = [p.communicate(timeout=60)[0] for p in both]
        ended = [p.returncode for p in both]
        got = holds(folder)
        row(f"two runs at once, time {n} of 10", ended == [0, 0] and "NOTE" not in "".join(said) and got in (dict(sorted(NEW.items())), dict(sorted(OTHER.items()))), f"exits {ended}, the files are of the run \"{got[NAMES[0]].split()[0]}\"")


def reading(top):
    def one(name, path, old, new, status, says, left=False):
        folder = os.path.join(top, "read-" + str(rows))
        tools, out = os.path.join(folder, "tools"), os.path.join(folder, "out")
        shutil.copytree(TOOLS, tools)
        fill(out, OLD)
        if left:
            fill(os.path.join(out, ".together-left"), {"old-" + NAMES[0]: OLD[NAMES[0]]})
        if path:
            text = open(os.path.join(tools, path), encoding="utf-8").read()
            if text.count(old) < 1:
                return row(name, False, f"{path} does not hold {old!r}")
            fill(tools, {path: text.replace(old, new)})
        p = subprocess.run([sys.executable, "-I", "-B", os.path.join(tools, "make-input.py"), RECIPE, out, "A-COMMIT"], capture_output=True, text=True)
        got = holds(out)
        if left and got.pop(".together-left", None) != "no file":
            return row(name, False, "the folder that was left is gone")
        written = sorted(got) == sorted(NAMES) and all(got[n] != OLD[n] and got[n].rstrip().endswith("}") == n.endswith(".json") for n in NAMES)
        row(name, p.returncode == status and says in p.stdout + p.stderr and (got == dict(sorted(OLD.items())) if status else written), f"exit {p.returncode}: {p.stdout + p.stderr}")
    MAKER, OWED, KEYFRAMES = "make-input.py", "none of the three files is written", 'catalogue("kdenlive", "Keyframes", l) or catalogue("krita", "@item:inmenu\\x04Keyframes", l)'
    one("the page made whole", "", "", "", 0, "names owed: none")
    one("a folder left by an earlier run is named, and the page made", "", "", "", 0, f".together-left was left by a run that did not end by itself: it holds {NAMES[0]} as before that run", left=True)
    one("the same is named when the page-maker then stops", MAKER, '\\x04Log In"', '\\x04Log Inn"', 1, ".together-left was left by a run that did not end by itself", left=True)
    one("the key of \"Log In\" broken", MAKER, '\\x04Log In"', '\\x04Log Inn"', 1, OWED)
    one("no word for keyframe", MAKER, KEYFRAMES, "None", 1, OWED)
    one("no Japanese word for keyframe", MAKER, 'catalogue("kdenlive", "Keyframes", l) or', 'None if l == "ja" else catalogue("kdenlive", "Keyframes", l) or', 1, 'has no word in ja')
    one("no French name of Display Settings", MAKER, "lambda l: desktop(PAGE, l)", 'lambda l: None if l == "fr" else desktop(PAGE, l)', 1, "has no word in fr")
    one("one program's word for keyframe gone", MAKER, '"@item:inmenu\\x04Keyframes"', '"@item:inmenu\\x04Keyframez"', 1, OWED)
    one("an entry that sends to a name that is not there", "sentences.py", 'use the end of the name \\"rows, left eye first\\" of the names above', "use the names above", 1, OWED)
    one("the third file cannot be written", MAKER, '"throw-other-texts.json": others_text', '"throw-other-texts.json": None', 1, "TypeError")


with tempfile.TemporaryDirectory() as at:
    writing(at)
    if "--writing-alone" not in sys.argv:
        reading(at)
print(f"RESULT: {'FAIL' if bad else 'PASS'} ({rows} rows, {bad} not as expected)" + ("; the page-maker's own stops were not run" if "--writing-alone" in sys.argv else ""))
sys.exit(min(bad, 100))
