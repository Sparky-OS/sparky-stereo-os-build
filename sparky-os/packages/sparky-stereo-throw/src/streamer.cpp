// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "streamer.h"

#include <QDateTime>
#include "logging.h"
#include <KLocalizedString>

#include <QHash>
#include <QRandomGenerator>
#include <QTimer>
#include <QUdpSocket>

#include <algorithm>
#include <cmath>

#include <sys/socket.h>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/audio_fifo.h>
#include <libavutil/channel_layout.h>
#include <libavutil/mem.h>
#include <libavutil/opt.h>
}

namespace Throw
{

namespace
{
constexpr int IoBufferSize = 64 * 1024;
constexpr int RequestTimeoutMs = 5000; // a connection that sends no request line within this is closed
constexpr qint64 RecentSoundMs = 3000;
constexpr int PictureTimeoutMs = 30000;

// the parameter sets of an Annex B keyframe, with their start codes (H.264 SPS and PPS; HEVC VPS, SPS and PPS): the
// muxer turns them into the track's avcC or hvcC
QByteArray parameterSets(const QByteArray &annexB, bool hevc)
{
    QByteArray out;
    const auto *data = reinterpret_cast<const quint8 *>(annexB.constData());
    const qsizetype size = annexB.size();
    qsizetype i = 0;
    auto startCode = [&](qsizetype at) -> int {
        if (at + 3 <= size && data[at] == 0 && data[at + 1] == 0 && data[at + 2] == 1) {
            return 3;
        }
        if (at + 4 <= size && data[at] == 0 && data[at + 1] == 0 && data[at + 2] == 0 && data[at + 3] == 1) {
            return 4;
        }
        return 0;
    };
    while (i < size) {
        const int sc = startCode(i);
        if (!sc) {
            ++i;
            continue;
        }
        const qsizetype nalStart = i + sc;
        qsizetype next = nalStart;
        while (next < size && !startCode(next)) {
            ++next;
        }
        if (nalStart < size) {
            const int type = hevc ? (data[nalStart] >> 1) & 0x3f : data[nalStart] & 0x1f;
            if ((!hevc && (type == 7 || type == 8)) || (hevc && type >= 32 && type <= 34)) {
                out.append("\x00\x00\x00\x01", 4);
                out.append(annexB.mid(nalStart, next - nalStart));
            }
        }
        i = next;
    }
    return out;
}

AVCodecID videoCodecId(const QString &codec)
{
    if (codec == QLatin1String("hevc")) {
        return AV_CODEC_ID_HEVC;
    }
    if (codec == QLatin1String("vp9")) {
        return AV_CODEC_ID_VP9;
    }
    if (codec == QLatin1String("vp8")) {
        return AV_CODEC_ID_VP8;
    }
    return AV_CODEC_ID_H264;
}

AVCodecID soundCodecId(const QString &sound)
{
    static const QHash<QString, AVCodecID> ids = {
        {QStringLiteral("pcm24"), AV_CODEC_ID_PCM_S24LE}, {QStringLiteral("pcm16"), AV_CODEC_ID_PCM_S16LE},
        {QStringLiteral("flac"), AV_CODEC_ID_FLAC},       {QStringLiteral("opus"), AV_CODEC_ID_OPUS},
        {QStringLiteral("aac"), AV_CODEC_ID_AAC},         {QStringLiteral("vorbis"), AV_CODEC_ID_VORBIS},
        {QStringLiteral("mp3"), AV_CODEC_ID_MP3},         {QStringLiteral("ac3-5.1"), AV_CODEC_ID_AC3},
        {QStringLiteral("eac3-5.1"), AV_CODEC_ID_EAC3},
    };
    return ids.value(sound, AV_CODEC_ID_FLAC);
}

QString averror(int code)
{
    char text[AV_ERROR_MAX_STRING_SIZE] = {};
    av_strerror(code, text, sizeof text);
    return QString::fromUtf8(text);
}

// A connection closed with nothing of the stream kept for it: Qt's abort() drops what Qt holds, and a zero linger makes the
// kernel reset the connection and drop what it holds too. A plain close returns at once and "the closing is done in the
// background" (socket(7), SO_LINGER), so the kernel keeps sending its queue to a reader that takes nothing: in the rig,
// eight replaced readers stayed ESTABLISHED on the set's side after abort() alone, and were reset (CLOSE) with the zero
// linger.
void drop(QTcpSocket *socket)
{
    const qintptr fd = socket->socketDescriptor();
    if (fd >= 0) {
        const struct linger none = {1, 0};
        ::setsockopt(int(fd), SOL_SOCKET, SO_LINGER, &none, sizeof none);
    }
    socket->abort();
}
} // namespace

Muxer::Muxer(QTcpSocket *socket, const Tracks &tracks)
    : m_socket(socket)
    , m_tracks(tracks)
{
}

Muxer::~Muxer()
{
    if (m_context) {
        av_write_trailer(m_context);
        avformat_free_context(m_context);
    }
    if (m_io) {
        av_freep(&m_io->buffer);
        avio_context_free(&m_io);
    }
}

int Muxer::writeCallback(void *opaque, const uint8_t *buf, int size)
{
    auto writer = static_cast<Muxer *>(opaque);
    if (!writer->m_socket || writer->m_socket->state() != QAbstractSocket::ConnectedState) {
        return AVERROR(EPIPE);
    }
    if (writer->m_tracks.m2ts) {
        // The 192-byte form: a TP_extra_header before each 188-byte packet, two copy-permission bits (0, copying free)
        // and a 30-bit arrival time stamp on a 27 MHz clock, big-endian: the layout of libavformat's own writer
        // (FFmpeg 9.1 mpegtsenc.c:1066-1071). libavformat's m2ts mode is not used for it: that mode takes Blu-ray's
        // stream types (mpegtsenc.c:500-555), which have none for AAC, so AAC went out as private data (0x06, with
        // libavformat's warning "is muxed as a private data stream") and a set listing AVC_TS_..._AAC_..._T found no
        // sound. The packets are written as plain MPEG-TS (AAC 0x0f, AC-3 0x81), and the time each write leaves is the arrival
        // time stamp of every packet in it: libavformat writes a picture's packets in one write (avio_flush per frame), so they
        // share one stamp. (Found in the rig: a set listing only the 192-byte form got no sound.)
        writer->m_tsCarry.append(reinterpret_cast<const char *>(buf), size);
        const qsizetype whole = writer->m_tsCarry.size() / 188 * 188;
        QByteArray out;
        out.reserve(whole / 188 * 192);
        // after a pause the stamps go on from where they stopped: the first write after it is stamped one frame after the last
        // write before it, and the clock skips the rest of the pause. Taken from the clock of the writes, not from the pictures'
        // times, which arrive earlier than they leave by a varying amount: a skip worked out from the pictures' times gave a
        // first stamp a few milliseconds before the last one, which a set reads as a step of nearly 40 s (the stamps wrap at 2^30
        // ticks of 27 MHz). (Found in the rig, the 192-byte form paused and played again.)
        const qint64 clockNs = writer->m_tsClock.nsecsElapsed();
        if (writer->m_tsResumeStepNs > 0) {
            if (writer->m_tsLastNs >= 0) {
                writer->m_tsSkipNs = std::max(writer->m_tsSkipNs, clockNs - (writer->m_tsLastNs + writer->m_tsResumeStepNs));
            }
            writer->m_tsResumeStepNs = 0;
        }
        const qint64 atNs = clockNs - writer->m_tsSkipNs;
        writer->m_tsLastNs = atNs;
        const quint32 ats = quint32((atNs * 27 / 1000) & 0x3fffffff);
        const char head[4] = {char(ats >> 24), char(ats >> 16), char(ats >> 8), char(ats)};
        for (qsizetype i = 0; i < whole; i += 188) {
            out.append(head, 4);
            out.append(writer->m_tsCarry.constData() + i, 188);
        }
        writer->m_tsCarry.remove(0, whole);
        writer->m_output.append(out);
        return size;
    }
    writer->m_output.append(reinterpret_cast<const char *>(buf), size);
    return size;
}

bool Muxer::begin(const QByteArray &keyFrame)
{
    if (avformat_alloc_output_context2(&m_context, nullptr, m_tracks.format.toUtf8().constData(), nullptr) < 0 || !m_context) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 a stream format's short name", "this computer cannot prepare a %1 stream", m_tracks.format);
        m_context = nullptr;
        return false;
    }
    auto buffer = static_cast<unsigned char *>(av_malloc(IoBufferSize));
    m_io = avio_alloc_context(buffer, IoBufferSize, 1, this, nullptr, &Muxer::writeCallback, nullptr);
    m_context->pb = m_io;
    m_context->flags |= AVFMT_FLAG_CUSTOM_IO;
    if (m_tracks.format == QLatin1String("mp4")) {
        // FLAC in MP4 (its 'fLaC' sample entry) is still marked experimental in libavformat
        m_context->strict_std_compliance = FF_COMPLIANCE_EXPERIMENTAL;
    }
    if (m_tracks.video) {
        AVStream *st = avformat_new_stream(m_context, nullptr);
        st->time_base = AVRational{1, 1000};
        AVCodecParameters *par = st->codecpar;
        par->codec_type = AVMEDIA_TYPE_VIDEO;
        par->codec_id = videoCodecId(m_tracks.codec);
        par->width = m_tracks.size.width();
        par->height = m_tracks.size.height();
        if (par->codec_id == AV_CODEC_ID_H264 || par->codec_id == AV_CODEC_ID_HEVC) {
            const QByteArray sets = parameterSets(keyFrame, par->codec_id == AV_CODEC_ID_HEVC);
            if (sets.isEmpty()) {
                m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start", "the encoder's keyframe carries no parameter sets");
                return false;
            }
            par->extradata = static_cast<uint8_t *>(av_mallocz(sets.size() + AV_INPUT_BUFFER_PADDING_SIZE));
            memcpy(par->extradata, sets.constData(), sets.size());
            par->extradata_size = int(sets.size());
        }
        st->avg_frame_rate = AVRational{m_tracks.fps, 1};
        m_videoIndex = st->index;
    }
    if (m_tracks.audio) {
        AVStream *st = avformat_new_stream(m_context, nullptr);
        st->time_base = AVRational{1, m_tracks.rate};
        AVCodecParameters *par = st->codecpar;
        par->codec_type = AVMEDIA_TYPE_AUDIO;
        par->codec_id = soundCodecId(m_tracks.audioCodec);
        par->sample_rate = m_tracks.rate;
        av_channel_layout_default(&par->ch_layout, m_tracks.channels);
        par->frame_size = m_tracks.audioFrameSize;
        par->initial_padding = m_tracks.audioInitialPadding;
        if (par->codec_id == AV_CODEC_ID_FLAC) {
            par->bits_per_raw_sample = 24;
        }
        if (par->codec_id == AV_CODEC_ID_PCM_S24LE || par->codec_id == AV_CODEC_ID_PCM_S16LE) {
            // Matroska's A_PCM/INT/LIT says its depth in BitDepth
            par->bits_per_coded_sample = av_get_bits_per_sample(par->codec_id);
            par->block_align = par->bits_per_coded_sample / 8 * m_tracks.channels;
        }
        if (!m_tracks.audioExtradata.isEmpty()) {
            par->extradata = static_cast<uint8_t *>(av_mallocz(m_tracks.audioExtradata.size() + AV_INPUT_BUFFER_PADDING_SIZE));
            memcpy(par->extradata, m_tracks.audioExtradata.constData(), m_tracks.audioExtradata.size());
            par->extradata_size = int(m_tracks.audioExtradata.size());
        }
        m_audioIndex = st->index;
    }
    AVDictionary *options = nullptr;
    if (m_tracks.format == QLatin1String("matroska") || m_tracks.format == QLatin1String("webm")) {
        // a live stream: no cues and no sizes to seek back to, clusters closed often so the device can start soon
        av_dict_set(&options, "live", "1", 0);
        av_dict_set(&options, "cluster_time_limit", "1000", 0);
        av_dict_set(&options, "write_crc32", "0", 0);
    } else if (m_tracks.format == QLatin1String("mp4")) {
        // fragmented MP4 written as it goes: an empty moov, one fragment at each keyframe and at least every half second
        av_dict_set(&options, "movflags", "frag_keyframe+empty_moov+default_base_moof", 0);
        av_dict_set(&options, "frag_duration", "500000", 0);
    } else if (m_tracks.format == QLatin1String("mpegts") && m_tracks.m2ts) {
        // plain MPEG-TS stream types; writeCallback adds each packet's time stamp
        av_dict_set(&options, "mpegts_m2ts_mode", "0", 0);
        m_tsClock.start();
    }
    const int ret = avformat_write_header(m_context, &options);
    av_dict_free(&options);
    if (ret < 0) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 a stream format's short name, %2 the FFmpeg library's own words", "the %1 header could not be written: %2", m_tracks.format, averror(ret));
        avformat_free_context(m_context);
        m_context = nullptr;
        return false;
    }
    avio_flush(m_io);
    return true;
}

