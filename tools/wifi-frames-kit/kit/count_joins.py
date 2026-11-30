#!/usr/bin/env python3
"""Count a Wi-Fi client's join attempts from the kernel's own log lines (mac80211, net/mac80211/mlme.c).

An attempt starts at "IF: authenticate with AP". It is answered when "IF: authenticated" follows, answered at the
first frame when that comes after "send auth ... (try 1/3)", and it times out at "authentication with AP timed out".
Association is counted the same way ("associate with ... (try n/3)", "associated", "association with ... timed out").

The gap between two tries tells what the card's transmit status said, because mac80211 picks the next timeout from
it (v7.3.4, net/mac80211/mlme.c:9013-9031 and 9104-9124):
  * no acknowledgement (TX status ack=0)  -> the next try at once (timeout = jiffies - 1): gap under 90 ms;
  * acknowledged, no answer heard         -> wait IEEE80211_AUTH_TIMEOUT_SHORT (HZ/10, 100 ms): gap 90 to 400 ms;
  * no transmit status at all             -> wait IEEE80211_AUTH_TIMEOUT_LONG (HZ/2, 500 ms): gap 400 to 1500 ms;
  * acknowledged, with SAE (WPA3)          -> wait IEEE80211_AUTH_TIMEOUT_SAE (2 s, mlme.c:9110-9122): gap 1500 to
                                              2600 ms, counted as acked-no-answer (an SAE join also shows two
                                              "authenticate with" lines, the commit and the confirm).
The gaps need sub-second times: journal JSON (journalctl -k -o json) gives them; plain syslog lines (second
resolution) give the counts only.

Input:  journal JSON lines, or plain syslog lines ("Mon DD HH:MM:SS host kernel: IF: ...").
Options:
  --iface IF            the interface (default: any)
  --band ADDR=LABEL     which band an access point is on (repeatable); the label is printed, the address never is
  --windows FILE        join windows written by measure.sh: id, band, start and end (monotonic us), NM result
  --until HH:MM:SS      ignore plain lines after this time (to compare with a count made earlier)
  --attempts FILE       write one TSV line per attempt
  --supplicant FILE     wpa_supplicant's journal (journalctl -u wpa_supplicant -o json): its "SME: Trying to
                        authenticate with ADDR (... freq=N MHz)" lines give each attempt's frequency, and the band is
                        taken from it. The band of an attempt is never the access point a run asked for: after a
                        failed attempt NetworkManager may go to another access point of the same network on the other
                        band (row 1019: answers on 2.4 GHz were once counted as 5 GHz that way).
Output: one summary line per band (measured), and with --windows one line per join, naming the band each join was
pinned to and the bands its attempts really used.
"""
import argparse
import collections
import json
import re
import sys

MAC = r"(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}"
EVENTS = [
    ("auth_start", re.compile(r"(\S+): authenticate with (%s)" % MAC)),
    ("auth_try", re.compile(r"(\S+): send auth to (%s) \(try (\d)/(\d)\)" % MAC)),
    ("authenticated", re.compile(r"(\S+): authenticated$")),
    ("auth_timeout", re.compile(r"(\S+): authentication with (%s) timed out" % MAC)),
    ("assoc_try", re.compile(r"(\S+): associate with (%s) \(try (\d)/(\d)\)" % MAC)),
    ("associated", re.compile(r"(\S+): associated$")),
    ("assoc_timeout", re.compile(r"(\S+): association with (%s) timed out" % MAC)),
    ("deauth", re.compile(r"(\S+): deauthenticat\w+ from (%s) by local choice \(Reason: (\d+)" % MAC)),
    ("aborting", re.compile(r"(\S+): aborting authentication with (%s)" % MAC)),
]
SYSLOG = re.compile(r"^(\w{3}\s+\d+ (\d\d:\d\d:\d\d)) \S+ kernel: (.*)$")


def read(lines, until):
    """Yield (time_us or None, clock_text, message) from journal JSON or plain syslog lines."""
    for line in lines:
        line = line.rstrip("\n")
        if not line:
            continue
        if line.startswith("{"):
            rec = json.loads(line)
            msg = rec.get("MESSAGE", "")
            if isinstance(msg, list):
                msg = bytes(msg).decode("utf-8", "replace")
            t = rec.get("_SOURCE_MONOTONIC_TIMESTAMP") or rec.get("__MONOTONIC_TIMESTAMP")
            yield (int(t) if t else None), "", msg
            continue
        m = SYSLOG.match(line)
        if m:
            if until and m.group(2) > until:
                return
            yield None, m.group(2), m.group(3)


