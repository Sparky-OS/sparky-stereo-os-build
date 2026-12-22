// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// The network screen's picture and the Throw sink's sound as the device fetches them: KPipeWire's encoder on the
// screen's PipeWire node, the sink's samples encoded by libavcodec, both in one container (the codec's: Matroska, MP4,
// WebM, or Ogg for the sound alone) on a small HTTP server. The server listens on the address of this computer that faces
// the device and answers that device only; the picture and sound travel unencrypted, as the device's own player fetches
// them.
#pragma once

#include "audiosink.h"
#include "codecs.h"

#include <QElapsedTimer>
#include <QHostAddress>
#include <QObject>
#include <QPointer>
#include <QSize>
#include <QTcpServer>
#include <QTcpSocket>
#include <deque>
#include <memory>
#include <vector>

#include <KPipeWire/PipeWireEncodedStream>

struct AVFormatContext;
struct AVIOContext;
struct AVCodecContext;
struct AVAudioFifo;
struct AVFrame;

namespace Throw
{

// one encoded packet of either track, at its time in milliseconds on the Throw's clock
struct Kept {
    bool video = true;
    QByteArray data;
    bool key = false;
    qint64 ms = 0;
    qint64 durationMs = 0;
};

// one stream to one reader: the container's header at the first video keyframe (or the first sound with no picture)
class Muxer
{
public:
    struct Tracks {
        QString format;
        bool video = true;
        QString codec; // h264, hevc, vp9, vp8
        QSize size;
        int fps = 30;
        bool audio = true;
        QString audioCodec; // flac, opus
        int rate = 48000;
        int channels = 2;
        QByteArray audioExtradata;
        int audioFrameSize = 0;
        int audioInitialPadding = 0;
        bool m2ts = false; // MPEG-TS with a 4-byte timestamp before each packet (video/vnd.dlna.mpeg-tts), written here
    };
    Muxer(QTcpSocket *socket, const Tracks &tracks);
    ~Muxer();
    enum class Failure { Mux, Buffer, Send };
    Failure failure() const { return m_failure; }
    qint64 maxWriteSize(const Kept &packet) const;
    bool write(const Kept &packet, qint64 room);
    QString error() const
    {
        return m_error;
    }
    bool started() const
    {
        return m_context != nullptr;
    }
    qint64 bytes() const
    {
        return m_bytes;
    }
    // the stream clock's time of this reader's time 0 (its first packet), -1 before it; after a pause, the time the
    // reader's clock skipped is added (its stream's times stay continuous across the pause)
    qint64 firstMs() const
    {
        return m_firstMs < 0 ? -1 : m_firstMs + m_skipMs;
    }
    // after a pause: this reader's stream goes on at the next video key frame, its times following on from the last ones
    // written, so its player sees no jump in time (row 888, continuation 3, settled 2)
    void resumeAtNextKeyFrame()
    {
        m_resuming = true;
    }
    static int writeCallback(void *opaque, const uint8_t *buf, int size);

private:
    bool begin(const QByteArray &keyFrame);

    QPointer<QTcpSocket> m_socket;
    Tracks m_tracks;
    AVFormatContext *m_context = nullptr;
    AVIOContext *m_io = nullptr;
    int m_videoIndex = -1;
    int m_audioIndex = -1;
    qint64 m_firstMs = -1;
    qint64 m_lastVideo = -1;
    qint64 m_lastAudio = -1;
    qint64 m_skipMs = 0; // the time the reader's clock skipped over pauses
    qint64 m_tsSkipNs = 0; // the time the 192-byte form's arrival time stamps skipped over pauses
    qint64 m_tsLastNs = -1; // the last arrival time stamp written, in nanoseconds from the stream's start, not wrapped
    qint64 m_tsResumeStepNs = 0; // after a pause: the step from the last stamp to the next one (one frame); 0 otherwise
    bool m_resuming = false;
    qint64 m_bytes = 0;
    qint64 m_fragmentBudget = 0;
    qint64 m_lastAudioBudget = 0;
    Failure m_failure = Failure::Mux;
    QString m_error;
    QByteArray m_output; // all AVIO writes for one packet, committed together
    QByteArray m_tsCarry; // the 192-byte form: what libavformat wrote past the last whole 188-byte packet
    QElapsedTimer m_tsClock; // the 192-byte form: the arrival time stamps count from the stream's start
};

class Streamer : public QObject
{
    Q_OBJECT
public:
    explicit Streamer(QObject *parent = nullptr);
    ~Streamer() override;