namespace
{
// Annex B conversion can replace each three-byte start code with a
// four-byte length. Allow 256 bytes per sample for block, page or
// fragment tables in addition to that expansion.
qint64 sampleBudget(qint64 bytes)
{
    return bytes + (bytes + 2) / 3 + 256;
}
}

qint64 Muxer::maxWriteSize(const Kept &packet) const
{
    const qint64 bytes = packet.data.size();
    if (m_tracks.format == QLatin1String("mpegts")) {
        // VBR, one program, H.264 and at most one audio track. Reserve
        // a second copy of the parameter sets at random access, the
        // previous audio PES (2930 bytes by default), AUD, ADTS and PES
        // headers in 4096 bytes. Count only 160 of 184 payload bytes per
        // packet to cover PCR/adaptation. Add 8 packets for PAT, PMT,
        // SDT, a separate PCR and rounding at the two PES boundaries.
        const qint64 sets = !m_context ? bytes + (bytes + 2) / 3
            : m_videoIndex >= 0 ? m_context->streams[m_videoIndex]->codecpar->extradata_size : 0;
        return ((bytes + sets + 4096 + 159) / 160 + 8) * (m_tracks.m2ts ? 192 : 188);
    }
    // A Cast write may release a whole previous fragment or cluster.
    // Include every sample since the last explicit flush, a delayed
    // audio block, two 64 KiB pages for container headers and lacing,
    // and separate track headers on the first write.
    const qint64 headers = m_context ? 0 : sampleBudget(bytes) + m_tracks.audioExtradata.size();
    return m_fragmentBudget + sampleBudget(bytes) + headers + 2 * 65536;
}