def gap_kind(ms, band=None):
    """an acknowledged try waits IEEE80211_AUTH_TIMEOUT_SHORT (100 ms) after its status, so under 90 ms is always
    "no-ack"; a longer gap reads "acknowledged" only on 5 or 6 GHz, where an unacknowledged try reports in about
    10 ms. At 1 Mb/s on 2.4 GHz the card's unacknowledged tries took 41 to 104 ms and once 477 ms to report (row 1019,
    2026-11-30), so there, and when the band is not known, such a gap is "unclear" (as peer_steps.py)."""
    if ms is None:
        return "?"
    if ms < 90:
        return "no-ack"
    if 1500 <= ms < 2600:
        return "acked-no-answer"
    if band not in ("5GHz", "6GHz"):
        return "unclear" if ms < 600 else "no-tx-status"
    if ms < 400:
        return "acked-no-answer"
    return "no-tx-status"


def attempts(records, iface):
    cur = None
    out = []
    for t, clock, msg in records:
        for kind, rx in EVENTS:
            m = rx.search(msg)
            if not m:
                continue
            if iface and m.group(1) != iface:
                break
            if kind == "auth_start":
                cur = {"ap": m.group(2).lower(), "t0": t, "clock": clock, "tries": [], "auth_ok": False,
                       "auth_try": None, "auth_timeout": False, "assoc_tries": [], "assoc_ok": False,
                       "assoc_timeout": False, "t_assoc": None, "deauth_reason": None, "t_end": None}
                out.append(cur)
            elif cur is None:
                pass
            elif kind == "auth_try":
                cur["tries"].append(t)
            elif kind == "authenticated":
                cur["auth_ok"] = True
                cur["auth_try"] = len(cur["tries"])
                cur["t_auth"] = t
            elif kind == "auth_timeout":
                cur["auth_timeout"] = True
                cur["t_end"] = t
            elif kind == "assoc_try":
                cur["assoc_tries"].append(t)
            elif kind == "associated":
                cur["assoc_ok"] = True
                cur["t_assoc"] = t
            elif kind == "assoc_timeout":
                cur["assoc_timeout"] = True
                cur["t_end"] = t
            elif kind == "deauth" and cur["assoc_ok"] and cur["deauth_reason"] is None:
                cur["deauth_reason"] = int(m.group(3))
                cur["t_deauth"] = t
            break
    return out


SME = re.compile(r"SME: Trying to authenticate with (%s) .*freq=(\d+) MHz" % MAC)


def supplicant_freqs(path):
    """(monotonic us, address, MHz) of every SME authentication line in wpa_supplicant's journal JSON"""
    out = []
    for line in open(path, encoding="utf-8", errors="replace"):
        line = line.strip()
        if not line.startswith("{"):
            continue
        rec = json.loads(line)
        msg = rec.get("MESSAGE", "")
        if isinstance(msg, list):
            msg = bytes(msg).decode("utf-8", "replace")
        m = SME.search(msg)
        t = rec.get("__MONOTONIC_TIMESTAMP") or rec.get("_SOURCE_MONOTONIC_TIMESTAMP")
        if m and t:
            out.append((int(t), m.group(1).lower(), int(m.group(2))))
    return out


def band_of(mhz):
    return "2.4GHz" if mhz < 3000 else ("5GHz" if mhz < 5935 else "6GHz")


def gaps(ts, t_end, ended):
    """Gaps between consecutive tries, and from the last try to its end line when there is one (time or not)."""
    seq = list(ts) + ([t_end] if ended else [])
    res = []
    for a, b in zip(seq, seq[1:]):
        res.append(None if a is None or b is None else (b - a) / 1000.0)
    return res


