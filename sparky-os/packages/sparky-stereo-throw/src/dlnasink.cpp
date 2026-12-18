// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "dlnasink.h"
#include "codecs.h"

#include <QSet>
#include <algorithm>

namespace Throw
{
namespace DlnaSink
{

const QList<Spelling> &transportStreamSpellings()
{
    // every spelling of an MPEG transport stream found in the specifications and in real Sinks, the first one sent when a
    // set lists the wildcard "*" (the spelling DLNA's own ISO profiles use, and the most frequent in UMS's renderer files)
    static const QList<Spelling> list = {
        {QStringLiteral("video/mpeg"), false,
         QStringLiteral("DLNA's _ISO transport stream profiles (gupnp-dlna data/mpeg-ts.xml:332, MPEG_TS_SD_NA_ISO; VLC "
                        "modules/stream_out/dlna/profile_names.hpp:410, AVC_TS_NA_ISO)")},
        {QStringLiteral("video/vnd.dlna.mpeg-tts"), true,
         QStringLiteral("DLNA's timestamped transport stream profiles (gupnp-dlna data/mpeg-ts.xml:325, MPEG_TS_SD_NA; VLC "
                        "profile_names.hpp:354, AVC_TS_NA_T; UMS renderers/Sony-BraviaEX725.conf:45, the KDL-46EX725's MPEG-TS)")},
        {QStringLiteral("video/mp2t"), false,
         QStringLiteral("the IANA registration's type (registered in RFC 3555; read in UMS renderers/Samsung-TV-2021-1.conf:53 and "
                        "Google-Android-BubbleUPnP-MXPlayer.conf:210)")},
        {QStringLiteral("video/mpegts"), false,
         QStringLiteral("GStreamer's caps name, which GStreamer renderers list as a MIME type (gmediarender 0.0.9's Sink, kept in "
                        "evidence/step6/green3/rows/D-devices.json; gupnp-dlna data/mpeg-ts.xml:10)")},
    };
    return list;
}

namespace
{
bool fieldMatches(const QString &mine, const QString &theirs, Qt::CaseSensitivity cs = Qt::CaseSensitive)
{
    return mine == QLatin1String("*") || theirs == QLatin1String("*") || mine.compare(theirs, cs) == 0;
}

struct Profile {
    enum class Kind { None, H264, Other, Protected };
    Kind kind = Kind::None;
    QList<Mode> modes;
    QStringList sounds;
    QStringList otherSounds;
};

Mode mode(int w, int h, int hz)
{
    return {QSize(w, h), hz};
}

void addSound(Profile &p, const QString &id)
{
    if (!p.sounds.contains(id)) {
        p.sounds.append(id);
    }
}

void addOther(Profile &p, const QString &words)
{
    if (!p.otherSounds.contains(words)) {
        p.otherSounds.append(words);
    }
}

// a DLNA profile name of the AVC transport stream family, read by its parts. The names and what each says are from the
// projects that list them (DLNA's own guidelines are not public): UMS net/pms/dlna/protocolinfo/KnownDLNAOrgProfileName.java
// (the AVC_TS_* entries and their descriptions), VLC modules/stream_out/dlna/profile_names.hpp:340-600, gupnp-dlna
// data/avc.xml and data/mpeg-ts.xml.
//   raster:  HD (HD_, MP_HD, HP_HD, SHP_HD, and the regional NA, EU, JP families: "AVC HD/SD video"), SD (MP_SD, SD),
//            CIF (BL_CIF15, BL_CIF30)
//   system:  _24_, _50_, _60_ (UMS: "for 24 Hz system", "for 50 Hz system", "for 60 Hz system"); EU is a 50 Hz system,
//            NA and JP 60 Hz; none named: both
//   sound:   AC3 (AC-3, which the profiles take up to 5.1), EAC3, AAC... and HEAAC... (AAC), MPEG1_L3 (MP3), MPEG1_L2 and LPCM
//            (named, not carried here); NA without a sound part: "AC-3, Enhanced AC-3, MPEG-4 HE-AAC v2 or MPEG-1 Layer II"
//            (UMS, VLC lists A52, EAC3, MP4A, MP2); EU without one: AC-3 and E-AC-3 (VLC profile_names.hpp:500-524)
Profile readProfile(const QString &name)
{
    Profile p;
    const QString pn = name.trimmed().toUpper();
    if (pn.startsWith(QLatin1String("DTCP_"))) {
        // DTCP-IP link protection: an encrypted stream, which a Throw does not make
        p.kind = Profile::Kind::Protected;
        return p;
    }
    if (pn.startsWith(QLatin1String("MPEG_TS_")) || pn.startsWith(QLatin1String("MPEG_PS_")) || pn.startsWith(QLatin1String("MPEG1"))
        || pn.startsWith(QLatin1String("AVC_MP4_")) || pn.startsWith(QLatin1String("HEVC_"))) {
        p.kind = Profile::Kind::Other;
        return p;
    }
    if (!pn.startsWith(QLatin1String("AVC_TS_"))) {
        p.kind = pn.isEmpty() || pn == QLatin1String("*") ? Profile::Kind::None : Profile::Kind::Other;
        return p;
    }
    p.kind = Profile::Kind::H264;
    const QStringList t = pn.mid(7).split(QLatin1Char('_'), Qt::SkipEmptyParts);
    const QString family = t.value(0);
    enum class Raster { Unknown, HD, SD, CIF };
    Raster raster = Raster::Unknown;
    int system = 0;
    int cif = 0;
    for (const QString &w : t) {
        if (w == QLatin1String("HD")) {
            raster = Raster::HD;
        } else if (w == QLatin1String("SD") && raster == Raster::Unknown) {
            raster = Raster::SD;
        } else if (w.startsWith(QLatin1String("CIF"))) {
            raster = Raster::CIF;
            cif = w.mid(3).toInt();
        } else if (w == QLatin1String("24") || w == QLatin1String("50") || w == QLatin1String("60")) {
            system = w.toInt();
        }
    }
    if (family == QLatin1String("NA") || family == QLatin1String("JP")) {
        raster = raster == Raster::Unknown ? Raster::HD : raster;
        system = system ? system : 60;
    } else if (family == QLatin1String("EU") || t.contains(QLatin1String("EU"))) {
        raster = raster == Raster::Unknown ? Raster::HD : raster;
        system = system ? system : 50;
    }
    switch (raster) {
    case Raster::HD:
        if (system == 24) {
            p.modes = {mode(1920, 1080, 24)};
        } else if (system == 50) {
            p.modes = {mode(1920, 1080, 25), mode(1280, 720, 50)};
        } else if (system == 60) {
            p.modes = {mode(1920, 1080, 30), mode(1280, 720, 60)};
        } else {
            p.modes = {mode(1920, 1080, 30), mode(1920, 1080, 25), mode(1280, 720, 60), mode(1280, 720, 50)};
        }
        break;
    case Raster::SD:
        p.modes = system == 50 ? QList<Mode>{mode(720, 576, 25)} : system == 60 ? QList<Mode>{mode(720, 480, 30)} : QList<Mode>{mode(720, 576, 25), mode(720, 480, 30)};
        break;
    case Raster::CIF:
        p.modes = {mode(352, 288, cif == 15 ? 15 : 30)};
        break;
    case Raster::Unknown:
        break;
    }
    bool soundSaid = false;
    for (int i = 0; i < t.size(); ++i) {
        const QString &w = t.at(i);
        if (w == QLatin1String("AC3")) {
            addSound(p, QStringLiteral("ac3-5.1"));
            soundSaid = true;
        } else if (w == QLatin1String("EAC3")) {
            addSound(p, QStringLiteral("eac3-5.1"));
            soundSaid = true;
        } else if (w.startsWith(QLatin1String("AAC")) || w.startsWith(QLatin1String("HEAAC"))) {
            addSound(p, QStringLiteral("aac"));
            soundSaid = true;
        } else if (w == QLatin1String("MPEG1") && t.value(i + 1) == QLatin1String("L3")) {
            addSound(p, QStringLiteral("mp3"));
            soundSaid = true;
        } else if (w == QLatin1String("MPEG1") && t.value(i + 1) == QLatin1String("L2")) {
            addOther(p, QStringLiteral("MPEG-1 Layer II"));
            soundSaid = true;
        } else if (w == QLatin1String("LPCM")) {
            addOther(p, QStringLiteral("LPCM"));
            soundSaid = true;
        }
    }
    if (!soundSaid && family == QLatin1String("NA")) {
        addSound(p, QStringLiteral("ac3-5.1"));
        addSound(p, QStringLiteral("eac3-5.1"));
        addSound(p, QStringLiteral("aac"));
        addOther(p, QStringLiteral("MPEG-1 Layer II"));
    } else if (!soundSaid && family == QLatin1String("EU")) {
        addSound(p, QStringLiteral("ac3-5.1"));
        addSound(p, QStringLiteral("eac3-5.1"));
    }
    return p;
}

int area(const Mode &m)
{
    return m.size.width() * m.size.height();
}
} // namespace

bool matches(const QString &sinkEntry, const QString &protocol, const QString &network, const QString &contentFormat)
{
    const QString p = sinkEntry.section(QLatin1Char(':'), 0, 0).trimmed();
    const QString n = sinkEntry.section(QLatin1Char(':'), 1, 1).trimmed();
    const QString c = sinkEntry.section(QLatin1Char(':'), 2, 2).trimmed();
    if (sinkEntry.count(QLatin1Char(':')) < 3) {
        return false; // not a protocolInfo of four fields
    }
    // the content format is a MIME type, whose type and subtype names are not case-sensitive (RFC 2045 5.1); the protocol
    // and the network are compared as strings
    return fieldMatches(protocol, p) && fieldMatches(network, n) && fieldMatches(contentFormat, c, Qt::CaseInsensitive);
}

QString profileName(const QString &sinkEntry)
{
    const QString info = sinkEntry.section(QLatin1Char(':'), 3);
    const QStringList params = info.split(QLatin1Char(';'), Qt::SkipEmptyParts);
    for (const QString &param : params) {
        const QString key = param.section(QLatin1Char('='), 0, 0).trimmed();
        if (key.compare(QLatin1String("DLNA.ORG_PN"), Qt::CaseInsensitive) == 0) {
            return param.section(QLatin1Char('='), 1).trimmed();
        }
    }
    return QString();
}

Reading read(const QStringList &sink)
{
    Reading r;
    struct Candidate {
        QString entry;
        const Spelling *spelling = nullptr;
    };
    QList<Candidate> h264;
    QList<Candidate> notSaid;
    QSet<QString> modesSeen;
    QList<Mode> modes;
    QStringList sounds;
    for (const QString &raw : sink) {
        const QString entry = raw.trimmed();
        ++r.entriesRead;
        const Spelling *spelling = nullptr;
        for (const Spelling &s : transportStreamSpellings()) {
            if (matches(entry, QStringLiteral("http-get"), QStringLiteral("*"), s.mime)) {
                spelling = &s;
                break;
            }
        }
        if (!spelling) {
            continue;
        }
        const QString pn = profileName(entry);
        const Profile p = readProfile(pn);
        // a set that lists "*" as the MIME type with a profile name: the spelling that profile is announced with
        const QString theirs = entry.section(QLatin1Char(':'), 2, 2).trimmed();
        if (theirs == QLatin1String("*") && p.kind == Profile::Kind::H264) {
            const bool t = !pn.toUpper().endsWith(QLatin1String("_ISO"));
            spelling = &transportStreamSpellings().at(t ? 1 : 0);
        }
        switch (p.kind) {
        case Profile::Kind::H264:
            h264.append({entry, spelling});
            r.profiles.append(pn);
            for (const Mode &m : p.modes) {
                if (!modesSeen.contains(m.text())) {
                    modesSeen.insert(m.text());
                    modes.append(m);
                }
            }
            for (const QString &s : p.sounds) {
                if (!sounds.contains(s)) {
                    sounds.append(s);
                }
            }
            for (const QString &s : p.otherSounds) {
                if (!r.otherSounds.contains(s)) {
                    r.otherSounds.append(s);
                }
            }
            break;
        case Profile::Kind::None:
            notSaid.append({entry, spelling});
            break;
        case Profile::Kind::Other:
            r.otherProfiles.append(pn);
            break;
        case Profile::Kind::Protected:
            break;
        }
    }
    std::stable_sort(modes.begin(), modes.end(), [](const Mode &a, const Mode &b) {
        return area(a) != area(b) ? area(a) > area(b) : a.hz > b.hz;
    });
    r.modes = modes;
    for (const Sound &s : Codecs::sounds()) {
        if (sounds.contains(s.id)) {
            r.sounds.append(s.id);
        }
    }
    const QList<Candidate> &use = !h264.isEmpty() ? h264 : notSaid;
    if (!use.isEmpty()) {
        r.video = !h264.isEmpty() ? Reading::Video::H264 : Reading::Video::NotSaid;
        // the 188-byte form where the set lists it, else the first it lists
        const Candidate *pick = &use.first();
        for (const Candidate &c : use) {
            if (!c.spelling->timestamped) {
                pick = &c;
                break;
            }
        }
        const QString theirs = pick->entry.section(QLatin1Char(':'), 2, 2).trimmed();
        r.mime = theirs == QLatin1String("*") ? pick->spelling->mime : theirs;
        r.timestamped = pick->spelling->timestamped;
        r.entry = pick->entry;
        if (r.video == Reading::Video::NotSaid) {
            r.modes.clear();
            r.sounds.clear();
        }
    } else if (!r.otherProfiles.isEmpty()) {
        r.video = Reading::Video::OtherCodecOnly;
    }
    return r;
}

} // namespace DlnaSink
} // namespace Throw