bool Muxer::write(const Kept &packet, qint64 room)
{
    m_output.clear();
    if (!m_context) {
        if (m_tracks.video && (!packet.video || !packet.key)) {
            return true; // the stream starts at a keyframe
        }
        if (!begin(packet.video ? packet.data : QByteArray())) {
            return false;
        }
        m_firstMs = packet.ms;
    }
    if (packet.ms < m_firstMs) {
        return true; // sound from before the picture's start
    }
    if (m_resuming) {
        // after a pause: the reader's stream goes on at the next video key frame (any packet when there is no picture), and
        // its times follow on from the last ones written, one frame later; so do the 192-byte form's arrival time stamps
        if (m_tracks.video && (!packet.video || !packet.key)) {
            return true;
        }
        const qint64 next = std::max(m_lastVideo, m_lastAudio) + std::max<qint64>(1, packet.durationMs);
        const qint64 at = packet.ms - m_firstMs - m_skipMs;
        if (at > next) {
            m_skipMs += at - next;
        }
        m_tsResumeStepNs = std::max<qint64>(1, packet.durationMs) * 1000000; // writeCallback: the arrival stamps go on too
        m_resuming = false;
    }
    const int index = packet.video ? m_videoIndex : m_audioIndex;
    if (index < 0) {
        return true;
    }
    qint64 &last = packet.video ? m_lastVideo : m_lastAudio;
    qint64 ms = packet.ms - m_firstMs - m_skipMs;
    if (ms <= last) {
        ms = last + 1; // each track's times only go forward
    }
    last = ms;
    AVStream *st = m_context->streams[index];
    AVPacket *pkt = av_packet_alloc();
    if (av_new_packet(pkt, int(packet.data.size())) < 0) {
        av_packet_free(&pkt);
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start", "out of memory for a packet");
        return false;
    }
    memcpy(pkt->data, packet.data.constData(), packet.data.size());
    pkt->stream_index = index;
    pkt->pts = pkt->dts = av_rescale_q(ms, AVRational{1, 1000}, st->time_base);
    pkt->duration = av_rescale_q(qMax<qint64>(1, packet.durationMs), AVRational{1, 1000}, st->time_base);
    if (packet.key || !packet.video) {
        pkt->flags |= AV_PKT_FLAG_KEY;
    }
    const int ret = av_write_frame(m_context, pkt);
    av_packet_free(&pkt);
    if (ret < 0) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 the FFmpeg library's own words", "the stream could not be written (%1)", averror(ret));
        return false;
    }
    if (m_tracks.format != QLatin1String("mpegts")) {
        const auto charge = sampleBudget(packet.data.size());
        m_fragmentBudget += charge;
        if (!packet.video) {
            m_lastAudioBudget = charge;
        }
        // Bound what a future packet can flush even with a long GOP.
        // Matroska can retain the last sound block across a cluster.
        if (m_fragmentBudget >= 1024 * 1024) {
            const int flushed = av_write_frame(m_context, nullptr);
            if (flushed < 0) {
                m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 the FFmpeg library's own words", "the stream could not be written (%1)", averror(flushed));
                return false;
            }
            m_fragmentBudget = m_lastAudioBudget;
        }
    }
    avio_flush(m_io);
    // A change in a muxer's buffering must never silently splice a
    // stream with missing packets or fragment headers.
    if (m_output.size() > room) {
        m_failure = Failure::Buffer;
        qCCritical(THROW) << "muxer exceeded the reserved space" << m_output.size() << room;
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start", "the stream exceeded this computer’s buffer limit");
        return false;
    }
    if (m_io->error < 0) {
        m_error = averror(m_io->error);
        return false;
    }
    if (!m_socket || m_socket->write(m_output) != m_output.size()) {
        m_failure = Failure::Send;
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start", "the stream could not be sent");
        return false;
    }
    m_bytes += m_output.size();
    m_output.clear();
    return true;
}

