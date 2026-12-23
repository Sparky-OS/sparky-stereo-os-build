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

// What the set takes, read from ONE entry of its Sink (row 888, continuation 3, settled 6: modes, sounds and spelling are
// never a union of several entries, which no single profile of the set may list). The entry is the best of the H.264
// entries by this order: the largest raster, then the highest rate, then the 188-byte packets, then the set's own order;
// an entry whose only sounds a Throw cannot carry comes after every other. A mode or a sound the person chose steers the
// pick to the best entry that lists it.
struct Reading {
    enum class Video {
        H264, // a profile name says H.264 in MPEG-TS
        NotSaid, // MPEG-TS is listed without a profile name that tells its codec: tried, and the set's answer told
        OtherCodecOnly, // MPEG-TS is listed only with profile names of another codec (MPEG-2 video)
        ProtectedOnly, // MPEG-TS is listed only with DTCP link protection, an encrypted stream a Throw does not make
        NoTransportStream, // no entry takes an MPEG transport stream over HTTP
    };
    Video video = Video::NoTransportStream;
    QString mime; // the spelling the stream is announced with: the chosen entry's
    bool timestamped = false;
    QString entry; // the chosen Sink entry, as the set wrote it
    QString profile; // its DLNA profile name ("" when it names none)
    QStringList profiles; // every H.264 transport stream profile name it lists
    QStringList otherProfiles; // the transport stream profile names of another codec
    QStringList protectedProfiles; // the DTCP_ profile names (link-protected streams)
    QList<Mode> modes; // the chosen entry's modes, best first; empty when its profile name says nothing of the raster
    QStringList sounds; // the chosen entry's sounds a Throw carries in MPEG-TS, in Codecs::sounds() order; empty: not said
    QStringList otherSounds; // the chosen entry's sounds a Throw does not carry in MPEG-TS (named in a sentence)
    QList<Mode> allModes; // every mode any one H.264 entry lists, best first: what the person may choose from
    QStringList allSounds; // every sound any one H.264 entry lists that a Throw carries: what the person may choose from
    // every mode and sound that one H.264 entry holds together (an entry that names no sound holds stereo AAC, said), best
    // mode first: a mode and a sound the person chooses must be one of these (row 888, continuation 4, settled 5)
    struct Combination {
        Mode mode;
        QString sound;
        bool soundSaid = true;
    };
    QList<Combination> combinations;
    // one entry holds this mode with this sound ("" for either: any)
    bool holds(const QString &mode, const QString &sound) const;
    int entriesRead = 0;
};
Reading read(const QStringList &sink, const QString &wantedMode = QString(), const QString &wantedSound = QString());
}

} // namespace Throw
