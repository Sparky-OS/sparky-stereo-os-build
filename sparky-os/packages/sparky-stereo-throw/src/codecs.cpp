// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "codecs.h"
#include "logging.h"

#include <KLocalizedString>
#include <KPipeWire/PipeWireEncodedStream>

#include <QLocale>

namespace Throw
{

QString Said::english() const
{
    // one pass over the message: an argument (a television's own name) is never read for %1, %2 itself
    QString text;
    for (qsizetype i = 0; i < message.size(); ++i) {
        const int n = message.at(i) == QLatin1Char('%') && i + 1 < message.size() ? message.at(i + 1).digitValue() : -1;
        if (n >= 1 && n <= args.size()) {
            text += args.at(n - 1);
            ++i;
        } else {
            text += message.at(i);
        }
    }
    return text;
}

QString Said::translated() const
{
    if (message.isEmpty()) {
        return QString();
    }
    KLocalizedString s = ki18nc(context.toUtf8().constData(), message.toUtf8().constData());
    for (const auto &arg : args) {
        s = s.subs(Codecs::localArg(arg));
    }
    return s.toString();
}

namespace Codecs
{

CodecInfo info(const QString &codec)
{
    // the container follows the codec, among those Google's media page names (MP4, WebM, Ogg), Matroska for H.264 as row
    // 81's review chose; the sound goes in the lossless FLAC where the container carries it, Opus in WebM, which
    // carries Opus or Vorbis only
    if (codec == QLatin1String("h264")) {
        return {codec, QStringLiteral("H.264"), PipeWireBaseEncodedStream::H264Main, QStringLiteral("matroska"), QStringLiteral("video/x-matroska"),
                QStringLiteral("flac")};
    }
    if (codec == QLatin1String("hevc")) {
        return {codec, QStringLiteral("HEVC"), PipeWireBaseEncodedStream::HEVCMain, QStringLiteral("mp4"), QStringLiteral("video/mp4"), QStringLiteral("flac")};
    }
    if (codec == QLatin1String("vp9")) {
        return {codec, QStringLiteral("VP9"), PipeWireBaseEncodedStream::VP9, QStringLiteral("webm"), QStringLiteral("video/webm"), QStringLiteral("opus")};
    }
    if (codec == QLatin1String("vp8")) {
        return {codec, QStringLiteral("VP8"), PipeWireBaseEncodedStream::VP8, QStringLiteral("webm"), QStringLiteral("video/webm"), QStringLiteral("opus")};
    }
    if (codec == QLatin1String("av1")) {
        return {codec, QStringLiteral("AV1"), PipeWireBaseEncodedStream::NoEncoder, QStringLiteral("webm"), QStringLiteral("video/webm"), QStringLiteral("opus")};
    }
    // sound alone, for a speaker or a group: FLAC in Ogg
    return {QString(), QString(), PipeWireBaseEncodedStream::NoEncoder, QStringLiteral("ogg"), QStringLiteral("audio/ogg"), QStringLiteral("flac")};
}

QStringList encodable()
{
    static const QStringList found = [] {
        QStringList codecs;
        PipeWireEncodedStream probe;
        const auto encoders = probe.suggestedEncoders();
        for (const auto &c : {QStringLiteral("h264"), QStringLiteral("hevc"), QStringLiteral("vp9"), QStringLiteral("vp8"), QStringLiteral("av1")}) {
            const int encoder = info(c).encoder;
            // KPipeWire 6.7.4 lists VP9 (libvpx-vp9 is there) but its VP9 encoder gives no picture for a live screen in our
            // proof (loopback row E1: none in 30 s, the screen moving or still; libvpx's default lag of 25 frames, which
            // upstream KPipeWire sets to 0): not offered as encodable until our KPipeWire carries upstream's settings
            if (c == QLatin1String("vp9")) {
                continue;
            }
            if (encoder != PipeWireBaseEncodedStream::NoEncoder && encoders.contains(PipeWireBaseEncodedStream::Encoder(encoder))) {
                codecs.append(c);
            }
        }
        qCInfo(THROW) << "KPipeWire encodes here:" << codecs;
        return codecs;
    }();
    return found;
}

// each reason a whole sentence of the table, so it is read in the person's language and names no library (it was an
// English phrase put into a translated sentence: "KPipeWire 6.7.4 has no AV1 encoder"); the Throw's own refusal says what
// to do ("Choose another codec or mode on its page."), the page offers "Choose Automatically"
Said missing(const QString &codec)
{
    if (codec == QLatin1String("av1")) {
        return {QStringLiteral("@info why a Throw cannot be made as chosen"), QStringLiteral("this computer has no AV1 encoder a Throw can use"), {}};
    }
    if (codec == QLatin1String("hevc")) {
        return {QStringLiteral("@info why a Throw cannot be made as chosen"), QStringLiteral("no HEVC encoder was found on this computer"), {}};
    }
    if (codec == QLatin1String("vp9")) {
        return {QStringLiteral("@info why a Throw cannot be made as chosen"),
                QStringLiteral("the VP9 encoder on this computer gives no picture for a live screen"), {}};
    }
    if (codec == QLatin1String("vp8")) {
        return {QStringLiteral("@info why a Throw cannot be made as chosen"), QStringLiteral("no VP8 encoder was found on this computer"), {}};
    }
    return {QStringLiteral("@info why a Throw cannot be made as chosen"), QStringLiteral("no H.264 encoder was found on this computer"), {}};
}

namespace
{
qint64 area(const Mode &m)
{
    return qint64(m.size.width()) * m.size.height();
}
Mode largest(const CodecRow &row)
{
    Mode best;
    for (const auto &m : row.modes) {
        if (!best.isValid() || area(m) > area(best)) {
            best = m;
        }
    }
    return best;
}
}

Plan plan(const ModelRow &row, const QString &chosenCodec, const QString &chosenMode)
{
    return plan(row, chosenCodec, chosenMode, row.video ? encodable() : QStringList());
}

Plan plan(const ModelRow &row, const QString &chosenCodec, const QString &chosenMode, const QString &chosenSound,
          const QStringList &failedSounds, const QStringList &here)
{
    Plan p = plan(row, chosenCodec, chosenMode, here);
    if (p.error.isEmpty()) {
        pickSound(p, chosenSound, failedSounds);
    }
    return p;
}

Plan plan(const ModelRow &row, const QString &chosenCodec, const QString &chosenMode, const QStringList &here)
{
    Plan p;
    if (!row.video) {
        p.video = false;
        p.info = info(QString());
        return p;
    }
    const CodecRow *picked = nullptr;
    if (!chosenCodec.isEmpty()) {
        picked = row.codecRow(chosenCodec);
        if (!picked) {
            p.error = {QStringLiteral("@info why a Throw cannot be made as chosen; %1 a codec"), QStringLiteral("the device does not take %1"),
                       {info(chosenCodec).label}};
            return p;
        }
        if (!here.contains(chosenCodec)) {
            p.info = info(chosenCodec);
            p.error = missing(chosenCodec);
            return p;
        }
    } else {
        for (const auto &c : row.codecs) {
            if (here.contains(c.codec)) {
                picked = &c;
                break;
            }
        }
        if (!picked) {
            p.error = {QStringLiteral("@info why a Throw cannot be made"), QStringLiteral("this computer cannot encode any codec the device takes"), {}};
            return p;
        }
    }
    p.info = info(picked->codec);
    p.mode = picked->defaultMode;
    if (!chosenMode.isEmpty()) {
        const Mode m = Mode::parse(chosenMode);
        if (!picked->allows(m)) {
            p.error = {QStringLiteral("@info why a Throw cannot be made as chosen; %1 a mode, %2 a codec"),
                       QStringLiteral("%1 in %2 is not a mode the device takes"),
                       {chosenMode, p.info.label}};
            return p;
        }
        p.mode = m;
    }
    // the device gets less than it can show: the largest mode of any codec it takes is beyond the largest this codec gives
    Mode best;
    QString bestCodec;
    for (const auto &c : row.codecs) {
        const Mode m = largest(c);
        if (!best.isValid() || area(m) > area(best)) {
            best = m;
            bestCodec = c.codec;
        }
    }
    const Mode mine = largest(*picked);
    if (best.isValid() && area(best) > area(mine)) {
        QStringList need;
        for (const auto &c : row.codecs) {
            if (area(largest(c)) >= area(best) && !here.contains(c.codec)) {
                need.append(info(c.codec).label);
            }
        }
        if (!need.isEmpty()) {
            p.limited = {QStringLiteral("@info a device gets less than it can show; %1 and %3 sizes, %2 codecs, %4 a codec"),
                         QStringLiteral("It shows up to %1 in %2; this computer has no encoder for it, so it gets %3 in %4."),
                         {QStringLiteral("%1x%2").arg(best.size.width()).arg(best.size.height()), need.join(QStringLiteral(", ")),
                          QStringLiteral("%1x%2").arg(mine.size.width()).arg(mine.size.height()), p.info.label}};
        }
    }
    return p;
}

const QList<Sound> &sounds()
{
    static const QList<Sound> all = {
        {QStringLiteral("pcm24"), QStringLiteral("PCM, 24 bit"), QStringLiteral("pcm_s24le"), 2, true, 0},
        {QStringLiteral("flac"), QStringLiteral("FLAC, 24 bit"), QStringLiteral("flac"), 2, true, 0},
        {QStringLiteral("pcm16"), QStringLiteral("PCM, 16 bit"), QStringLiteral("pcm_s16le"), 2, true, 0},
        {QStringLiteral("opus"), QStringLiteral("Opus"), QStringLiteral("libopus"), 2, false, 256000},
        {QStringLiteral("aac"), QStringLiteral("AAC"), QStringLiteral("aac"), 2, false, 256000},
        {QStringLiteral("vorbis"), QStringLiteral("Vorbis"), QStringLiteral("libvorbis"), 2, false, 256000},
        {QStringLiteral("mp3"), QStringLiteral("MP3"), QStringLiteral("libmp3lame"), 2, false, 320000},
        {QStringLiteral("ac3-5.1"), QStringLiteral("Dolby Digital (AC-3), 5.1"), QStringLiteral("ac3"), 6, false, 640000},
        {QStringLiteral("eac3-5.1"), QStringLiteral("Dolby Digital Plus (E-AC-3), 5.1"), QStringLiteral("eac3"), 6, false, 640000},
    };
    return all;
}

Sound sound(const QString &id)
{
    for (const Sound &s : sounds()) {
        if (s.id == id) {
            return s;
        }
    }
    return {};
}

Sound soundNamed(const QString &label)
{
    for (const Sound &s : sounds()) {
        if (s.label == label) {
            return s;
        }
    }
    return {};
}

QString soundLabel(const Sound &s)
{
    // each a literal call, so the table check finds it (po/tools/check-sources.py)
    if (s.id == QLatin1String("pcm24")) {
        return i18nc("@item a sound format; keep the format's name", "PCM, 24 bit");
    }
    if (s.id == QLatin1String("flac")) {
        return i18nc("@item a sound format; keep the format's name", "FLAC, 24 bit");
    }
    if (s.id == QLatin1String("pcm16")) {
        return i18nc("@item a sound format; keep the format's name", "PCM, 16 bit");
    }
    return s.label;
}

QString soundLabelContext(const Sound &s)
{
    const bool words = s.id == QLatin1String("pcm24") || s.id == QLatin1String("flac") || s.id == QLatin1String("pcm16");
    return words ? QStringLiteral("@item a sound format; keep the format's name") : QString();
}

QString localArg(const QString &arg)
{
    const Sound s = soundNamed(arg);
    return s.id.isEmpty() ? arg : soundLabel(s);
}

QString soundAbout(const Sound &s)
{
    if (s.channels > 2) {
        return i18nc("@info what a sound format means for a person",
                     "Six channels, for a television or receiver with 5.1 speakers, which decodes them. A stereo source plays on the "
                     "front speakers only: nothing is spread to the other speakers.");
    }
    if (s.lossless && s.encoder.startsWith(QLatin1String("pcm_"))) {
        const int bits = s.encoder == QLatin1String("pcm_s24le") ? 24 : 16;
        // stereo at 48 kHz: 48000 samples a second, two channels
        const double mbits = 48000.0 * bits * 2 / 1e6;
        return i18nc("@info what a sound format means for a person; %1 megabits a second",
                     "Lossless: the sound exactly as this computer plays it, not compressed. It takes the most of the network, "
                     "about %1 Mbit/s.",
                     QLocale().toString(mbits, 'f', 1));
    }
    if (s.lossless) {
        return i18nc("@info what a sound format means for a person",
                     "Lossless: the sound exactly as this computer plays it, packed smaller without leaving anything out.");
    }
    return i18nc("@info what a sound format means for a person",
                 "Compressed: a smaller stream that leaves out some of the sound, which few people hear.");
}

QStringList soundsFor(const QString &format)
{
    QStringList ids;
    for (const Sound &s : sounds()) {
        ids.append(s.id);
    }
    if (format == QLatin1String("webm")) {
        // WebM carries Opus or Vorbis only
        return {QStringLiteral("opus"), QStringLiteral("vorbis")};
    }
    if (format == QLatin1String("ogg")) {
        return {QStringLiteral("flac"), QStringLiteral("opus"), QStringLiteral("vorbis")};
    }
    if (format == QLatin1String("mpegts")) {
        // what a DLNA television's MPEG-TS carries (ISO/IEC 13818-1 stream types; UMS's Sony renderer files list AAC, AC-3
        // and MPEG audio for MPEG-TS): the stereo ones first, the 5.1 ones the person's choice, nothing upmixed
        return {QStringLiteral("aac"), QStringLiteral("mp3"), QStringLiteral("ac3-5.1"), QStringLiteral("eac3-5.1")};
    }
    if (format == QLatin1String("mp4")) {
        // no PCM in MP4 here: the receiver's player was not shown to take it
        ids.removeAll(QStringLiteral("pcm24"));
        ids.removeAll(QStringLiteral("pcm16"));
        ids.removeAll(QStringLiteral("vorbis"));
    }
    return ids;
}

void pickSound(Plan &plan, const QString &chosen, const QStringList &failedOnDevice)
{
    const QStringList carried = soundsFor(plan.info.format);
    plan.soundChoice = chosen;
    QString id;
    if (!chosen.isEmpty()) {
        if (!carried.contains(chosen)) {
            plan.error = {QStringLiteral("@info why a Throw cannot be made as chosen; %1 a sound, %2 a codec"),
                          QStringLiteral("the stream of %2 cannot carry %1 sound"),
                          {sound(chosen).label.isEmpty() ? chosen : sound(chosen).label, plan.video ? plan.info.label : QStringLiteral("Ogg")}};
            return;
        }
        id = chosen;
    } else {
        for (const QString &c : carried) {
            if (sound(c).channels == 2 && !failedOnDevice.contains(c)) {
                id = c;
                break;
            }
        }
        if (id.isEmpty()) {
            id = carried.value(0);
        }
    }
    plan.info.audioCodec = id;
    plan.audioChannels = sound(id).channels;
}

Said soundWords(const Plan &plan)
{
    const Sound s = sound(plan.info.audioCodec);
    if (plan.info.format == QLatin1String("webm")) {
        return {QStringLiteral("@info the sound a Throw carries; %1 a sound, %2 kilohertz, %3 channels"),
                QStringLiteral("%1, %2 kHz, %3 channels (compressed: the WebM stream the device takes carries Opus or Vorbis only)"),
                {s.label, QString::number(plan.audioRate / 1000), QString::number(plan.audioChannels)}};
    }
    if (s.channels > 2 && plan.dlna) {
        return {QStringLiteral("@info the sound a Throw to a television carries; %1 a sound, %2 kilohertz"),
                QStringLiteral("%1, %2 kHz. A stereo source plays on the front speakers."),
                {s.label, QString::number(plan.audioRate / 1000)}};
    }
    if (s.channels > 2) {
        return {QStringLiteral("@info the sound a Throw carries; %1 a sound, %2 kilohertz"),
                QStringLiteral("%1, %2 kHz (the device, or the television or receiver behind it, decodes it; a stereo source plays on the front speakers)"),
                {s.label, QString::number(plan.audioRate / 1000)}};
    }
    if (s.lossless) {
        return {QStringLiteral("@info the sound a Throw carries; %1 a sound, %2 kilohertz, %3 channels"),
                QStringLiteral("%1, %2 kHz, %3 channels (lossless)"),
                {s.label, QString::number(plan.audioRate / 1000), QString::number(plan.audioChannels)}};
    }
    return {QStringLiteral("@info the sound a Throw carries; %1 a sound, %2 kilohertz, %3 channels"),
            QStringLiteral("%1, %2 kHz, %3 channels (compressed)"),
            {s.label, QString::number(plan.audioRate / 1000), QString::number(plan.audioChannels)}};
}

} // namespace Codecs
} // namespace Throw