Streamer::Streamer(QObject *parent)
    : QObject(parent)
{
    connect(&m_server, &QTcpServer::newConnection, this, &Streamer::onConnection);
    connect(&m_sink, &AudioSink::samplesReady, this, &Streamer::onSamples);
}

Streamer::~Streamer()
{
    stop();
}

bool Streamer::start(const Plan &plan, quint64 objectSerial, quint32 node, const QHostAddress &device, const QString &sinkName,
                     const QString &sinkDescription)
{
    m_fetchRefused = false;
    m_plan = plan;
    m_device = device;
    const quint64 a = QRandomGenerator::system()->generate64();
    const quint64 b = QRandomGenerator::system()->generate64();
    m_token = QString::number(a, 36) + QString::number(b, 36);
    // the address of this computer that faces the device: a UDP socket "connected" to it sends nothing and names it
    QUdpSocket route;
    route.connectToHost(device, 9);
    const QHostAddress local = route.localAddress();
    route.abort();
    if (local.isNull()) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 the device's network address", "no address of this computer reaches %1", device.toString());
        return false;
    }
    if (!m_server.listen(local, 0)) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 this computer's network address, %2 the system's own words", "the stream's HTTP server cannot listen on %1: %2", local.toString(), m_server.errorString());
        return false;
    }
    m_clock.start();
    m_clockEpochMs = QDateTime::currentMSecsSinceEpoch();
    if (!m_sink.start(sinkName, sinkDescription, plan.audioRate, plan.audioChannels)) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 why, a clause of Throw's own", "the sound sink could not be made: %1", m_sink.error());
        return false;
    }
    if (!openAudioEncoder()) {
        return false;
    }
    if (plan.video) {
        m_encoder = std::make_unique<PipeWireEncodedStream>();
        // KPipeWire 6.7.4's recorder starts only with a node id ("Cannot start recording on a stream without a node ID"),
        // even when the object serial, which the protocol says to prefer, is given too: both are set
        m_encoder->setNodeId(node);
        if (objectSerial) {
            m_encoder->setObjectSerial(objectSerial);
        }
        m_encoder->setEncoder(PipeWireBaseEncodedStream::Encoder(plan.info.encoder));
        // KPipeWire 6.7.4 gives every encoder, for the Speed preference, x264's options preset=ultrafast and
        // tune=zerolatency; libvpx and libvpx-vp9 refuse that tune ("Error setting option tune"), so no encoder is made
        // (upstream has since moved those options out of the shared ones). VP8 and VP9 get no preference: no tune, and
        // KPipeWire's VP8 and VP9 encoders set their own realtime deadline.
        const bool vpx = plan.info.codec == QLatin1String("vp8") || plan.info.codec == QLatin1String("vp9");
        m_encoder->setEncodingPreference(vpx ? PipeWireBaseEncodedStream::NoPreference : PipeWireBaseEncodedStream::Speed);
        m_encoder->setMaxFramerate(quint32(plan.mode.hz), 1);
        // KWin sends a frame only when the screen changes; a still screen gave a Cast receiver two pictures and then none,
        // and its player waited for the next one for ever (row 81, part D, on a real Chromecast). KPipeWire encodes the last
        // frame again at the mode's rate while no new one comes, as GNOME Network Displays' intervideosrc does.
        m_encoder->setConstantFramerate(true);
        // the frame packing SEI of the network screen's 3D format, written by the encoder while it encodes (row 888); a
        // stream without a packing (a Cast Throw, a 2D screen) never calls the interface, so its encoder runs as published
        if (m_framePacking.type != PipeWireBaseEncodedStream::FramePacking::Type::None) {
            m_encoder->setFramePacking(m_framePacking);
        }
        connect(m_encoder.get(), &PipeWireBaseEncodedStream::encoderOpened, this, [this](const QString &name) {
            m_encoderName = name;
            Q_EMIT encoderOpened(name);
        });
        connect(m_encoder.get(), &PipeWireEncodedStream::newPacket, this, &Streamer::onVideoPacket);
        connect(m_encoder.get(), &PipeWireBaseEncodedStream::errorFound, this, [this](const QString &error) {
            qCWarning(THROW) << "encoder:" << error;
            m_error = error;
            Q_EMIT encoderFailed(m_gotVideo);
        });
        m_encoder->start();
        // KPipeWire says nothing when it cannot make an encoder ("No encoder could be created" in its log only): a picture
        // that does not come is said, never left as a Throw with no picture. KWin sends a frame when the stream starts,
        // so the first packet comes within seconds even on a still screen (a 4K software encode on a loaded machine took
        // up to 20 s in the loopback proof)
        QTimer::singleShot(PictureTimeoutMs, this, [this] {
            if (m_encoder && !m_gotVideo) {
                m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 a video codec, %2 a number of seconds", "no picture came from the %1 encoder within %2 seconds", m_plan.info.label, PictureTimeoutMs / 1000);
                Q_EMIT failed(m_error);
            }
        });
    }
    qCInfo(THROW) << "streaming" << (plan.video ? plan.info.label : QStringLiteral("sound alone")) << plan.mode.text() << "in" << plan.info.format
                  << "with" << plan.info.audioCodec << "sound, serving on" << local << m_server.serverPort() << "for" << device;
    return true;
}