    // the picture (when plan.video) on the screen's node, the sound from a sink of that name, and the HTTP server on the
    // address facing the device; false with error() when any cannot start
    bool start(const Plan &plan, quint64 objectSerial, quint32 node, const QHostAddress &device, const QString &sinkName,
               const QString &sinkDescription);
    void stop();
    // the URL the device is asked to load
    QString url() const;
    // the fourth field of a DLNA protocolInfo for this live stream, the same in the HTTP answer and the DIDL-Lite
    static QByteArray dlnaFeatures()
    {
        return QByteArrayLiteral("DLNA.ORG_OP=00;DLNA.ORG_FLAGS=8d100000000000000000000000000000");
    }
    // the frame packing of the network screen, given to the encoder (row 888): set before start() it is on the first
    // frame; the encoder's name once it opened
    void setFramePacking(const PipeWireBaseEncodedStream::FramePacking &packing);
    // the television said PAUSED_PLAYBACK (or a Cast device PAUSED): nothing is queued for its reader; at false the stream
    // goes on live from the next key frame
    void setPaused(bool paused);
    bool paused() const
    {
        return m_paused;
    }
    // the most the stream server holds for the readers of one Throw together, and the most connections one Throw keeps
    // open at a time, the oldest idle connection closed first (the main session's numbers)
    static constexpr qint64 HoldLimit = 4 * 1024 * 1024;
    static constexpr int MaxConnections = 4;
    // what this Throw's connections still hold unread, together
    qint64 waiting() const;
    bool fetchRefused() const { return m_fetchRefused; }
    // a reader that held HoldLimit took it all: its stream goes on live from the next key frame, asked for now
    void goOnLive();
    QString encoderName() const
    {
        return m_encoderName;
    }
    QString error() const
    {
        return m_error;
    }
    QString contentType() const
    {
        return m_plan.info.mime;
    }
    qint64 bytesServed() const
    {
        return m_writer ? m_writer->bytes() : m_bytesBefore;
    }
    // the wall clock (milliseconds since the epoch) of the reader's time 0: a device that plays at its time t shows what the
    // computer had encoded at this plus t; -1 while no reader has begun
    qint64 readerZeroAt() const
    {
        return m_writer && m_writer->firstMs() >= 0 ? m_clockEpochMs + m_writer->firstMs() : -1;
    }
    QHostAddress listenAddress() const
    {
        return m_server.serverAddress();
    }

Q_SIGNALS:
    void readerLost(Muxer::Failure failure);
    void clientConnected(const QString &peer);
    void streaming(); // the first keyframe (or the first sound) went to the device
    void encoderOpened(const QString &name);
    void failed(const QString &error);
    // KPipeWire ended the picture's stream with an error (its words are in the log); hadPicture: pictures had come before
    void encoderFailed(bool hadPicture);
    // the readers hold HoldLimit and did not take more: nothing more is queued until they take it or the session ends
    void readerFull(qint64 waiting);

private:
    void onConnection();
    bool reply(QTcpSocket *socket, const QByteArray &header);
    void onVideoPacket(const PipeWireEncodedStream::Packet &packet);
    void onSamples();
    bool openAudioEncoder();
    void encodeAudio();
    void keep(const Kept &packet);
    bool writePacket(const Kept &packet);
    void replaceReader();
    void serve(QTcpSocket *socket);

    Plan m_plan;
    std::unique_ptr<PipeWireEncodedStream> m_encoder;
    AudioSink m_sink;
    QTcpServer m_server;
    QHostAddress m_device;
    QString m_token;
    QTcpSocket *m_client = nullptr;
    QList<QPointer<QTcpSocket>> m_connections; // every open connection of this Throw, the oldest first
    std::unique_ptr<Muxer> m_writer;
    QElapsedTimer m_clock;
    qint64 m_clockEpochMs = 0; // the wall clock when m_clock started
    bool m_announced = false;
    QString m_encoderName;
    PipeWireBaseEncodedStream::FramePacking m_framePacking;
    bool m_gotVideo = false;
    qint64 m_bytesBefore = 0;
    QString m_error;
    bool m_paused = false;
    bool m_fetchRefused = false;
    bool m_full = false; // readerFull said, and nothing queued until the readers took what they hold
    qint64 m_mostWaiting = 0; // the most Qt's buffers held for this Throw's readers together (logged at the end)

    // the current group of pictures (video since the last keyframe) and the last seconds of sound: a device that
    // connects gets them at once, the group moved to now, then the live packets. KWin sends a frame only when the screen
    // changes and KPipeWire repeats the last one once, so on a still screen no other keyframe comes (loopback row T5).
    std::vector<Kept> m_group;
    qint64 m_groupBytes = 0;
    std::deque<Kept> m_recentSound;

    // the sound's encoder
    AVCodecContext *m_audio = nullptr;
    AVAudioFifo *m_fifo = nullptr;
    AVFrame *m_frame = nullptr;
    qint64 m_samplesOut = 0;
    qint64 m_audioStartMs = -1;
};

} // namespace Throw