def describe(a):
    if a["auth_timeout"]:
        g = gaps(a["tries"], a["t_end"], True)
    else:
        g = gaps(a["tries"], a.get("t_auth"), a["auth_ok"])
    a["gap_ms"] = g
    a["gap_kind"] = [gap_kind(x) for x in g[:-1]] if a["auth_ok"] else [gap_kind(x) for x in g]
    if a["assoc_ok"]:
        a["outcome"] = "associated"
    elif a["assoc_timeout"]:
        a["outcome"] = "assoc-timeout"
    elif a["auth_timeout"]:
        a["outcome"] = "auth-timeout"
    elif a["auth_ok"]:
        a["outcome"] = "authenticated-only"
    else:
        a["outcome"] = "unfinished"
    if a["t0"] is not None and a["t_assoc"] is not None:
        a["ms_to_assoc"] = (a["t_assoc"] - a["t0"]) / 1000.0
    else:
        a["ms_to_assoc"] = None
    return a


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("logs", nargs="*", help="files (default: standard input)")
    ap.add_argument("--iface")
    ap.add_argument("--band", action="append", default=[])
    ap.add_argument("--windows")
    ap.add_argument("--until")
    ap.add_argument("--attempts")
    ap.add_argument("--supplicant")
    ap.add_argument("--freq", type=int, default=None,
                    help="the access point's frequency in MHz, for reading retry gaps when no line gives an attempt's "
                         "frequency and the --band label is not a band (gap_kind)")
    args = ap.parse_args()

    bands = {}
    for item in args.band:
        addr, _, label = item.partition("=")
        if not re.fullmatch(MAC, addr) or not label:
            sys.exit("--band wants ADDR=LABEL")
        bands[addr.lower()] = label

    srcs = [open(p, encoding="utf-8", errors="replace") for p in args.logs] or [sys.stdin]
    recs = [r for s in srcs for r in read(s, args.until)]
    atts = [describe(a) for a in attempts(recs, args.iface)]

    windows = []
    if args.windows:
        for line in open(args.windows, encoding="utf-8"):
            if line.startswith("#") or not line.strip():
                continue
            jid, band, start, end, result, ms = line.rstrip("\n").split("\t")[:6]
            windows.append({"id": jid, "band": band, "start": int(start), "end": int(end), "result": result,
                            "nm_ms": ms, "atts": []})
        for a in atts:
            for w in windows:
                if a["t0"] is not None and w["start"] <= a["t0"] <= w["end"]:
                    w["atts"].append(a)
                    a["pinned"] = w["band"]
                    break
    sme = supplicant_freqs(args.supplicant) if args.supplicant else []
    for a in atts:
        # the last SME line for the same access point, at most 3 s before the attempt's first kernel line
        cand = [f for t, addr, f in sme if addr == a["ap"] and a["t0"] is not None and 0 <= a["t0"] - t <= 3000000]
        if cand:
            a["mhz"] = cand[-1]
            a["band"] = band_of(cand[-1])
        else:
            a["band"] = bands.get(a["ap"], "unknown band (no frequency read)")
        # the gap reading depends on the band (gap_kind): read again now that the band is known
        gband = a["band"] if a["band"] in ("2.4GHz", "5GHz", "6GHz") else (band_of(args.freq) if args.freq else None)
        g = a["gap_ms"][:-1] if a["auth_ok"] else a["gap_ms"]
        a["gap_kind"] = [gap_kind(x, gband) for x in g]

    if args.attempts:
        with open(args.attempts, "w", encoding="utf-8") as f:
            f.write("#band\tclock\tauth_tries\tanswered_at_try\toutcome\tassoc_tries\tgaps_ms\tgap_kinds\tms_to_assoc"
                    "\tdeauth_reason\n")
            for a in atts:
                f.write("%s\t%s\t%d\t%s\t%s\t%d\t%s\t%s\t%s\t%s\n" % (
                    a["band"], a["clock"], len(a["tries"]), a["auth_try"] or "-", a["outcome"], len(a["assoc_tries"]),
                    ",".join("?" if x is None else "%.0f" % x for x in a["gap_ms"]) or "-",
                    ",".join(a["gap_kind"]) or "-",
                    "-" if a["ms_to_assoc"] is None else "%.0f" % a["ms_to_assoc"],
                    a["deauth_reason"] if a["deauth_reason"] is not None else "-"))

    per = collections.OrderedDict()
    for a in atts:
        c = per.setdefault(a["band"], collections.Counter())
        c["attempts"] += 1
        c["answered"] += a["auth_ok"]
        c["answered_first_frame"] += a["auth_ok"] and a["auth_try"] == 1
        c["auth_timeouts"] += a["auth_timeout"]
        c["associated"] += a["assoc_ok"]
        c["associated_first_frame"] += a["assoc_ok"] and len(a["assoc_tries"]) == 1
        c["assoc_timeouts"] += a["assoc_timeout"]
        for k in a["gap_kind"]:
            c["gap_" + k.replace("-", "_")] += 1
    for band, c in per.items():
        print("band %s: attempts %d, answered %d (at the first frame %d), auth timeouts %d, associated %d (first "
              "frame %d), assoc timeouts %d; retry gaps: no-ack %d, acked-no-answer %d, no-tx-status %d, unknown %d"
              "%s"
              % (band, c["attempts"], c["answered"], c["answered_first_frame"], c["auth_timeouts"], c["associated"],
                 c["associated_first_frame"], c["assoc_timeouts"], c["gap_no_ack"], c["gap_acked_no_answer"],
                 c["gap_no_tx_status"], c["gap_?"],
                 ", unclear %d (a gap of 90 to 600 ms off 5 GHz: no-ack or acknowledged, the status latency decides)"
                 % c["gap_unclear"] if c["gap_unclear"] else ""))
    off = [a for a in atts if a.get("pinned") and a["band"] in ("2.4GHz", "5GHz", "6GHz") and a["band"] != a["pinned"]]
    if off:
        print("attempts on another band than the one the join was pinned to: %d (counted under the band measured)"
              % len(off))
    for w in windows:
        a = w["atts"]
        print("join %s (pinned %s): NM %s in %s ms; attempts %d (bands %s), auth tries %s, outcome %s" % (
            w["id"], w["band"], w["result"], w["nm_ms"], len(a), ",".join(x["band"] for x in a) or "-",
            "+".join(str(len(x["tries"])) for x in a) or "0",
            ",".join(x["outcome"] for x in a) or "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