bool Streamer::openAudioEncoder()
{
    const Sound sound = Codecs::sound(m_plan.info.audioCodec);
    const AVCodec *codec = avcodec_find_encoder_by_name(sound.encoder.toUtf8().constData());
    if (!codec) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 a sound format's name", "this computer has no %1 encoder", Codecs::soundLabel(sound));
        return false;
    }
    m_audio = avcodec_alloc_context3(codec);
    m_audio->sample_rate = m_plan.audioRate;
    av_channel_layout_default(&m_audio->ch_layout, m_plan.audioChannels);
    m_audio->time_base = AVRational{1, m_plan.audioRate};
    AVDictionary *options = nullptr;
    // the sample layout the encoder takes, the deepest first: float, then 32, then 16 bit
    const AVSampleFormat *formats = nullptr;
    avcodec_get_supported_config(m_audio, codec, AV_CODEC_CONFIG_SAMPLE_FORMAT, 0, reinterpret_cast<const void **>(&formats), nullptr);
    AVSampleFormat chosen = AV_SAMPLE_FMT_NONE;
    for (AVSampleFormat want : {AV_SAMPLE_FMT_FLT, AV_SAMPLE_FMT_FLTP, AV_SAMPLE_FMT_S32, AV_SAMPLE_FMT_S32P, AV_SAMPLE_FMT_S16, AV_SAMPLE_FMT_S16P}) {
        for (const AVSampleFormat *f = formats; f && *f != AV_SAMPLE_FMT_NONE; ++f) {
            if (*f == want) {
                chosen = want;
                break;
            }
        }
        if (chosen != AV_SAMPLE_FMT_NONE) {
            break;
        }
    }
    m_audio->sample_fmt = chosen != AV_SAMPLE_FMT_NONE ? chosen : (formats ? formats[0] : AV_SAMPLE_FMT_FLT);
    if (sound.bitRate > 0) {
        m_audio->bit_rate = sound.bitRate;
    }
    if (sound.id == QLatin1String("opus")) {
        av_dict_set(&options, "application", "audio", 0);
        av_dict_set(&options, "frame_duration", "20", 0);
    } else if (sound.id == QLatin1String("flac")) {
        // 24 bit lossless; the samples are given as 32-bit integers and the encoder keeps their top 24 bits
        m_audio->bits_per_raw_sample = 24;
        av_dict_set(&options, "compression_level", "5", 0);
    } else if (sound.id == QLatin1String("pcm24")) {
        m_audio->bits_per_raw_sample = 24;
    }
    const int ret = avcodec_open2(m_audio, codec, &options);
    av_dict_free(&options);
    if (ret < 0) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start; %1 the FFmpeg library's own words", "the sound encoder could not start: %1", averror(ret));
        avcodec_free_context(&m_audio);
        return false;
    }
    m_fifo = av_audio_fifo_alloc(AV_SAMPLE_FMT_FLT, m_plan.audioChannels, 8192);
    m_frame = av_frame_alloc();
    m_frame->format = m_audio->sample_fmt;
    // PCM has no frame size of its own: 1024 samples (21 ms at 48 kHz) a block
    m_frame->nb_samples = m_audio->frame_size > 0 ? m_audio->frame_size : 1024;
    av_channel_layout_copy(&m_frame->ch_layout, &m_audio->ch_layout);
    m_frame->sample_rate = m_plan.audioRate;
    if (av_frame_get_buffer(m_frame, 0) < 0) {
        m_error = i18nc("@info after a colon: why the stream to a device stopped or could not start", "out of memory for the sound");
        return false;
    }
    return true;
}

