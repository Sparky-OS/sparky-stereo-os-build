# SPDX-License-Identifier: GPL-3.0-or-later
"""Inject only into a throwaway KRdp source copy. Never package this tree."""
import sys
from pathlib import Path

root = Path(sys.argv[1])
if not (root / ".disposable").is_file():
    sys.exit("Use a disposable source copy")


def replace(name, old, new):
    path = root / name
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit("Check injection site in " + name)
    path.write_text(text.replace(old, new))


replace("src/PlasmaScreencastV1Session.cpp", "    if (auto vm = virtualMonitor()) {", """
    if (qgetenv("RIG_FAILURE") == "session") {
        qInfo("RIG missing request");
    } else if (auto vm = virtualMonitor()) {""")
replace("server/PanelSessionService.cpp", "        if (headTracking) {\n            const auto identity",
        '        if (headTracking || qgetenv("RIG_FAILURE") == "tracking") {\n            const auto identity')
replace("server/PanelSessionService.cpp", "grant.remoteInputApproved = true;", """
                    grant.remoteInputApproved = qgetenv("RIG_FAILURE") != "tracking";
                    if (!grant.remoteInputApproved) qInfo("RIG denied grant");""")
replace("server/SessionController.cpp", "        if (state != KRdp::RdpConnection::State::Activated) {", """
        if (state == KRdp::RdpConnection::State::Streaming && qgetenv("RIG_FAILURE") == "video") {
            qInfo("RIG video closed");
            Q_EMIT newConnection->videoStream()->closed();
            return;
        }
        if (state != KRdp::RdpConnection::State::Activated) {""")
