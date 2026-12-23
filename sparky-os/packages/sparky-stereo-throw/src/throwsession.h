// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// One Throw to one Cast device: its network screen in KWin (none for a speaker or a group: the sound alone), the sound
// sink "Throw: <device>", the stream, the channel, the Default Media Receiver.
#pragma once

#include "castchannel.h"
#include "codecs.h"
#include "devicetable.h"
#include "discovery.h"
#include "networkscreen.h"
#include "outputformat.h"
#include "streamer.h"
#include "upnp.h"

#include <QElapsedTimer>
#include <QJsonObject>
#include <QObject>
#include <QTimer>

namespace Throw
{

class ThrowSession : public QObject
{
    Q_OBJECT
public:
    ThrowSession(const Device &device, const ModelRow &row, const Plan &plan, QObject *parent = nullptr);
    ~ThrowSession() override;

    void start();
    void stop();
    // the daemon's televisions, for UPnP AV control (a DLNA television): they outlive the session, so the Stop sent at the
    // end still goes out
    void setRenderers(Renderers *renderers)
    {
        m_renderers = renderers;
    }
    // the device left the network list ("byebye": it said goodbye; "network-down": the interface it was found on went down)
    void gone(const QString &why);
    // a goodbye for this television, from its address, while a Throw to it is made or runs: asked at once whether it is
    // there, one question at a time; the Throw ends only when it does not answer
    void goodbyeHeard();
    // the person paused the Throw on the device (its remote): the stream waits
    bool pausedOnTelevision() const
    {
        return m_streamer.paused();
    }

    QString state() const
    {
        return m_state;
    }
    QString detail() const
    {
        return m_detail;
    }
    // what the person is told about this Throw now, in their language: why it failed or ended, or what a running Throw
    // warns of ("" when nothing)
    QString said() const
    {
        return m_interruption.isEmpty() ? m_said : m_interruption;
    }
    // a running Throw's warning, in the person's language ("" when none)
    // the encoder that makes the picture now, by FFmpeg's name, as KPipeWire said when it opened it; empty before that
    QString encoder() const
    {
        return m_streamer.encoderName();
    }
    QString warning() const
    {
        return m_interruption.isEmpty() ? m_warning : m_interruption;
    }
    Device device() const
    {
        return m_device;
    }
    Plan plan() const
    {
        return m_plan;
    }
    // what the device reports and what it fetched (the kit's record each second)
    QJsonObject status() const;
    // the sound sink's PipeWire name
    QString sinkName() const;

Q_SIGNALS:
    void stateChanged(const QString &state, const QString &detail);
    void finished();
    // the device played the stream with this sound (seconds from LOAD to its first PLAYING), or did not start playing with it
    // in time
    void soundPlayed(const QString &sound, double startSeconds);
    void soundNotStarted(const QString &sound);

private:
    void fail(const QString &context, const QString &message, const QStringList &args, const QString &english);
    void setState(const QString &state, const QString &detail = QString());
    void teardown();
    void startStream(quint64 serial, quint32 node);
    void onReceiverStatus(const QJsonObject &status, int requestId);
    void onMediaStatus(const QJsonObject &payload);
    // a DLNA television (row 888): Stop, SetAVTransportURI with its DIDL-Lite, Play, then its transport state each 2 s
    void dlnaStart();
    void dlnaPoll();
    QString didl() const;
    // a UPnP call that did not succeed, said with its own cause; action is the call's name, refusal the sentence for a fault
    void failCall(const QString &action, const Upnp::Answer &a, const QString &refusal);
    // the sound is recorded as not started only when the television's own words name it
    void soundBlamedIf(const QString &words);
    void onFramePacking(const PipeWireBaseEncodedStream::FramePacking &packing);
    void onFormatUnreadable(const QString &reason);
    // false (and the Throw refused with a sentence) when a television would get a 3D screen without its mark before it was
    // asked to play
    bool checkMark(const PipeWireBaseEncodedStream::FramePacking &packing);
    bool canMark(const PipeWireBaseEncodedStream::FramePacking &packing) const;
    // a format the encoder cannot mark, set while the Throw runs: the Throw goes on, flat, and warns that KWin keeps the
    // format, so the next Throw to this television is refused until the screen is set back to 2D
    void warnUnmarked(const PipeWireBaseEncodedStream::FramePacking &packing);
    void clearWarning();
    // the readers hold Streamer::HoldLimit unread: watched every FullLookMs until they take it, pause, or take nothing for
    // NotTakenEndsMs
    void onReaderFull(qint64 waiting);
    void fullLook();
    // an ordinary end, said: the notice, the sentence kept for the page, the state
    void ended(const QString &code, const QString &text);
    void setPausedOnDevice(bool paused);
    // a television's GetTransportInfo sent at once, apart from the polls
    void askNow(const Upnp::Reply &reply);

    Device m_device;
    ModelRow m_row;
    Plan m_plan;
    NetworkScreen m_screen;
    Streamer m_streamer;
    CastChannel m_channel;
    QTimer m_fetchTimeout;
    QTimer m_poll;
    QTimer m_playTimeout;
    QElapsedTimer m_sinceLoad;
    // wall clock times (milliseconds since the epoch) the status gives: the LOAD sent, the last MEDIA_STATUS, the first PLAYING
    qint64 m_loadAt = -1;
    qint64 m_statusAt = -1;
    qint64 m_firstPlayingAt = -1;
    bool m_played = false;
    QString m_transportId;
    QString m_sessionId;
    bool m_loadSent = false;
    bool m_stopping = false;
    QString m_state = QStringLiteral("starting");
    QString m_detail;
    QJsonObject m_media; // the last MEDIA_STATUS entry
    Renderers *m_renderers = nullptr;
    QTimer m_transportPoll;
    QString m_transportState; // the television's CurrentTransportState
    bool m_dlnaPlaying = false;
    bool m_dlnaControlSent = false;
    bool m_pollInFlight = false;
    int m_unanswered = 0; // polls in a row the television did not answer
    // a full reader: looked at every FullLookMs, the set asked up to FullAsks times while it takes nothing
    QTimer m_fullLook;
    QTimer m_refetch;
    QTimer m_encoderEnd;
    bool m_hadPicture = false;
    QString m_interruption;
    Said m_refetchFailure;
    QElapsedTimer m_sinceTaken;
    qint64 m_fullLastWaiting = 0;
    int m_fullAsks = 0;
    // a goodbye being confirmed: one question at a time, the others counted
    bool m_goodbyeAsking = false;
    int m_goodbyesWhileAsking = 0;
    QString m_said;
    QString m_warning;
    std::unique_ptr<OutputFormat> m_format;
    // the network screen, once KWin made it (a DLNA Throw starts its stream when the screen's format is read)
    bool m_screenMade = false;
    bool m_streamStarted = false;
    quint64 m_serial = 0;
    quint32 m_node = 0;
};

} // namespace Throw
