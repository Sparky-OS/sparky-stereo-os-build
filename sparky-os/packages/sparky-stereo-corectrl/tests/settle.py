#!/usr/bin/python3
# Fewest restarts of power-profiles-daemon (queue row 994): the running daemon's own arguments decide whether a restart is
# needed, changes of who holds the processor settle for SETTLE seconds into one restart, and this service's own restart
# leaves the daemon's arguments alone. Each check runs the knob-owner's own functions with systemd and the clock replaced.
import importlib.machinery
import importlib.util
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OWNER = os.environ.get("KNOB_OWNER", os.path.join(HERE, "..", "bin", "knob-owner"))
loader = importlib.machinery.SourceFileLoader("knob_owner", OWNER)
spec = importlib.util.spec_from_loader("knob_owner", loader)
ko = importlib.util.module_from_spec(spec)
loader.exec_module(ko)

failed = 0


def check(name, got, want):
    global failed
    ok = got == want
    failed += not ok
    print("%s  %s" % ("ok  " if ok else "FAIL", name))
    if not ok:
        print("      want %r\n      got  %r" % (want, got))


BASE = ["/usr/libexec/power-profiles-daemon"]
OURS = ["--block-driver=amd_pstate", "--block-driver=intel_pstate"]
ko.ppd_command = lambda: list(BASE)

# 1. the running daemon's own arguments decide
check("not running: no restart", ko.ppd_restart_needed(OURS, None), False)
check("running with the arguments wanted: no restart", ko.ppd_restart_needed(OURS, BASE + OURS), False)
check("running without the blocks, the blocks wanted: restart", ko.ppd_restart_needed(OURS, BASE), True)
check("running with the blocks, none wanted: restart", ko.ppd_restart_needed([], BASE + OURS), True)
check("running as its own command, none wanted: no restart", ko.ppd_restart_needed([], BASE), False)


# 2. apply_ppd: the drop-in follows the wanted arguments; the daemon restarts only when its running arguments differ
class Machine:
    def __init__(self, running):
        self.running = running      # the running daemon's command line, or None
        self.calls = []

    def engine(self, args):
        self.calls.append(args[3] if len(args) > 3 else args[0])
        if "try-restart" in args:
            self.running = BASE + ([a for a in OURS] if os.path.exists(ko.DROPIN) else [])
        return 0


tmp = tempfile.mkdtemp()
ko.DROPIN = os.path.join(tmp, "run/systemd/system/power-profiles-daemon.service.d/zz-sparky-stereo-knob-owner.conf")
real_run = subprocess.run


def fake_run(cmd, *a, **k):
    class R:
        returncode = 0
        stdout = "running\n" if cmd[:2] == ["systemctl", "is-system-running"] else ""
    return R()


ko.subprocess.run = fake_run
m = Machine(BASE)
ko.engine = m.engine
ko.ppd_running_argv = lambda: m.running
check("a hold: restarted", ko.apply_ppd(OURS), True)
check("the drop-in is written", os.path.exists(ko.DROPIN), True)
check("the same hold again: no restart", ko.apply_ppd(OURS), False)
os.unlink(ko.DROPIN)
check("the drop-in lost while the daemon still runs blocked: written again, no restart", ko.apply_ppd(OURS), False)
check("its file is back", os.path.exists(ko.DROPIN), True)
check("released: restarted", ko.apply_ppd([]), True)
check("the drop-in is gone", os.path.exists(ko.DROPIN), False)
m.running = None
check("a hold while the daemon does not run: no restart", ko.apply_ppd(OURS), False)
check("its drop-in waits for its start", os.path.exists(ko.DROPIN), True)
restarts = m.calls.count("ppd-restart")
check("restarts in all of section 2", restarts, 2)


# 3. settle: changes within SETTLE seconds give one restart, or none when they end where they began (the real apply_ppd,
# the daemon's restarts counted)
class Clock:
    t = 1000.0


class FakeGLib:
    timers = []

    @staticmethod
    def timeout_add(ms, cb):
        FakeGLib.timers.append((Clock.t + ms / 1000.0, cb))
        return len(FakeGLib.timers)


def run_due():
    for item in list(FakeGLib.timers):
        if item[0] <= Clock.t:
            FakeGLib.timers.remove(item)
            item[1]()


def watch(running_blocked):
    w = ko.Watch.__new__(ko.Watch)
    w.GLib = FakeGLib
    w.ppd_want, w.ppd_since, w.ppd_timer = None, 0.0, None
    w.wanted = None
    w.soon = lambda ms: w.settle_ppd(w.wanted)
    FakeGLib.timers.clear()
    if running_blocked:
        os.makedirs(os.path.dirname(ko.DROPIN), exist_ok=True)
        with open(ko.DROPIN, "w") as f:
            f.write(ko.ppd_dropin(OURS))
        m.running = BASE + OURS
    return w


def step(w, args, seconds):
    w.wanted = args
    w.settle_ppd(args)
    Clock.t += seconds
    run_due()


ko.time.monotonic = lambda: Clock.t
ko.subprocess.run = fake_run
m.calls.clear()
w = watch(True)
step(w, [], 2)        # CoreCtrl's helper gone
step(w, OURS, 10)     # back 2 s later: the service and CoreCtrl's helper restart at an upgrade
check("a release and a hold 2 s apart: no restart", m.calls.count("ppd-restart"), 0)
check("the daemon still runs blocked", m.running, BASE + OURS)
m.calls.clear()
w = watch(True)
step(w, [], 3)        # CoreCtrl leaves for good
step(w, [], 10)       # LACT starts 3 s later; the processor's arguments are the same
check("CoreCtrl leaves, LACT starts 3 s later: one restart", m.calls.count("ppd-restart"), 1)
check("the daemon has its settings back", m.running, BASE)
m.calls.clear()
w = watch(False)
m.running = BASE
step(w, OURS, 10)     # a hold that stays
check("a hold that stays: one restart, after the window", m.calls.count("ppd-restart"), 1)

# 4. this service's own restart
UNIT = ko.UNIT


def jobs(text):
    def run(cmd, *a, **k):
        class R:
            returncode = 0
            stdout = text if cmd[:2] == ["systemctl", "list-jobs"] else ""
        return R()
    return run


ko.subprocess.run = jobs("1042 %s restart running\n" % UNIT)
check("a restart job: restarting", ko.restarting(), True)
ko.subprocess.run = jobs("1043 %s stop running\n" % UNIT)
check("a stop job: not restarting", ko.restarting(), False)
ko.subprocess.run = jobs("1044 power-profiles-daemon.service restart running\n")
check("another unit's restart: not restarting", ko.restarting(), False)
ko.subprocess.run = jobs("")
check("no job: not restarting", ko.restarting(), False)
ko.subprocess.run = real_run

print("%d failed" % failed)
sys.exit(1 if failed else 0)
