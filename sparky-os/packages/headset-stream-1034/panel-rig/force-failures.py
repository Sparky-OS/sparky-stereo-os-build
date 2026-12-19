# SPDX-License-Identifier: GPL-3.0-or-later
"""Force named local errors only in a disposable source tree. Never package it."""
import sys
from pathlib import Path

root = Path(sys.argv[1])
if not (root / ".disposable").is_file():
    sys.exit("Use a disposable source copy")


def replace(name, old, new):
    path = root / name
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit("Check injection site in " + name + " for " + old)
    path.write_text(text.replace(old, new))


plasma = "src/PlasmaScreencastV1Session.cpp"
replace(plasma, "#include \"PlasmaScreencastV1Session.h\"", "#include <QTimer>\n#include \"PlasmaScreencastV1Session.h\"")
replace(plasma, "void PlasmaScreencastV1Session::start()\n{", """
void PlasmaScreencastV1Session::start()
{
    const QByteArray fault = qgetenv("RIG_FAILURE");
    if (fault == "shared" || fault == "other" || fault == "sleep" || fault == "unicode") {
        QTimer::singleShot(fault == "sleep" ? 6500 : (fault == "shared" ? 2500 : 50), this, [this, fault] {
            qInfo("RIG compositor error");
            reportError(fault == "unicode" ? QString(511, QLatin1Char('a')) + QString::fromUcs4(U"\U0001f310\\u202eZ")
                                          : QStringLiteral("Invalid virtual panel properties"));
        });
        return;
    }
    if (fault == "session") {
        qInfo("RIG missing request");
        Q_EMIT error();
        return;
    }""")
rdp = "src/RdpConnection.cpp"
replace(rdp, "    BYTE lastDrdynvcState", """    const QByteArray fault = qgetenv("RIG_FAILURE");
    BYTE lastDrdynvcState""")
replace(rdp, "if (d->videoStream->initialize())", """if (fault != "gfx" && d->videoStream->initialize())""")
replace(rdp, "&& drdynvcJoined && drdynvcState == DRDYNVC_STATE_NONE", """&& (fault == "open" || (drdynvcJoined && drdynvcState == DRDYNVC_STATE_NONE))""")
replace(rdp, "if (WTSVirtualChannelManagerOpen(", """if (fault == "open" || WTSVirtualChannelManagerOpen(""")
replace(rdp, "if (WTSVirtualChannelManagerCheckFileDescriptorEx(", """if ((d->state == State::Activated && fault == "check") || WTSVirtualChannelManagerCheckFileDescriptorEx(""")
replace(rdp, "&& cliprdrJoined) {", """&& (cliprdrJoined || fault == "clipboard")) {""")
replace(rdp, "if (!d->clipboard->initialize())", """if (fault == "clipboard" || !d->clipboard->initialize())""")
replace("src/VideoStream.cpp", "if (d->encodedStream && !d->encodedStream->setStereoPacking(d->packing))",
        """if (qgetenv("RIG_FAILURE") == "packing" || (d->encodedStream && !d->encodedStream->setStereoPacking(d->packing)))""")

# Exercise three targeted attempts in one process without enabling multicast.
replace("discovery/PanelDiscovery.cpp", "        inspect(description);", """
        inspect(description);
        if (qgetenv("RIG_FAILURE") == "stranger") {
            QTimer::singleShot(1500, this, [this, description] { inspect(description); });
            QTimer::singleShot(3000, this, [this, description] { inspect(description); });
        }""")

# Fail inputs to the production paths, including two separate encoder generations.
video = "src/VideoStream.cpp"
replace(rdp, "if (handleCount <= 0)", 'if (handleCount <= 0 || (fault == "transport" && d->state == State::Activated))')
replace(video, "const bool supportsProgresive", """
    if (qgetenv("RIG_FAILURE") == "caps") capsInformation.clear();
    const bool supportsProgresive""")
replace(video, "if (!h264Disabled() && supportsH264)", 'if (qgetenv("RIG_FAILURE") != "source" && !h264Disabled() && supportsH264)')
for node in ("nodeId", "d->nodeId"):
    call = "!d->sourceStream->createStream(" + node + ", d->pipeWireFd)"
    replace(video, call, 'qgetenv("RIG_FAILURE") == "source" || ' + call)
replace(video, "connect(d->encodedStream.get(), &PipeWireEncodedStream::pictureConversion", """
        if (qgetenv("RIG_FAILURE") == "encoder") {
            QTimer::singleShot(600, d->encodedStream.get(), [this, mode] {
                onEncoderError(mode, QStringLiteral("RIG encoder stopped"));
            });
        }
        connect(d->encodedStream.get(), &PipeWireEncodedStream::pictureConversion""")
