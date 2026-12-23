// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "dlnasink.h"
#include "codecs.h"

#include <QSet>
#include <algorithm>
#include <functional>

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
         QStringLiteral("GStreamer's caps name, which GStreamer renderers list as a MIME type (gmediarender 0.0.9's own Sink; gupnp-dlna "
                        "data/mpeg-ts.xml:10)")},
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

bool Reading::holds(const QString &mode, const QString &sound) const
{
    const Mode m = Mode::parse(mode);
    for (const Combination &c : combinations) {
        if ((mode.isEmpty() || c.mode == m) && (sound.isEmpty() || c.sound == sound)) {
            return true;
        }
    }
    return false;
}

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

Reading read(const QStringList &sink, const QString &wantedMode, const QString &wantedSound)
{
    Reading r;
    struct Candidate {
        int order = 0; // its place in the Sink
        QString entry;
        const Spelling *spelling = nullptr;
        QString profile;
        Profile p;
    };
    QList<Candidate> h264;
    QList<Candidate> notSaid;
    QSet<QString> modesSeen;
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
            h264.append({r.entriesRead, entry, spelling, pn, p});
            r.profiles.append(pn);
            for (const Mode &m : p.modes) {
                if (!modesSeen.contains(m.text())) {
                    modesSeen.insert(m.text());
                    r.allModes.append(m);
                }
            }
            for (const QString &s : p.sounds) {
                if (!r.allSounds.contains(s)) {
                    r.allSounds.append(s);
                }
            }
            break;
        case Profile::Kind::None:
            notSaid.append({r.entriesRead, entry, spelling, pn, p});
            break;
        case Profile::Kind::Other:
            r.otherProfiles.append(pn);
            break;
        case Profile::Kind::Protected:
            r.protectedProfiles.append(pn);
            break;
        }
    }
    const auto byMode = [](const Mode &a, const Mode &b) {
        return area(a) != area(b) ? area(a) > area(b) : a.hz > b.hz;
    };
    std::stable_sort(r.allModes.begin(), r.allModes.end(), byMode);
    QStringList allSounds;
    for (const Sound &s : Codecs::sounds()) {
        if (r.allSounds.contains(s.id)) {
            allSounds.append(s.id);
        }
    }
    r.allSounds = allSounds;
    // the combinations one entry holds: its modes (the settled 1920x1080 at 30 when no entry says any) with each sound it
    // names that a Throw carries, or stereo AAC when it names none
    for (const Candidate &c : std::as_const(h264)) {
        QList<Mode> modes = c.p.modes;
        if (modes.isEmpty() && r.allModes.isEmpty()) {
            modes = {mode(1920, 1080, 30)};
        }
        QStringList sounds;
        bool said = true;
        for (const Sound &s : Codecs::sounds()) {
            if (c.p.sounds.contains(s.id)) {
                sounds.append(s.id);
            }
        }
        if (sounds.isEmpty() && c.p.otherSounds.isEmpty()) {
            sounds = {QStringLiteral("aac")};
            said = false;
        }
        for (const Mode &m : std::as_const(modes)) {
            for (const QString &s : std::as_const(sounds)) {
                bool seen = false;
                for (const Reading::Combination &k : std::as_const(r.combinations)) {
                    seen = seen || (k.mode == m && k.sound == s);
                }
                if (!seen) {
                    r.combinations.append({m, s, said});
                }
            }
        }
    }
    std::stable_sort(r.combinations.begin(), r.combinations.end(), [](const Reading::Combination &a, const Reading::Combination &b) {
        return area(a.mode) != area(b.mode) ? area(a.mode) > area(b.mode) : a.mode.hz > b.mode.hz;
    });
    // the sounds the person may choose from are those of the combinations, stereo AAC included where an entry names none
    allSounds.clear();
    for (const Sound &s : Codecs::sounds()) {
        for (const Reading::Combination &k : std::as_const(r.combinations)) {
            if (k.sound == s.id) {
                allSounds.append(s.id);
                break;
            }
        }
    }
    r.allSounds = allSounds;
    if (h264.isEmpty() && notSaid.isEmpty()) {
        r.video = !r.otherProfiles.isEmpty() ? Reading::Video::OtherCodecOnly
            : !r.protectedProfiles.isEmpty() ? Reading::Video::ProtectedOnly
                                              : Reading::Video::NoTransportStream;
        return r;
    }
    const Candidate *pick = nullptr;
    if (!h264.isEmpty()) {
        r.video = Reading::Video::H264;
        // the person's mode and sound steer the pick to the entries that list them; when none does, every entry stays in, and
        // the plan says that the choice is not one the set takes
        QList<const Candidate *> pool;
        for (const Candidate &c : std::as_const(h264)) {
            pool.append(&c);
        }
        const auto narrow = [&pool](const std::function<bool(const Candidate *)> &keep) {
            QList<const Candidate *> kept;
            for (const Candidate *c : std::as_const(pool)) {
                if (keep(c)) {
                    kept.append(c);
                }
            }
            if (!kept.isEmpty()) {
                pool = kept;
            }
        };
        if (!wantedMode.isEmpty()) {
            const Mode m = Mode::parse(wantedMode);
            narrow([m](const Candidate *c) {
                return c->p.modes.contains(m);
            });
        }
        if (!wantedSound.isEmpty()) {
            narrow([&wantedSound](const Candidate *c) {
                return c->p.sounds.contains(wantedSound);
            });
        }
        // an entry the stream can carry a sound for (one it names, or none named, which gets stereo AAC) before one whose
        // only sounds are not carried
        narrow([](const Candidate *c) {
            return !c->p.sounds.isEmpty() || c->p.otherSounds.isEmpty();
        });
        const auto best = [&byMode](const Candidate *c) {
            QList<Mode> m = c->p.modes;
            std::stable_sort(m.begin(), m.end(), byMode);
            return m.isEmpty() ? Mode() : m.first();
        };
        std::stable_sort(pool.begin(), pool.end(), [&best, &byMode](const Candidate *a, const Candidate *b) {
            const Mode ma = best(a);
            const Mode mb = best(b);
            if (ma.isValid() != mb.isValid()) {
                return ma.isValid();
            }
            if (ma.isValid() && !(ma == mb)) {
                return byMode(ma, mb);
            }
            if (a->spelling->timestamped != b->spelling->timestamped) {
                return !a->spelling->timestamped;
            }
            return a->order < b->order;
        });
        pick = pool.first();
        r.profile = pick->profile;
        r.modes = pick->p.modes;
        std::stable_sort(r.modes.begin(), r.modes.end(), byMode);
        for (const Sound &s : Codecs::sounds()) {
            if (pick->p.sounds.contains(s.id)) {
                r.sounds.append(s.id);
            }
        }
        r.otherSounds = pick->p.otherSounds;
    } else {
        r.video = Reading::Video::NotSaid;
        // the 188-byte form where the set lists it, else the first it lists
        pick = &notSaid.first();
        for (const Candidate &c : std::as_const(notSaid)) {
            if (!c.spelling->timestamped) {
                pick = &c;
                break;
            }
        }
        r.allModes.clear();
        r.allSounds.clear();
    }
    const QString theirs = pick->entry.section(QLatin1Char(':'), 2, 2).trimmed();
    r.mime = theirs == QLatin1String("*") ? pick->spelling->mime : theirs;
    r.timestamped = pick->spelling->timestamped;
    r.entry = pick->entry;
    return r;
}

} // namespace DlnaSink
} // namespace Throw