void Streamer::onSamples()
{
    const QByteArray data = m_sink.take();
    if (!m_audio || data.isEmpty()) {
        return;
    }
    const int channels = m_plan.audioChannels;
    const int samples = int(data.size() / (sizeof(float) * channels));
    if (m_audioStartMs < 0) {
        m_audioStartMs = m_clock.elapsed() - qint64(samples) * 1000 / m_plan.audioRate;
    }
    void *planes[1] = {const_cast<char *>(data.constData())};
    av_audio_fifo_write(m_fifo, planes, samples);
    encodeAudio();
}

void Streamer::encodeAudio()
{
    const int frameSize = m_frame->nb_samples;
    const int channels = m_plan.audioChannels;
    QByteArray block(int(sizeof(float)) * frameSize * channels, Qt::Uninitialized);
    AVPacket *pkt = av_packet_alloc();
    while (av_audio_fifo_size(m_fifo) >= frameSize) {
        void *planes[1] = {block.data()};
        av_audio_fifo_read(m_fifo, planes, frameSize);
        if (av_frame_make_writable(m_frame) < 0) {
            break;
        }
        const auto *in = reinterpret_cast<const float *>(block.constData());
        const AVSampleFormat fmt = AVSampleFormat(m_frame->format);
        const bool planar = av_sample_fmt_is_planar(fmt);
        for (int i = 0; i < frameSize * channels; ++i) {
            const int ch = i % channels, n = i / channels;
            const double v = std::clamp(double(in[i]), -1.0, 1.0);
            const int index = planar ? n : i;
            uint8_t *plane = m_frame->data[planar ? ch : 0];
            switch (av_get_packed_sample_fmt(fmt)) {
            case AV_SAMPLE_FMT_FLT:
                reinterpret_cast<float *>(plane)[index] = float(v);
                break;
            case AV_SAMPLE_FMT_S32:
                reinterpret_cast<int32_t *>(plane)[index] = int32_t(std::lrint(v * 2147483647.0));
                break;
            case AV_SAMPLE_FMT_S16:
                reinterpret_cast<int16_t *>(plane)[index] = int16_t(std::lrint(v * 32767.0));
                break;
            default:
                break;
            }
        }
        m_frame->pts = m_samplesOut;
        m_samplesOut += frameSize;
        if (avcodec_send_frame(m_audio, m_frame) < 0) {
            break;
        }
        while (avcodec_receive_packet(m_audio, pkt) == 0) {
            Kept k;
            k.video = false;
            k.data = QByteArray(reinterpret_cast<const char *>(pkt->data), pkt->size);
            k.ms = m_audioStartMs + pkt->pts * 1000 / m_plan.audioRate;
            k.durationMs = pkt->duration * 1000 / m_plan.audioRate;
            av_packet_unref(pkt);
            keep(k);
            writePacket(k);
            if (!m_audio) { // a stream failure can synchronously tear down the session
                av_packet_free(&pkt);
                return;
            }
        }
    }
    av_packet_free(&pkt);
}

void Streamer::setFramePacking(const PipeWireBaseEncodedStream::FramePacking &packing)
{
    m_framePacking = packing;
    if (m_encoder) {
        m_encoder->setFramePacking(packing);
    }
}

void Streamer::setPaused(bool paused)
{
    if (paused == m_paused) {
        return;
    }
    m_paused = paused;
    if (paused) {
        qCInfo(THROW) << "the stream waits: nothing is queued for its reader while it is paused (" << waiting()
                      << "bytes it has not read yet)";
        return;
    }
    // live again: from the next key frame, which is asked for now, and nothing of the pause is sent
    goOnLive();
}

void Streamer::goOnLive()
{
    m_full = false;
    if (m_writer) {
        m_writer->resumeAtNextKeyFrame();
    }
    if (m_encoder) {
        m_encoder->requestKeyFrame();
    }
    qCInfo(THROW) << "the stream goes on live from the next key frame";
}

qint64 Streamer::waiting() const
{
    qint64 total = 0;
    for (const QPointer<QTcpSocket> &socket : m_connections) {
        if (socket) {
            total += socket->bytesToWrite();
        }
    }
    return total;
}

void Streamer::stop()
{
    if (m_mostWaiting > 0) {
        qCInfo(THROW) << "the most the stream server held for this Throw's readers:" << m_mostWaiting << "bytes (bound" << HoldLimit << ")";
        m_mostWaiting = 0;
    }
    if (m_encoder) {
        m_encoder->stop();
        m_encoder.reset();
    }
    m_sink.stop();
    m_writer.reset();
    m_group.clear();
    m_groupBytes = 0;
    m_recentSound.clear();
    if (m_audio) {
        avcodec_free_context(&m_audio);
    }
    if (m_fifo) {
        av_audio_fifo_free(m_fifo);
        m_fifo = nullptr;
    }
    if (m_frame) {
        av_frame_free(&m_frame);
    }
    m_client = nullptr;
    // the Throw's end is an ordinary end for the set: what Qt still holds is dropped, and the connection is closed (the kernel
    // sends what it has already taken, then the end of the stream); a reader cut during the Throw is reset instead (drop)
    const auto connections = m_connections;
    m_connections.clear();
    for (const QPointer<QTcpSocket> &socket : connections) {
        if (socket) {
            socket->abort();
        }
    }
    m_server.close();
}

