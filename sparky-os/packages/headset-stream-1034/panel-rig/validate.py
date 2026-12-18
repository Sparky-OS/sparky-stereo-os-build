# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the events before the rig receiver signs out."""
import json
import os
import subprocess
import sys
from pathlib import Path

def read(name):
    return Path(name).read_text(errors="replace")

def require(condition, description):
    if not condition:
        raise SystemExit("FAIL " + description)

gpu = os.environ["GPU"]
link = os.environ["LINK"]
renderer = "NVIDIA GeForce RTX 3060" if gpu == "nvidia" else "AMD Radeon Graphics (radeonsi, renoir"
encoder = "h264_nvenc" if gpu == "nvidia" else "h264_vaapi"
require("OpenGL renderer string: " + renderer in read("support"), "KWin renderer")
require("Approved native panel control channel (" + link + ")" in read("discovery.log"), "lease approval")
server = read("server.log")
if os.environ.get("WRONG_PIN") == "1":
    s = json.loads(read("receiver-summary.json"))
    require(s["state"] == "3" and s["framesTaken"] == 0, "wrong pin must be rejected")
    require("New client connected" not in server, "wrong pin reached sign-in")
    if os.environ.get("REPLICA_SOURCE"):
    require(subprocess.call([sys.executable, "-I", "/scripts/fit.py", "measure"]) == 0, "decoded geometry")
print("PASS lease, wrong certificate pin refused before sign-in")
    raise SystemExit(0)
require("New client connected" in server, "post-connect")
if os.environ.get("REPLICA_SOURCE"):
    config = json.loads((Path.home() / ".config/kwinoutputconfig.json").read_text())
    outputs = next(group["data"] for group in config if group["name"] == "outputs")
    setups = next(group["data"] for group in config if group["name"] == "setups")
    require(len(outputs) == 2, "expected one source and one panel")
    source = next(output for output in outputs if output["connectorName"] == "Virtual-0")
    panel = next(output for output in outputs if output is not source)
    require(any(row.get("replicationSource") == source["uuid"] and row["enabled"]
                and outputs[row["outputIndex"]] is panel
                for setup in setups for row in setup["outputs"]), "saved replica")
    size = f'{panel["mode"]["width"]}x{panel["mode"]["height"]}'
    print("Restored Fit replica, automatic desktop", size, "transmission bound 2340x1080")
    require(panel["automaticMode"] and size == os.environ["FH_RIG_SOURCE_PICTURES"],
            "automatic mode must keep the source size in each eye")
require("Started Plasma session" in server, "screencast")
require(encoder in server, "hardware encoder " + encoder)
height = 658 if os.environ.get("REPLICA_SOURCE") == "1920x1080" else 1080
require(f"QSize(2340, {height})" in read("kwin.log"), "stream size")
client = read("flat-headset.log")
require("Got GFX RDPGFX_CODECID_AVC420" in client, "AVC420 surface")
s = json.loads(read("receiver-summary.json"))
require(s["state"] == "2" and s["failure"] == 0, "receiver stayed connected until sign-out")
require(s["framesTaken"] > 10 and s["eyesMatched"] == s["framesTaken"], "matching frame numbers")
if os.environ.get("REPLICA_SOURCE"):
    require(subprocess.call([sys.executable, "-I", "/scripts/fit.py", "measure"]) == 0, "decoded geometry")
print("PASS lease, RDP login and matched frames", link, gpu, encoder, s["eyesMatched"],
      "at 2340x1080 AVC420, first frame after", s["firstFrameSeconds"], "s")
