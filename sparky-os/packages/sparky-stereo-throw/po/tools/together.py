#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""write(folder, {name: text}): replaces every file or none. The new files are made whole in a folder of this run's own beside the
targets, with a copy of each old one; then each is renamed over its target, and when a rename fails the old ones are put back (if
that fails too, the words say so and where the old ones are).
A target that is a link or no plain file is refused before anything is written. The folder is locked while the files are looked at
and renamed, so of two runs at once the second waits and the files are of one run. A signal of the list CAUGHT is held back while the
files are renamed: it ends the program before the first rename or after the last, and the run's own folder goes in both cases. One
that is ignored (nohup) stays so. A replaced file keeps its mode.
What is not in that list (SIGKILL cannot be; a power cut) can still leave files of two runs and a folder .together-...: run it again.
left_over(folder) names such folders and what they hold; the page-maker says it before it does anything else.
tests/page-maker.py holds each of these."""
import fcntl
import os
import shutil
import signal
import tempfile

CAUGHT = [signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGTERM, signal.SIGUSR1, signal.SIGUSR2, signal.SIGALRM, signal.SIGXCPU]


class Refused(Exception):
    """nothing was changed; the words say why"""


class Mixed(Exception):
    """a rename failed and so did the way back; the words say where the old files are"""


class Caught(BaseException):
    """a signal that asks the program to end"""


def left_over(folder):
    """[a sentence for each folder an earlier run left in this one]: none of a run that is at work, since that one holds the lock"""
    if not os.path.isdir(folder):
        return []
    said = []
    lock = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for name in sorted(os.listdir(folder)):
            path = os.path.join(folder, name)
            if not name.startswith(".together-") or os.path.islink(path) or not os.path.isdir(path):
                continue
            try:
                held = sorted(os.listdir(path))
            except OSError as e:
                said.append(f"{path} was left by a run that did not end by itself, and what it holds cannot be read ({e.strerror})")
                continue
            old, new = [n[4:] for n in held if n.startswith("old-")], [n for n in held if not n.startswith("old-")]
            holds = [f"{', '.join(old)} as before that run (old-NAME)"] * bool(old) + [f"{', '.join(new)} as that run made it and did not put in place"] * bool(new)
            said.append(f"{path} was left by a run that did not end by itself: it holds {' and '.join(holds) or 'nothing'}. This run does not use it; remove it when the old files are not needed")
    finally:
        os.close(lock)
    return said


def look(folder, names):
    for name in names:
        path = os.path.join(folder, name)
        if os.path.islink(path):
            raise Refused(f"{path} is a link (to {os.readlink(path)}): the file it names would stay as it is")
        if os.path.lexists(path) and not os.path.isfile(path):
            raise Refused(f"{path} is {'a folder' if os.path.isdir(path) else 'no plain file'}")


def rename(folder, own, names):
    """the renames, and the way back; called with the signals held back"""
    done = []
    try:
        for name in names:
            os.replace(os.path.join(own, name), os.path.join(folder, name))
            done.append(name)
    except OSError as e:
        left = []
        for back in reversed(done):
            old, target = os.path.join(own, "old-" + back), os.path.join(folder, back)
            try:
                if os.path.exists(old):
                    os.replace(old, target)
                else:
                    os.remove(target)
            except OSError:
                left.append(back)
        failed = f"{os.path.join(folder, names[len(done)])} could not be replaced ({e.strerror})"
        if left:
            raise Mixed(f"{failed}, and {', '.join(left)} could not be put back: the files as they were are {own}/old-NAME") from e
        raise Refused(f"{failed}; the others are as they were") from e


def write(folder, made):
    """replaces every file of made, {name: text}, in folder, or none; raises Refused, or Mixed when the old ones could not be put back"""
    if not os.path.isdir(folder):
        raise Refused(f"{folder} is no folder")

    def caught(number, _):
        for s in before:  # one is enough
            signal.signal(s, signal.SIG_IGN)
        raise Caught(number)
    mask = signal.pthread_sigmask(signal.SIG_BLOCK, [])
    before = {s: signal.signal(s, caught) for s in CAUGHT if signal.getsignal(s) != signal.SIG_IGN}
    names, own, lock, ended, keep = list(made), None, None, None, False
    try:
        lock = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
        fcntl.flock(lock, fcntl.LOCK_EX)
        look(folder, names)
        signal.pthread_sigmask(signal.SIG_BLOCK, CAUGHT)  # so the folder is known to the lines below as soon as it is there
        own = tempfile.mkdtemp(prefix=".together-", dir=folder)
        signal.pthread_sigmask(signal.SIG_UNBLOCK, CAUGHT)
        for name, text in made.items():
            with open(os.path.join(own, name), "w", encoding="utf-8") as f:
                f.write(text)
            if os.path.exists(os.path.join(folder, name)):
                shutil.copy2(os.path.join(folder, name), os.path.join(own, "old-" + name))
                shutil.copymode(os.path.join(folder, name), os.path.join(own, name))
        signal.pthread_sigmask(signal.SIG_BLOCK, CAUGHT)
        rename(folder, own, names)
    except Caught as e:
        ended = e.args[0]
    except Mixed:
        keep = True
        raise
    except OSError as e:
        raise Refused(f"{e.filename or folder}: {e.strerror}; nothing was replaced") from e
    finally:
        signal.pthread_sigmask(signal.SIG_BLOCK, CAUGHT)
        if own and not keep:
            shutil.rmtree(own, ignore_errors=True)
        if lock is not None:
            os.close(lock)
        for s, handler in before.items():
            signal.signal(s, handler)
        if ended is not None:  # as if it had not been caught
            signal.signal(ended, signal.SIG_DFL)
            os.kill(os.getpid(), ended)
        signal.pthread_sigmask(signal.SIG_SETMASK, mask)