QString Streamer::url() const
{
    const QHostAddress local = m_server.serverAddress();
    QString host = local.toString();
    if (local.protocol() == QAbstractSocket::IPv6Protocol) {
        // RFC 6874: a zone in a URL is written %25zone
        host = QLatin1Char('[') + host.replace(QLatin1Char('%'), QStringLiteral("%25")) + QLatin1Char(']');
    }
    return QStringLiteral("http://%1:%2/%3.%4")
        .arg(host)
        .arg(m_server.serverPort())
        .arg(m_token, m_plan.info.format == QLatin1String("matroska") ? QStringLiteral("mkv")
                          : m_plan.info.format == QLatin1String("mpegts")  ? QStringLiteral("ts")
                                                                           : m_plan.info.format);
}

bool Streamer::reply(QTcpSocket *socket, const QByteArray &header)
{
    if (header.size() > HoldLimit - waiting()) {
        // our refusal: the readers already hold what this Throw queues for them, so the answer is not queued
        m_fetchRefused = true;
        drop(socket);
        return false;
    }
    if (socket->write(header) != header.size()) {
        // not a refusal: the connection was gone before the answer could be queued (Qt buffers a write to an open
        // socket whole); the device's own silence ends the Throw with the ordinary sentence if it does not fetch again
        qCWarning(THROW) << "could not answer a request for the stream: its connection is gone (" << socket->errorString() << ")";
        drop(socket);
        return false;
    }
    m_mostWaiting = std::max(m_mostWaiting, waiting());
    return true;
}

