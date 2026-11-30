#!/usr/bin/env python3
"""Count bring-ups of the card's access point: seen or unseen by live watchers, each with its own record (row 1019,
continuation 19).

usage: MAIN_SESSION_RUNS_THIS=1 bringup-count.py --iface IF --channels "149 44 36" --modes "cold hop" --count 10
           --out DIR [--hop-channel H] [--gap 5] [--settle 12] [--reads 2] [--trace [--trace-seconds 8]]
           [--phone-scan CMD --phone-list CMD [--phone-wait 20]] [--a10 CMD [--listens 6]] [--max-age 25] [--no-mib]

For every channel, every mode and COUNT times: a bring-up, the unit this step counts (a channel that works can give an
unseen bring-up). Each bring-up has a new network name (never printed) and an open, volatile access point profile.
  cold  the card is disconnected first, GAP seconds pass, then the network is brought up from the disconnected state;
  hop   a helper network (its own new name, not judged) is brought up on HOP_CHANNEL first (default 157, or 149 when
        the channel is 157; 6, or 1 when the channel is 6, on 2.4 GHz), GAP seconds pass, then the network is brought
        up over it without a gap, as the visibility step's later channels are.
With --trace the activation alone runs inside trace-joins.sh (its tracefs instance and probes, nothing else changed)
for TRACE_SECONDS, so the record holds what the driver told the firmware at the start and what came back, the first
frames' status records included; bringup-records.py reduces it to DIR/bringup-NNN/record.txt.
With the direct listener as the A10 command (nl80211probe.py listen, continuation 20) the A10 listens LISTENS times
per start and the share heard per start is reported (listens with a live control); NetworkManager's rescan
(ssid-seen) is the weak A10 command, kept as an option. The phone reads READS times.
Then SETTLE seconds, then the reads by the watchers, judged as visibility.py judges them (the run's name, at the
channel's frequency, fresh; a watcher that listed nothing fresh gives no verdict) with the card's own transmit time
beside each read. A bring-up is "seen" when any read of any watcher saw it, "unseen" when no read saw it and every
read had at least one live watcher, otherwise "no verdict".
DIR/summary.txt: one line per bring-up (number, channel, mode, start time in UTC, the profile up or not, the verdict,
each watcher's reads, the card's milliseconds a second); the counts per channel and mode; and, for every channel and
mode with both a seen and an unseen traced bring-up, the first difference between the first seen record and the first
unseen one (bringup-records.py compare). NetworkManager is handled as visibility.py does (lib.sh's baseline, the
autoconnect held off, the end step on any stop, exit 6 after a stop, 5 when the baseline is not as found). No network
name and no address in any output. About (GAP + SETTLE + READS x 35 + TRACE_SECONDS) seconds a bring-up.
"""
import argparse
import importlib.util
import os
import secrets
import signal
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


vis = load("vis", "visibility.py")
br = load("br", "bringup-records.py")


def hop_default(ch):
    if ch <= 14:
        return 1 if ch == 6 else 6
    return 149 if ch == 157 else 157


def trace_run(iface, outdir, con, seconds):
    """the activation alone inside trace-joins.sh; -> (profile up, trace written)"""
    upfile = os.path.join(outdir, "up-exit.txt")
    cmd = ["bash", os.path.join(HERE, "trace-joins.sh"), "--iface", iface, "--out", os.path.join(outdir, "trace"), "--",
           "bash", "-c", 'nmcli --wait 30 connection up "$1" >/dev/null 2>&1; echo $? >"$2"; sleep "$3"', "bringup",
           con, upfile, str(seconds)]
    with open(os.path.join(outdir, "trace.log"), "w") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, MAIN_SESSION_RUNS_THIS="1"))
    try:
        up = open(upfile).read().strip() == "0"
    except OSError:
        up = False
    return up, os.path.isfile(os.path.join(outdir, "trace", "trace.txt"))


def verdict_of(reads):
    """reads: [[(watcher, alive, seen)]] -> seen / unseen / no verdict"""
    if any(s for r in reads for _, _, s in r):
        return "seen"
    if reads and all(any(a > 0 for _, a, _ in r) for r in reads):
        return "unseen"
    return "no verdict"


