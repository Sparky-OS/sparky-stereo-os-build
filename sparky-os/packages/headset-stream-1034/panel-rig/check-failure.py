# SPDX-License-Identifier: GPL-3.0-or-later
"""Only an actual priority 4 record from the server counts."""
import json
import os
import sys
from pathlib import Path

case = os.environ["RIG_FAILURE"]
refusal = "Virtual panel configuration could not be applied"
events = {
    "screencast": ('failed("' + refusal + '")', "KWin reported a screen capture error. " + refusal + ". Changing settings on the phone will not fix this."),
    "session": ("RIG missing request", "The computer could not start screen capture. Reconnect the headset."),
    "tracking": ("RIG denied grant", "The computer could not set up headset tracking. Reconnect the headset."),
    "video": ("RIG video closed", "The video stream closed unexpectedly. Reconnect the headset."),
    "control": ("Started Plasma session", ""),
}


def require(condition, reason):
    if not condition:
        sys.exit("FAIL " + case + " " + reason)


root = Path("/tmp/row")
server = (root / "server.log").read_text(errors="replace")
summary = json.loads((root / "receiver-summary.json").read_text())
trigger, sentence = events[case]
require(trigger in server, "missing trigger")
require("Approved native panel control channel" in (root / "discovery.log").read_text(), "missing approval")
login = "New client connected" in server
print("Observed", trigger, "signed in", login, "frames", summary["framesTaken"], "failure", summary["failureName"])
if case in ("screencast", "session", "video"):
    require(login and summary["failure"] != 0, "missing disconnect")
elif case == "control":
    require(login and summary["failure"] == 0 and summary["eyesMatched"] > 10, "no stream")
if os.environ.get("RIG_NOTICE"):
    enabled = os.environ["RIG_NOTICE"] == "yes"
    notices = root / "notices"
    data = [json.loads(line) for line in notices.read_text().splitlines()] if notices.exists() else []
    expected = [{"action": "panelFailure", "code": case, "detail": refusal if case == "screencast" else ""}]
    attempts = server.count(trigger) if case == "tracking" else 1
    require(data == (expected * attempts if enabled and sentence else []), "wrong control notice")
    require((root / "negotiated").exists() == enabled, "wrong capability reply")
    print("PASS TLS control", "opt-in" if enabled else "legacy", data)
records = [json.loads(line) for line in sys.stdin]
messages = [(r["PRIORITY"], r["MESSAGE"], r.get("KRDP_PANEL_FAILURE")) for r in records
            if "KRDP_PANEL_FAILURE" in r or "Flat Headset rig" in r["MESSAGE"]]
# FreeRDP can retry a transport that closed before NLA. Count each refused grant.
count = server.count(trigger) if case == "tracking" else 1
print("Triggers", count, "journal records", len(messages))
expected = [("4", "Flat Headset rig: " + sentence, case)] * count if sentence else []
require(messages == expected, "expected device warning count " + str(len(expected)) + ", got " + str(len(messages)))
if case == "tracking":
    require(not login and summary["framesTaken"] == 0 and summary["failure"] != 0, "refused grant allowed sign-in")
for priority, msg, code in messages:
    print("journalctl _COMM=krdpserver PRIORITY=" + priority, code, msg)
print("PASS", case)