void Streamer::onConnection()
{
    while (QTcpSocket *socket = m_server.nextPendingConnection()) {
        // only the device the Throw was started for gets the stream: another address is closed at once, with nothing
        if (!socket->peerAddress().isEqual(m_device, QHostAddress::ConvertV4MappedToIPv4)) {
            qCWarning(THROW) << "closed a connection from" << socket->peerAddress() << ": the stream is for" << m_device << "only";
            socket->abort();
            socket->deleteLater();
            continue;
        }
        // Only another valid GET may replace the current reader.
        m_connections.removeAll(nullptr);
        while (m_connections.size() >= MaxConnections) {
            const int index = m_connections.first() == m_client ? 1 : 0;
            const auto oldest = m_connections.takeAt(index);
            qCInfo(THROW) << "closed the oldest idle connection of this Throw";
            drop(oldest);
        }
        m_connections.append(socket);
        // a connection that sends no request line in time is closed
        QTimer::singleShot(RequestTimeoutMs, socket, [socket] {
            if (!socket->property("answered").toBool()) {
                qCInfo(THROW) << "closed a connection that sent no request in time";
                socket->abort();
            }
        });
        connect(socket, &QTcpSocket::readyRead, this, [this, socket] {
            if (socket->property("answered").toBool()) {
                socket->readAll();
                return;
            }
            if (!socket->canReadLine()) {
                if (socket->bytesAvailable() > 8192) {
                    socket->abort();
                }
                return;
            }
            const QByteArray line = socket->readLine().trimmed();
            socket->readAll();
            socket->setProperty("answered", true);
            const auto parts = line.split(' ');
            const QByteArray wanted = "/" + url().section(QLatin1Char('/'), 3).toUtf8();
            if (parts.size() < 2 || (parts[0] != "GET" && parts[0] != "HEAD") || parts[1] != wanted) {
                reply(socket, "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                socket->disconnectFromHost();
                return;
            }
            // a DLNA television is told the stream is live and paced by this computer (DLNA.ORG_FLAGS bits 31, 27, 26, 24,
            // 20: sender paced, s0 and sN increasing, streaming, DLNA 1.5; gupnp-av's gupnp-dlna.h) with no byte or time
            // seek (DLNA.ORG_OP=00), and no length is given; a Range it sends is ignored, as HTTP allows (RFC 9110
            // 14.2), and the live stream is answered from its last key frame
            const QByteArray dlna = m_plan.dlna ? QByteArrayLiteral("transferMode.dlna.org: Streaming\r\ncontentFeatures.dlna.org: ") + dlnaFeatures() + "\r\n"
                                                : QByteArray();
            // The old queue belongs to the reader being replaced. Release it
            // before charging this GET's response, never for HEAD or a bad URL.
            if (parts[0] == "GET") {
                replaceReader();
            }
            if (!reply(socket, "HTTP/1.1 200 OK\r\nContent-Type: " + m_plan.info.mime.toUtf8()
                          + "\r\nCache-Control: no-cache\r\nConnection: close\r\n" + dlna + "Access-Control-Allow-Origin: *\r\n\r\n")) {
                return;
            }
            if (parts[0] == "HEAD") {
                socket->disconnectFromHost();
                return;
            }
            serve(socket);
        });
        connect(socket, &QTcpSocket::disconnected, this, [this, socket] {
            m_connections.removeAll(socket);
            if (m_client == socket) {
                qCInfo(THROW) << "the device closed the stream after" << (m_writer ? m_writer->bytes() : 0) << "bytes";
                m_bytesBefore += m_writer ? m_writer->bytes() : 0;
                m_writer.reset();
                m_client = nullptr;
            }
            socket->deleteLater();
        });
    }
}

void Streamer::replaceReader()
{
    // one reader at a time: a device that fetches again replaces its earlier connection, which is closed with whatever it
    // had not read (a graceful close would keep that until it was taken)
    if (m_client) {
        QTcpSocket *old = m_client;
        m_bytesBefore += m_writer ? m_writer->bytes() : 0;
        m_writer.reset();
        m_client = nullptr;
        qCInfo(THROW) << "a new fetch replaces the earlier reader; its connection is closed with" << old->bytesToWrite() << "bytes it had not read";
        m_connections.removeAll(old);
        drop(old);
    }
}

void Streamer::serve(QTcpSocket *socket)
{
    m_fetchRefused = false; // a new reader gets its own watch
    m_client = socket;
    Muxer::Tracks tracks;
    tracks.format = m_plan.info.format;
    tracks.video = m_plan.video;
    tracks.codec = m_plan.info.codec;
    tracks.size = m_plan.mode.size;
    tracks.fps = qMax(1, m_plan.mode.hz);
    tracks.audio = m_audio != nullptr;
    tracks.audioCodec = m_plan.info.audioCodec;
    tracks.rate = m_plan.audioRate;
    tracks.channels = m_plan.audioChannels;
    tracks.m2ts = m_plan.info.mime.compare(QLatin1String("video/vnd.dlna.mpeg-tts"), Qt::CaseInsensitive) == 0;
    if (m_audio) {
        tracks.audioExtradata = QByteArray(reinterpret_cast<const char *>(m_audio->extradata), m_audio->extradata_size);
        tracks.audioFrameSize = m_audio->frame_size;
        tracks.audioInitialPadding = m_audio->initial_padding;
    }
    m_writer = std::make_unique<Muxer>(socket, tracks);
    m_announced = false;
    m_full = false;
    qCInfo(THROW) << "the device fetches the stream from" << socket->peerAddress() << "; the current group of pictures:" << m_group.size()
                  << "packets";
    Q_EMIT clientConnected(socket->peerAddress().toString());
    // the current group of pictures, moved to now so that its sound (the last seconds kept) plays with it, then live; a
    // group larger than a reader is given at once is not replayed: the reader starts at the next key frame, asked for now
    std::vector<Kept> replay;
    if (m_plan.video && m_group.empty()) {
        // no group kept (a group past HoldLimit is let go, keep): the reader starts at the next key frame, asked for now
        if (m_encoder && m_gotVideo) {
            m_encoder->requestKeyFrame();
        }
    } else if (m_plan.video) {
        const qint64 shift = m_clock.elapsed() - m_group.back().ms;
        for (Kept k : m_group) {
            k.ms += shift;
            replay.push_back(k);
        }
        const qint64 from = replay.front().ms;
        for (const Kept &k : m_recentSound) {
            if (k.ms >= from) {
                replay.push_back(k);
            }
        }
        std::stable_sort(replay.begin(), replay.end(), [](const Kept &x, const Kept &y) {
            return x.ms < y.ms;
        });
    }
    for (const Kept &k : replay) {
        if (!writePacket(k)) {
            return;
        }
    }
}

void Streamer::keep(const Kept &packet)
{
    if (!packet.video) {
        m_recentSound.push_back(packet);
        while (!m_recentSound.empty() && m_recentSound.front().ms < packet.ms - RecentSoundMs) {
            m_recentSound.pop_front();
        }
        return;
    }
    if (packet.key) {
        m_group.clear();
        m_groupBytes = 0;
    }
    if (packet.key || !m_group.empty()) {
        m_group.push_back(packet);
        m_groupBytes += packet.data.size();
        if (m_groupBytes > HoldLimit) {
            // a group larger than a Throw's readers may hold is never replayed whole (serve), so it is not kept either: the
            // stream server holds no more of the stream than its readers may get; the group is kept again from the next key
            // frame, and a reader that connects meanwhile asks for one
            m_group.clear();
            m_groupBytes = 0;
        }
    }
}

void Streamer::onVideoPacket(const PipeWireEncodedStream::Packet &packet)
{
    m_gotVideo = true;
    Kept k;
    k.video = true;
    k.data = packet.data();
    k.key = packet.isKeyFrame();
    k.ms = m_clock.elapsed();
    k.durationMs = 1000 / qMax(1, m_plan.mode.hz);
    keep(k);
    writePacket(k);
}

bool Streamer::writePacket(const Kept &packet)
{
    if (!m_writer) {
        return false;
    }
    if (m_paused || m_full) {
        return true; // nothing is queued for a paused reader, nor while the readers hold HoldLimit unread
    }
    // a reader that stops reading never makes the stream server keep the stream: what Qt's sockets hold for this Throw's
    // connections together is bounded; past the bound nothing more is queued, and the session watches whether the set
    // takes it
    const qint64 waiting = this->waiting();
    m_mostWaiting = std::max(m_mostWaiting, waiting);
    const qint64 room = HoldLimit - waiting;
    // Refuse before begin(), timestamps or continuity counters advance.
    const bool full = packet.data.size() > room || m_writer->maxWriteSize(packet) > room;
    if (!full && !m_writer->write(packet, room)) {
        const auto failure = m_writer->failure();
        qCWarning(THROW) << "stream:" << m_writer->error();
        m_bytesBefore += m_writer->bytes();
        m_writer.reset();
        if (QTcpSocket *client = m_client) {
            m_client = nullptr;
            m_connections.removeAll(client);
            drop(client); // the stream cannot go on on it: closed with what it had not read
        }
        Q_EMIT readerLost(failure);
        return false;
    }
    m_mostWaiting = std::max(m_mostWaiting, this->waiting());
    if (full) {
        m_full = true;
        qCWarning(THROW) << "the device has" << waiting << "bytes of the stream unread: nothing more is queued for it";
        Q_EMIT readerFull(waiting);
        return true;
    }
    if (m_writer->started() && !m_announced) {
        m_announced = true;
        Q_EMIT streaming();
    }
    return true;
}

} // namespace Throw