def main(argv=None, run=vis.sh, regs_factory=None, sleep=time.sleep, nm=None, clock=time.monotonic, tracer=trace_run,
         now=lambda: time.strftime("%H:%M:%S", time.gmtime())):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--iface", required=True)
    ap.add_argument("--channels", required=True)
    ap.add_argument("--modes", default="cold hop")
    ap.add_argument("--count", type=int, default=10)
    ap.add_argument("--out", required=True)
    ap.add_argument("--hop-channel", type=int, default=0)
    ap.add_argument("--gap", type=float, default=5)
    ap.add_argument("--settle", type=float, default=12)
    ap.add_argument("--reads", type=int, default=2)
    ap.add_argument("--listens", type=int, default=6)
    ap.add_argument("--trace", action="store_true")
    ap.add_argument("--trace-seconds", type=float, default=8)
    ap.add_argument("--phone-scan", default="")
    ap.add_argument("--phone-list", default="")
    ap.add_argument("--phone-wait", type=float, default=20)
    ap.add_argument("--a10", default="")
    ap.add_argument("--max-age", type=float, default=25)
    ap.add_argument("--no-mib", action="store_true")
    a = ap.parse_args(argv)
    if os.environ.get("MAIN_SESSION_RUNS_THIS") != "1":
        sys.exit("bringup-count.py: refusing to start: set MAIN_SESSION_RUNS_THIS=1 (run by the main session on "
                 "Daniel's word)")
    if not (a.phone_list or a.a10):
        sys.exit("bringup-count.py: give at least one watcher (--phone-list, --a10)")
    modes = a.modes.split()
    if not modes or any(m not in ("cold", "hop") for m in modes):
        sys.exit("bringup-count.py: --modes takes cold, hop or both")
    channels = [int(c) for c in a.channels.split()]
    if nm is None:
        if os.geteuid() != 0:
            sys.exit("bringup-count.py: needs root (NetworkManager changes, the card's counters, the trace)")
        nm = vis.NM(a.iface)
    os.makedirs(a.out, exist_ok=True)
    head = ["# bringup-count.py on %s: channels %s, modes %s, %d each, gap %g s, settle %g s, %d reads, phone wait %g s, "
            "max age %g s, trace %s" % (a.iface, a.channels, " ".join(modes), a.count, a.gap, a.settle, a.reads,
                                        a.phone_wait, a.max_age, "%g s" % a.trace_seconds if a.trace else "no")]
    regs, why = None, "not asked (--no-mib)"
    if not a.no_mib:
        try:
            if regs_factory is None:
                cv = load("cv", "channel-view.py")
                phy = open("/sys/class/net/%s/phy80211/name" % a.iface).read().strip()
                path = "/sys/kernel/debug/ieee80211/%s/mt76" % phy
                if not os.path.isdir(path):
                    raise OSError("no mt76 debugfs for %s (%s)" % (a.iface, path))
                regs_factory = lambda: cv.Regs(path)
            regs = regs_factory()
            why = ""
        except OSError as e:
            why = "not available: %s" % e
    if why:
        head.append("# the card's own count: %s" % why)
    lines, rows = [], []
    live = []
    stopped = None
    old = {}
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        try:
            old[sig] = signal.signal(sig, vis.on_signal)
        except ValueError:
            pass
    ok, out = False, "the end step did not run"
    n = 0
    try:
        head.append("# " + vis.MAC.sub("<mac>", nm.start()).replace("\n", "\n# "))
        for ch in channels:
            freq = vis.freq_of(ch)
            hop = a.hop_channel or hop_default(ch)
            for mode in modes:
                for _ in range(a.count):
                    n += 1
                    d = os.path.join(a.out, "bringup-%03d" % n)
                    os.makedirs(d, exist_ok=True)
                    if mode == "cold":
                        nm.disconnect()
                        while live:
                            nm.delete(live.pop())
                        sleep(a.gap)
                    else:
                        helper = "mt1019-bc-%d-h" % n
                        nm.up(helper, "mt1019-bc-" + secrets.token_hex(4), hop)
                        while live:
                            nm.delete(live.pop())
                        live.append(helper)
                        sleep(a.gap)
                    con = "mt1019-bc-%d" % n
                    ssid = "mt1019-bc-" + secrets.token_hex(4)
                    t_start = now()
                    up, traced = False, False
                    if nm.add(con, ssid, ch):
                        if a.trace:
                            up, traced = tracer(a.iface, d, con, a.trace_seconds)
                        else:
                            up = nm.activate(con)
                    for old_con in [c for c in live if c != con]:
                        nm.delete(old_con)
                        live.remove(old_con)
                    live.append(con)
                    reads, texts = [], []
                    share = None
                    if up:
                        sleep(a.settle)
                        blocks = []
                        if a.a10:
                            blocks.append(("A10", a.listens))
                        if a.phone_list:
                            blocks.append(("phone", a.reads))
                        heard = valid = 0
                        for who, count in blocks:
                            for k in range(1, count + 1):
                                t0 = clock()
                                counted = False
                                if regs:
                                    okc, _ = regs.control()
                                    if okc:
                                        regs.word(vis.TX_WORD)
                                        counted = True
                                if who == "phone":
                                    if a.phone_scan:
                                        run(vis.fill(a.phone_scan, ssid, freq))
                                    sleep(a.phone_wait)
                                    alive, hits = vis.judge_phone(run(vis.fill(a.phone_list, ssid, freq)), ssid, freq,
                                                                  a.max_age)
                                else:
                                    alive, hits = vis.judge_a10(run(vis.fill(a.a10, ssid, freq)), freq, a.max_age)
                                seen = any(h[0] == "seen" for h in hits)
                                if who == "A10":
                                    valid += 1 if (alive or seen) else 0
                                    heard += 1 if seen else 0
                                parts = [vis.read_text(who, alive, hits)]
                                if regs:
                                    okc, _ = regs.control()
                                    if counted and okc:
                                        us = regs.word(vis.TX_WORD) & 0xffffffff
                                        parts.append(vis.card_text(us, clock() - t0, ch))
                                    else:
                                        parts.append("card: path not proved (control word), no figure")
                                reads.append([(who, alive, seen)])
                                texts.append(vis.MAC.sub("<mac>", "%s %d: %s" % (
                                    "listen" if who == "A10" else "phone read", k, " | ".join(parts))))
                        if a.a10:
                            share = (heard, valid, a.listens)
                            texts.append("A10: heard in %d of %d listens with a live control (%d listens in all)" % share)
                    v = verdict_of(reads) if up else "not up"
                    rec = ""
                    if traced:
                        rec = os.path.join(d, "record.txt")
                        try:
                            br.write_record(os.path.join(d, "trace", "trace.txt"), rec)
                        except (OSError, ValueError) as e:
                            rec = ""
                            texts.append("record: not made (%s)" % e)
                    with open(os.path.join(d, "summary.txt"), "w") as fh:
                        fh.write("bring-up %d: channel %d (%d MHz), mode %s%s, started %s UTC, profile %s, %s\n" % (
                            n, ch, freq, mode, " from channel %d" % hop if mode == "hop" else "", t_start,
                            "up" if up else "did not come up", v))
                        fh.write("\n".join(texts) + "\n")
                    per = {}
                    for r in reads:
                        for w, alive, s in r:
                            per.setdefault(w, []).append("seen" if s else ("not seen" if alive else "no verdict"))
                    rows.append({"n": n, "ch": ch, "mode": mode, "v": v, "rec": rec, "share": share})
                    shown = []
                    for w, x in per.items():
                        if w == "A10" and share:
                            shown.append("A10 heard %d of %d" % share[:2])
                        else:
                            shown.append("%s %s" % (w, ", ".join(x)))
                    lines.append("bring-up %3d | channel %3d | %-4s | %s UTC | %-7s | %-10s | %s" % (
                        n, ch, mode, t_start, "up" if up else "not up", v, "; ".join(shown) or "-"))
    except BaseException as e:
        stopped = "%s: %s" % (type(e).__name__, vis.MAC.sub("<mac>", str(e)))
        lines.append("# the count stopped before its end (%s); the end step runs now" % stopped)
    finally:
        try:
            ok, out = nm.end(live)
        except BaseException as e:
            ok, out = False, "the end step failed: %s: %s" % (type(e).__name__, e)
        if regs:
            try:
                regs.close()
            except OSError:
                pass
        for sig, h in old.items():
            signal.signal(sig, h)
    counts = ["", "## counts"]
    for ch in channels:
        for mode in modes:
            sel = [r for r in rows if r["ch"] == ch and r["mode"] == mode]
            if not sel:
                continue
            c = {k: sum(1 for r in sel if r["v"] == k) for k in ("seen", "unseen", "no verdict", "not up")}
            counts.append("channel %d, %s: seen %d, unseen %d, no verdict %d, not up %d (of %d)" % (
                ch, mode, c["seen"], c["unseen"], c["no verdict"], c["not up"], len(sel)))
            shares = [r["share"] for r in sel if r["share"] and r["share"][1]]
            if shares:
                counts.append("  share heard per start (A10 listens): %s; in all %d of %d listens" % (
                    ", ".join("%d/%d" % x[:2] for x in shares), sum(x[0] for x in shares), sum(x[1] for x in shares)))
            s = next((r for r in sel if r["v"] == "seen" and r["rec"]), None)
            u = next((r for r in sel if r["v"] == "unseen" and r["rec"]), None)
            if s and u:
                counts.append("  records compared: bring-up %d (seen) and bring-up %d (unseen)" % (s["n"], u["n"]))
                counts += ["  " + x for x in br.compare(br.read_record(s["rec"]), br.read_record(u["rec"]),
                                                        "seen %d" % s["n"], "unseen %d" % u["n"])]
            elif s or u:
                counts.append("  no pair of a seen and an unseen traced bring-up to compare")
    text = "\n".join(head + lines + counts + ["# " + vis.MAC.sub("<mac>", out).replace("\n", "\n# ")]) + "\n"
    with open(os.path.join(a.out, "summary.txt"), "w") as fh:
        fh.write(text)
    print(text, end="")
    if stopped:
        return 6
    return 0 if ok else 5


if __name__ == "__main__":
    sys.exit(main())
