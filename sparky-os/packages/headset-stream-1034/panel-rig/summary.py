# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep a small selection from the debug logs before the tmpfs goes away."""
import re
import sys
from pathlib import Path

private = re.compile(r"password|secret|fingerprint|nonce|private key|access token|credential|NTLM|\bpin=|freerdp://", re.I)
identifiers = re.compile(r"\b[0-9a-f]{12,}\b|\b0x[0-9a-f]+|\d+(?:\.\d+){3}|::ffff:", re.I)


def read(name):
    return Path(name).read_text(errors="replace") if Path(name).exists() else ""


def show(name, pattern, limit=20):
    print(name)
    selected = re.compile(pattern, re.I)
    for line in read(name).splitlines():
        if selected.search(line) and not private.search(line):
            print(identifiers.sub("[masked]", line)[:360])
            limit -= 1
            if not limit:
                break


show("kwin.log", "kwin_screencast|context is lost|guilty|error|failed", 14)
show("link.log", "delivered", 4)
show("support", "OpenGL renderer|OpenGL version")
show("phone.log", ".")
show("discovery.log", ".")
show("server.log", "New client|error|failed|unable|reject|closing|disconnect|session|closed|capture|VAAPI: Mesa|"
     "encoder is|Selected caps|[0-9]+ acknowledged|video queue|refused|stream size|refuses|RDPGFX.*YUV|reason|Throw|"
     "h264_vaapi .*Input frame: 2340x1080", 55)
show("server.log", "ERRINFO_LOGOFF|Closing session|video queue|BIO_read|Video stream closed|Unable to check|"
     "Started Plasma session|encoder is|RDPGFX_CAPVERSION_107")
show("flat-headset.log", "error|refuse|disconnect|failure|connected|DEMAND_ACTIVE|session failed|closed|h264 chosen", 18)
show("flat-headset.log", "desktop connection|Got GFX RDPGFX_CODECID_AVC420", 4)
show("receiver.log", ".", 8)
show("receiver-summary.json", ".")
if re.search("context is lost|guilty", read("kwin.log"), re.I):
    sys.exit("STOP GPU context failure")
