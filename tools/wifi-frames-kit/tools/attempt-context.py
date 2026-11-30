#!/usr/bin/env python3
"""Lay out every join attempt of a measure.sh run with what came before it (row 1019, step 1).

Input: the kernel lines of the run, as measure.sh saves them in kernel.txt ("[ SECONDS.USEC] host kernel: IF: ...",
addresses already masked as <mac>), and optionally its windows.tsv (join id, band, start and end in monotonic us).
For each attempt ("authenticate with" ... "authenticated" or "timed out") it prints:
  join, band, the attempt's place in its join, seconds since the join's deauthentication, seconds since the end of
  the previous attempt and how that one ended, the delay from "authenticate with" to try 1 (mac80211's prepare,
  station add and the driver's join remain-on-channel), the gaps between tries and their kind (no-ack under 90 ms,
  acked-no-answer 90 to 400 ms, no-tx-status above; net/mac80211/mlme.c 9104-9124 in v7.3.4), and the outcome.
Then it groups the outcomes by each of those columns, so a rule shows itself or plainly does not.
Nothing is printed that the input did not hold; no address is read.
"""
import argparse
import collections
import re
import sys

LINE = re.compile(r"^\[\s*(\d+\.\d+)\]\s+\S+\s+kernel:\s+(\S+):\s+(.*)$")


def parse(path):
    events = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            m = LINE.match(raw.strip())
            if not m:
                continue
            t, iface, msg = float(m.group(1)), m.group(2), m.group(3)
            if msg.startswith("authenticate with"):
                events.append((t, "auth_start"))
            elif msg.startswith("send auth to"):
                n = re.search(r"\(try (\d)/\d\)", msg)
                events.append((t, "auth_try%s" % (n.group(1) if n else "?")))
            elif msg == "authenticated":
                events.append((t, "authenticated"))
            elif msg.startswith("authentication with") and msg.endswith("timed out"):
                events.append((t, "auth_timeout"))
            elif msg.startswith("associate with"):
                events.append((t, "assoc_try"))
            elif msg == "associated":
                events.append((t, "associated"))
            elif msg.startswith("association with") and msg.endswith("timed out"):
                events.append((t, "assoc_timeout"))
            elif msg.startswith("deauthenticating from"):
                events.append((t, "deauth"))
    return events


def windows(path):
    out = []
    if not path:
        return out
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if line.startswith("#") or not line.strip():
                continue
            f = line.rstrip("\n").split("\t")
            out.append((int(f[0]), f[1], int(f[2]) / 1e6, int(f[3]) / 1e6))
    return out


def kind(ms):
    if ms < 90:
        return "no-ack"
    if ms < 400:
        return "acked-no-answer"
    return "no-tx-status"


def attempts(events):
    cur, out = None, []
    for t, ev in events:
        if ev == "auth_start":
            cur = {"start": t, "tries": [], "end": None, "outcome": None, "assoc": []}
            out.append(cur)
        elif cur is None:
            continue
        elif ev.startswith("auth_try"):
            cur["tries"].append(t)
        elif ev == "authenticated":
            cur["outcome"] = "answered"
            cur["answer"] = t
            cur["end"] = t
        elif ev == "auth_timeout":
            cur["outcome"] = "timeout"
            cur["end"] = t
        elif ev == "assoc_try":
            cur["assoc"].append(t)
        elif ev == "assoc_timeout":
            cur["assoc_outcome"] = "assoc-timeout"
            cur["end"] = t
        elif ev == "associated":
            cur["assoc_outcome"] = "associated"
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("kernel")
    ap.add_argument("--windows")
    ap.add_argument("--tsv", help="write the table here as TSV")
    args = ap.parse_args()
    ev = parse(args.kernel)
    deauths = [t for t, e in ev if e == "deauth"]
    wins = windows(args.windows)
    rows = []
    prev = None
    for a in attempts(ev):
        join = next((w for w in wins if w[2] <= a["start"] <= w[3]), None)
        last_deauth = max((d for d in deauths if d < a["start"]), default=None)
        tries = a["tries"]
        gaps = [round((tries[i + 1] - tries[i]) * 1000) for i in range(len(tries) - 1)]
        if a["outcome"] == "timeout" and tries:
            gaps.append(round((a["end"] - tries[-1]) * 1000))
        prep = round((tries[0] - a["start"]) * 1000) if tries else None
        if a["outcome"] == "answered":
            fail = "-"
            reply = round((a["answer"] - tries[-1]) * 1000)
        else:
            reply = None
            fail = "fast" if gaps and max(gaps) < 20 else ("slow" if gaps and max(gaps) < 90 else "mixed")
        place = 1 if prev is None or (last_deauth is not None and prev["start"] < last_deauth) else prev["place"] + 1
        row = {
            "join": join[0] if join else "?",
            "band": join[1] if join else "?",
            "place": place,
            "t": a["start"],
            "since_deauth": round(a["start"] - last_deauth, 2) if last_deauth is not None else None,
            "since_prev_end": round(a["start"] - prev["end"], 2) if prev and prev["end"] else None,
            "prev": (prev["outcome"] + ("/" + prev["fail"] if prev["fail"] != "-" else "")) if prev else "-",
            "prep_ms": prep,
            "tries": len(tries),
            "gaps": gaps,
            "kinds": [kind(g) for g in gaps] if a["outcome"] == "timeout" else [],
            "outcome": a["outcome"],
            "fail": fail,
            "reply_ms": reply,
            "assoc": a.get("assoc_outcome", "-"),
        }
        row["fail_detail"] = fail
        prev = dict(row)
        prev["end"] = a["end"]
        prev["start"] = a["start"]
        prev["fail"] = fail
        rows.append(row)

    cols = ["join", "band", "place", "since_deauth", "since_prev_end", "prev", "prep_ms", "gaps", "outcome", "fail",
            "reply_ms", "assoc"]
    out = [ "\t".join(cols) ]
    for r in rows:
        out.append("\t".join("-" if r[c] is None else (",".join(map(str, r[c])) if isinstance(r[c], list) else str(r[c]))
                             for c in cols))
    text = "\n".join(out) + "\n"
    sys.stdout.write(text)
    if args.tsv:
        with open(args.tsv, "w", encoding="utf-8") as fh:
            fh.write(text)

    def bucket_since_deauth(r):
        s = r["since_deauth"]
        if r["place"] != 1 or s is None:
            return None
        return "first of a join, %s s after the deauthentication" % ("< 2.45" if s < 2.45 else ">= 2.45")

    def bucket_since_prev(r):
        s = r["since_prev_end"]
        if r["place"] == 1 or s is None:
            return None
        for lim, name in ((0.5, "0.3-0.5 s"), (2.0, "1.2-1.4 s"), (6.0, "4.5-4.7 s"), (99, "9-14 s")):
            if s < lim:
                return "retry %s after a failed attempt" % name

    print()
    print("Outcomes grouped (answered / attempts):")
    groups = collections.OrderedDict()
    for r in rows:
        for key in (bucket_since_deauth(r), bucket_since_prev(r),
                    "band %s" % r["band"],
                    "after a %s attempt" % r["prev"] if r["place"] != 1 else None,
                    "prep %s ms" % ("<= 14" if (r["prep_ms"] or 0) <= 14 else ">= 15")):
            if key is None:
                continue
            g = groups.setdefault(key, [0, 0])
            g[1] += 1
            g[0] += r["outcome"] == "answered"
    for k, (a, n) in groups.items():
        print("  %-62s %2d / %2d" % (k, a, n))


if __name__ == "__main__":
    main()
