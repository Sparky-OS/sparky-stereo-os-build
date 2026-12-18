// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// What a DLNA television says it plays (row 888, continuation 2): its Sink (ConnectionManager:1 GetProtocolInfo), matched
// by ConnectionManager's own rule and read for the DLNA profile names, which tell the video codec, the raster, the frame
// rate and the sound of an MPEG transport stream the set takes.
#pragma once

#include "devicetable.h"

#include <QList>
#include <QString>
#include <QStringList>

namespace Throw
{

namespace DlnaSink
{
// the MIME spellings of an MPEG transport stream, each with where it was found (dlnasink.cpp)
struct Spelling {
    QString mime;
    bool timestamped; // the 192-byte packets of the DLNA "_T" profiles
    QString source;
};
const QList<Spelling> &transportStreamSpellings();

// ConnectionManager:1 2.5.2: "Control points can match protocol info by (protocol independent) string comparison operations
// on the <protocol>, <network> and <contentFormat> elements, taking into account the '*' wildcard which 'matches' with
// anything. The <additionalInfo> part does not need to match between source and sink."
bool matches(const QString &sinkEntry, const QString &protocol, const QString &network, const QString &contentFormat);

// the DLNA.ORG_PN of an entry's fourth field ("" when it names none)
QString profileName(const QString &sinkEntry);

struct Reading {
    enum class Video {
        H264, // a profile name says H.264 in MPEG-TS
        NotSaid, // MPEG-TS is listed without a profile name that tells its codec: tried, and the set's answer told
        OtherCodecOnly, // MPEG-TS is listed only with profile names of another codec (MPEG-2 video)
        NoTransportStream, // no entry takes an MPEG transport stream over HTTP
    };
    Video video = Video::NoTransportStream;
    QString mime; // the spelling the stream is announced with: one the set lists
    bool timestamped = false;
    QString entry; // the Sink entry the spelling comes from, as the set wrote it
    QStringList profiles; // the H.264 transport stream profile names it lists
    QStringList otherProfiles; // the transport stream profile names of another codec
    QList<Mode> modes; // what those profile names allow, best first; empty when they say nothing of the raster
    QStringList sounds; // the sounds they allow that a Throw carries in MPEG-TS, in Codecs::sounds() order; empty: not said
    QStringList otherSounds; // the sounds they name that a Throw does not carry in MPEG-TS (named in a sentence)
    int entriesRead = 0;
};
Reading read(const QStringList &sink);
}

} // namespace Throw
