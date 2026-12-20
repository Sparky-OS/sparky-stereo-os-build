# SPDX-License-Identifier: GPL-3.0-or-later
"""Only an actual priority 4 record from the server counts."""
import json
import os
import sys
from pathlib import Path

case = os.environ["RIG_FAILURE"]
refusal = "Virtual panel configuration could not be applied"
events = {
    "other": ("RIG compositor error", "The computer (KWin) reported: Invalid virtual panel properties"),
    "shared": ("RIG compositor error", "The computer (KWin) reported: Invalid virtual panel properties"),
    "closed": (".closed()", "The video stream closed."),
    "gfx": ("New client connected", "The computer could not start headset graphics."),
    "open": ("New client connected", "The computer could not open the remote desktop channels."),
    "check": ("New client connected", "The computer could not process the remote desktop channels."),
    "clipboard": ("New client connected", "The computer could not start the clipboard channel."),
    "packing": ("New client connected", "The computer could not set the headset picture format."),
    "screencast": ('failed("' + refusal + '")', "The computer (KWin) reported: " + refusal + ". Changing settings on the phone will not fix this."),
    "session": ("RIG missing request", "The computer could not start screen capture for the headset. The computer's journal names the cause."),
    "unicode": ("RIG compositor error", "The computer (KWin) reported: " + "a"*511 + "🌐Z"),
    "source": ("Could not create PipeWire source stream", "The computer could not open the PipeWire video source."),
    "caps": ("Client advertised no usable graphics", "The headset offered no graphics format the computer could use."),
    "encoder": ("RIG encoder stopped", "The video encoder stopped twice within 30 seconds."),
    "transport": ("Unable to get transport event handles", "The computer could not obtain the remote desktop transport events."),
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
if case == "shared":
    require(server.count("New client connected") == 2, "expected two sign-ins")
    print("PASS two clients share one capture")
if case != "control":
    require(login and summary["failure"] != 0, "missing disconnect")
elif case == "control":
    require(login and summary["failure"] == 0 and summary["eyesMatched"] > 10, "no stream")
code = {"shared":"screencast", "other":"screencast", "unicode":"screencast", "closed":"video"}.get(case, case)
detail = refusal if case == "screencast" else ("Invalid virtual panel properties" if case in ("other", "shared") else "")
if case == "unicode":
    detail = "a"*511 + "🌐"
if case == "encoder":
    require(server.count(trigger) == 2, "expected two encoder stops")
if os.environ.get("RIG_NOTICE"):
    enabled = os.environ["RIG_NOTICE"] == "yes"
    notices = root / "notices"
    data = [json.loads(line) for line in notices.read_text().splitlines()] if notices.exists() else []
    expected = [{"action": "panelFailure", "code": code, "detail": detail}]
    print("Received notices", data)
    require(data == (expected if enabled and sentence else []), "wrong control notice")
    require((root / "negotiated").exists() == enabled, "wrong capability reply")
    print("PASS TLS control", "opt-in" if enabled else "legacy", data)
records = [json.loads(line) for line in sys.stdin]
messages = [(r["PRIORITY"], r["MESSAGE"], r.get("KRDP_PANEL_FAILURE")) for r in records
            if "KRDP_PANEL_FAILURE" in r or "Flat Headset rig" in r["MESSAGE"]]
print("Triggers", server.count(trigger), "journal records", len(messages))
expected = [("4", "Flat Headset rig: " + sentence, code)] if sentence else []
require(messages == expected, "expected device warning count " + str(len(expected)) + ", got " + str(len(messages)))
for priority, msg, code in messages:
    print("journalctl _COMM=krdpserver PRIORITY=" + priority, code, msg)
print("PASS", case)
