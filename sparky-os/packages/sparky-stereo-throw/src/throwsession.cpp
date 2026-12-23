// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "throwsession.h"
#include "logging.h"
#include "tell.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QDateTime>
#include <QHostInfo>
#include <QJsonArray>

namespace Throw
{

namespace
{
constexpr int FetchTimeoutMs = 20000;
// A Throw that does not play is ended and said, never left as "throwing" before a loading screen. Measured on a real
// Chromecast (row 81, part D): with a still screen the kit's reference stream started 1 to 2 s after LOAD with PCM sound,
// 17 s with AC-3, 21 s with FLAC and 40 s with AAC; this daemon's own stream (0.3.0) 1.2 to 1.4 s with PCM and AC-3 and
// steadily 38 to 44 s with FLAC; E-AC-3 and Vorbis did not start in 45 s. 60 s covers the slowest start with a margin.
constexpr int PlayTimeoutMs = 60000;
// a television that leaves no longer answers its transport state: three polls in a row (row 888, continuation 2, the main
// session's threshold) end the Throw; a poll waits at most Upnp::TotalTimeMs
constexpr int UnansweredPollsToEnd = 3;
// a reader that holds Streamer::HoldLimit unread: its queue is looked at every 2 s and the set asked up to four times; a set
// that takes nothing for 8 s ends the Throw, one that takes the queue goes on live (row 888, continuation 4: the main
// session's numbers)
constexpr int FullLookMs = 2000;
constexpr int FullAsks = 4;
constexpr qint64 NotTakenEndsMs = 8000;
// how long KWin's word that the network screen was closed is waited for after the encoder ended
constexpr int ScreenClosedWaitMs = 500;
const QString CtxDevice = QStringLiteral("@info a Throw failed; %1 is the Cast device's name, %2 the reason it gave");
} // namespace

ThrowSession::ThrowSession(const Device &device, const ModelRow &row, const Plan &plan, QObject *parent)
    : QObject(parent)
    , m_device(device)
    , m_row(row)
    , m_plan(plan)
{
    connect(&m_screen, &NetworkScreen::created, this, [this](quint64 serial, quint32 node) {
        m_screenMade = true;
        m_serial = serial;
        m_node = node;
        if (m_format) {
            m_format->expectScreen(); // may say at once that the format cannot be read, which ends the Throw
            if (m_stopping) {
                return;
            }
        }
        // a television switches to 3D by the mark, so its stream starts once the screen's format is read (onFramePacking);
        // a Cast device's player shows the pair as drawn, so its stream starts at once
        if (!m_plan.dlna || !m_format || m_format->reading() == OutputFormat::Reading::Read) {
            startStream(serial, node);
        }
    });
    connect(&m_screen, &NetworkScreen::failed, this, [this](const QString &error) {
        const auto message = QStringLiteral("The Throw to %1 could not start. %2");
        fail(QStringLiteral("@info a Throw failed; %1 the device name, %2 the desktop connection or screen error"),
             message, {m_device.name, error}, message.arg(m_device.name, error));
    });
    connect(&m_screen, &NetworkScreen::connectionLost, this, [this] {
        const auto message = QStringLiteral("Throw lost its connection to the desktop. The Throw to %1 has ended. Try again.");
        fail(QStringLiteral("@info a Throw ended; %1 is the device's name"), message, {m_device.name}, message.arg(m_device.name));
    });
    connect(&m_screen, &NetworkScreen::timedOut, this, [this](int seconds) {
        const auto message = QStringLiteral("The desktop did not provide a network screen for %1 within %2 seconds. Try again.");
        fail(QStringLiteral("@info a Throw did not start; %1 is the device's name, %2 a number of seconds"), message,
             {m_device.name, QString::number(seconds)}, message.arg(m_device.name, QString::number(seconds)));
    });
    connect(&m_screen, &NetworkScreen::closed, this, [this] {
        if (!m_stopping) {
            ended(QStringLiteral("network-screen-closed"),
                  i18nc("@info:status a Throw ended because its network screen was closed; %1 is the device's name", "The network screen for %1 was closed, so the Throw to it has ended.", m_device.name));
        }
    });
    connect(&m_streamer, &Streamer::failed, this, [this](const QString &error) {
        fail(QStringLiteral("@info a Throw failed; %1 is the Cast device's name, %2 what the encoder said"),
             QStringLiteral("The picture for %1 could not be encoded: %2"), {m_device.name, error},
             QStringLiteral("The picture for %1 could not be encoded: %2").arg(m_device.name, error));
    });
    connect(&m_streamer, &Streamer::encoderFailed, this, [this](bool hadPicture) {
        m_hadPicture = hadPicture;
        if (!m_encoderEnd.isActive()) {
            m_encoderEnd.start();
        }
    });
    // KPipeWire (since +stereo3d27) also tells the end of the screen's own stream, which comes over PipeWire while KWin's
    // word that the network screen was closed comes over Wayland, in either order. KWin's word names the true reason, so it
    // is waited for this long before the encoder is blamed
    m_encoderEnd.setSingleShot(true);
    m_encoderEnd.setInterval(ScreenClosedWaitMs);
    connect(&m_encoderEnd, &QTimer::timeout, this, [this] {
        // KPipeWire's own reason is an English phrase about its insides: it stays in the log (Streamer), and the person reads
        // a whole sentence of ours that says no more than is known here
        const QString CtxPicture = QStringLiteral("@info a Throw failed; %1 is the device's name");
        if (m_hadPicture) {
            fail(CtxPicture, QStringLiteral("This computer could no longer encode the picture for %1. The Throw to it has ended. Try again."), {m_device.name},
                 QStringLiteral("This computer could no longer encode the picture for %1. The Throw to it has ended. Try again.").arg(m_device.name));
        } else {
            fail(CtxPicture, QStringLiteral("This computer could not start encoding the picture for %1. The Throw to it has ended. Try again."), {m_device.name},
                 QStringLiteral("This computer could not start encoding the picture for %1. The Throw to it has ended. Try again.").arg(m_device.name));
        }
    });
    // A write error invalidates this reader's stream. Keep the server and
    // encoder alive for another GET. Cast retains its own end conditions.
    m_refetch.setSingleShot(true);
    m_refetch.setTimerType(Qt::PreciseTimer);
    connect(&m_refetch, &QTimer::timeout, this, [this] {
        fail(m_refetchFailure.context, m_refetchFailure.message, m_refetchFailure.args, m_refetchFailure.english());
    });
    connect(&m_streamer, &Streamer::readerLost, this, [this](Muxer::Failure failure) {
        const QString CtxWait = QStringLiteral("@info a running Throw lost a reader; %1 the device name");
        const QString CtxEnd = QStringLiteral("@info a Throw ended; %1 the television name, %2 seconds");
        const QStringList args{m_device.name, QString::number(NotTakenEndsMs / 1000)};
        switch (failure) {
        case Muxer::Failure::Send:
            m_interruption = Tell::words(CtxWait, QStringLiteral("This computer could not send the stream to %1. Waiting for another request."), {m_device.name});
            m_refetchFailure = {CtxEnd, QStringLiteral("This computer could not send the stream to %1. After %2 seconds without a new reader, the Throw ended. Try again."), args};
            break;
        case Muxer::Failure::Buffer:
            m_interruption = Tell::words(CtxWait, QStringLiteral("The stream for %1 exceeded the buffer limit on this computer. Waiting for another request."), {m_device.name});
            m_refetchFailure = {CtxEnd, QStringLiteral("The stream for %1 exceeded the buffer limit on this computer. After %2 seconds without a new reader, the Throw ended. Try again."), args};
            break;
        case Muxer::Failure::Mux:
            m_interruption = Tell::words(CtxWait, QStringLiteral("This computer could not prepare the stream for %1. Waiting for another request."), {m_device.name});
            m_refetchFailure = {CtxEnd, QStringLiteral("This computer could not prepare the stream for %1. After %2 seconds without a new reader, the Throw ended. Try again."), args};
            break;
        }
        if (m_plan.dlna) {
            m_refetch.start(NotTakenEndsMs);
        }
        Tell::event(QStringLiteral("throwWarning"), m_interruption);
        Q_EMIT stateChanged(m_state, m_detail);
    });
    connect(&m_streamer, &Streamer::clientConnected, this, [this] {
        if (!m_interruption.isEmpty()) {
            m_refetch.stop();
            m_interruption.clear();
            Q_EMIT stateChanged(m_state, m_detail);
        }
        m_fetchTimeout.stop();
        m_fullLook.stop(); // a new GET starts its own watch if it fills again
    });
    connect(&m_streamer, &Streamer::readerFull, this, &ThrowSession::onReaderFull);
    connect(&m_streamer, &Streamer::streaming, this, [this] {
        qCInfo(THROW) << (m_plan.video ? "the first keyframe went to" : "the first sound went to") << m_device.name;
    });
    connect(&m_channel, &CastChannel::ready, this, [this] {
        m_channel.launch(DefaultMediaReceiver);
    });
    connect(&m_channel, &CastChannel::receiverStatus, this, &ThrowSession::onReceiverStatus);
    connect(&m_channel, &CastChannel::launchFailed, this, [this](const QString &reason) {
        fail(CtxDevice, QStringLiteral("%1 refused to start its media player: %2"), {m_device.name, reason},
             QStringLiteral("%1 refused to start its media player: %2").arg(m_device.name, reason));
    });
    connect(&m_channel, &CastChannel::loadFailed, this, [this](const QString &type, const QString &reason) {
        const QString why = reason.isEmpty() ? type : type + QStringLiteral(" (") + reason + QLatin1Char(')');
        fail(CtxDevice, QStringLiteral("%1 refused the stream: %2"), {m_device.name, why},
             QStringLiteral("%1 refused the stream: %2").arg(m_device.name, why));
    });
    connect(&m_channel, &CastChannel::mediaStatus, this, [this](const QJsonObject &payload) {
        onMediaStatus(payload);
    });
    connect(&m_channel, &CastChannel::closed, this, [this](const QString &why) {
        if (m_stopping) {
            return;
        }
        if (why == QLatin1String("heartbeat-lost")) {
            fail(QStringLiteral("@info a Throw ended; %1 is the Cast device's name"), QStringLiteral("%1 stopped answering. The Throw to it has ended."),
                 {m_device.name}, QStringLiteral("%1 stopped answering. The Throw to it has ended.").arg(m_device.name));
        } else if (why.startsWith(QLatin1String("connection-failed"))) {
            const QString reason = why.section(QLatin1Char(':'), 1);
            fail(CtxDevice, QStringLiteral("%1 could not be reached: %2"), {m_device.name, reason},
                 QStringLiteral("%1 could not be reached: %2").arg(m_device.name, reason));
        } else {
            // the person stopped it on the device, or the device closed its player: an ordinary end, said
            ended(why, i18nc("@info:status a Throw ended on the device's side; %1 is its name", "%1 closed the Throw.", m_device.name));
        }
    });
    // what the device reports, each second while the Throw runs (the kit records it)
    m_poll.setInterval(1000);
    connect(&m_poll, &QTimer::timeout, this, [this] {
        if (m_channel.isReady() && !m_transportId.isEmpty()) {
            m_channel.getMediaStatus(m_transportId);
        }
    });
    m_playTimeout.setSingleShot(true);
    m_playTimeout.setInterval(PlayTimeoutMs);
    connect(&m_playTimeout, &QTimer::timeout, this, [this] {
        if (m_plan.dlna) {
            // a television reports a transport state and status, no time: its own sentence, and its sound is recorded as not
            // started only when what it said names the sound (row 888, continuation 2)
            const QString state = m_media.value(QStringLiteral("playerState")).toString();
            const QString status = m_media.value(QStringLiteral("idleReason")).toString();
            const QString said = state.isEmpty() ? QStringLiteral("nothing") : (status.isEmpty() ? state : state + QLatin1Char(' ') + status);
            soundBlamedIf(said);
            qCWarning(THROW) << m_device.name << "play timeout:" << said;
            const auto message = QStringLiteral("%1 did not start playing within %2 seconds. The Throw has ended. Check the television and try again.");
            fail(QStringLiteral("@info a Throw ended; %1 the television's name, %2 seconds"), message,
                 {m_device.name, QString::number(PlayTimeoutMs / 1000)}, message.arg(m_device.name, QString::number(PlayTimeoutMs / 1000)));
            return;
        }
        // what the device said, then the Throw is ended; the sound it carried is recorded as not started on this device
        const QString player = m_media.value(QStringLiteral("playerState")).toString();
        const QString reason = m_media.value(QStringLiteral("idleReason")).toString();
        const QString words = reason.isEmpty() ? player : player + QLatin1Char(' ') + reason;
        const QString at = QString::number(m_media.value(QStringLiteral("currentTime")).toDouble(), 'f', 1);
        const QString sound = Codecs::sound(m_plan.info.audioCodec).label;
        const QString seconds = QString::number(PlayTimeoutMs / 1000);
        Q_EMIT soundNotStarted(m_plan.info.audioCodec);
        if (player.isEmpty()) {
            // it gave no state: a sentence of its own, no word put in the place of a state's name
            const auto message = QStringLiteral("%1 did not start playing within %2 seconds and did not say what its player was doing. The Throw has ended. "
                                                "It carried %3 sound; the next Throw to it takes another one, or choose one on its page.");
            fail(QStringLiteral("@info a Throw ended; %1 the Cast device's name, %2 seconds, %3 a sound"), message, {m_device.name, seconds, sound},
                 message.arg(m_device.name, seconds, sound));
            return;
        }
        fail(QStringLiteral("@info a Throw ended; %1 the Cast device's name, %2 seconds, %3 the device's player state, %4 its time in seconds, "
                            "%5 a sound"),
             QStringLiteral("%1 did not start playing within %2 seconds (it said %3, at %4 s). The Throw has ended. It carried %5 sound; the next "
                            "Throw to it takes another one, or choose one on its page."),
             {m_device.name, seconds, words, at, sound},
             QStringLiteral("%1 did not start playing within %2 seconds (it said %3, at %4 s). The Throw has ended. It carried %5 sound; the next "
                            "Throw to it takes another one, or choose one on its page.")
                 .arg(m_device.name, seconds, words, at, sound));
    });
    m_transportPoll.setInterval(2000);
    connect(&m_transportPoll, &QTimer::timeout, this, &ThrowSession::dlnaPoll);
    m_fullLook.setInterval(FullLookMs);
    connect(&m_fullLook, &QTimer::timeout, this, &ThrowSession::fullLook);
    connect(&m_streamer, &Streamer::encoderOpened, this, [this](const QString &name) {
        qCInfo(THROW) << "the picture for" << m_device.name << "is encoded by" << name;
        Q_EMIT stateChanged(m_state, m_detail); // the page names the encoder that runs, also when it changes during the Throw
        if (m_format && !m_dlnaControlSent && !checkMark(m_format->packing())) {
            return; // refused before the television is asked to play
        }
        if (m_format && m_dlnaControlSent && !canMark(m_format->packing())) {
            warnUnmarked(m_format->packing()); // an encoder made again while the Throw runs: the same warning
        }
        // a television is told the stream's address only now: no picture goes to it before its mark was checked
        if (m_plan.dlna && !m_dlnaControlSent && !m_stopping) {
            dlnaStart();
        }
    });
    m_fetchTimeout.setSingleShot(true);
    m_fetchTimeout.setInterval(FetchTimeoutMs);
    connect(&m_fetchTimeout, &QTimer::timeout, this, [this] {
        fail(QStringLiteral("@info a Throw failed; %1 is the Cast device's name, %2 a number of seconds"),
             QStringLiteral("%1 did not fetch the stream within %2 seconds."), {m_device.name, QString::number(FetchTimeoutMs / 1000)},
             QStringLiteral("%1 did not fetch the stream within %2 seconds.").arg(m_device.name, QString::number(FetchTimeoutMs / 1000)));
    });
}

ThrowSession::~ThrowSession()
{
    m_stopping = true;
}

void ThrowSession::start()
{
    if (!m_plan.error.isEmpty() && m_plan.dlna) {
        // what the television said it plays cannot carry the desktop: said with its own reason
        fail(m_plan.error.context, m_plan.error.message, m_plan.error.args, m_plan.error.english());
        return;
    }
    if (!m_plan.error.isEmpty()) {
        // the person's choice for this device cannot be met: refused with its reason, never replaced by another codec
        fail(QStringLiteral("@info a Throw cannot start as chosen; %1 is the Cast device's name, %2 why"),
             QStringLiteral("The Throw to %1 cannot start as chosen: %2. Choose another codec or mode on its page."),
             {m_device.name, m_plan.error.translated()},
             QStringLiteral("The Throw to %1 cannot start as chosen: %2. Choose another codec or mode on its page.").arg(m_device.name, m_plan.error.english()));
        return;
    }
    if (!m_row.known && !m_device.dlna) {
        Tell::unknownModel(m_device.id, m_device.name, m_device.model);
    }
    if (m_plan.dlna && m_renderers) {
        // kept in the list from now: a goodbye for it while the Throw is made is confirmed as one during the Throw is
        m_renderers->hold(m_device.id, true);
    }
    // The Cast route keeps its published stream in this package (row 888, continuation 3, settled 7, finding 10): no frame
    // packing mark is written into a Cast Throw until the Cast route's own row proves it. This switch is the one place that
    // decides it; the format is then not read for a Cast device, and its encoder is never given a packing.
    constexpr bool CastStreamCarriesTheMark = false;
    if (m_plan.video && m_plan.info.codec == QLatin1String("h264") && (m_plan.dlna || CastStreamCarriesTheMark)) {
        // the 3D format of the network screen, as KWin's output says it, goes to the encoder as the frame packing SEI (row
        // 888; the format and the eye swap stay the output's, in Display Settings, and KWin draws the swap itself)
        m_format = std::make_unique<OutputFormat>(m_device.id);
        connect(m_format.get(), &OutputFormat::changed, this, &ThrowSession::onFramePacking);
        connect(m_format.get(), &OutputFormat::unreadable, this, &ThrowSession::onFormatUnreadable);
        m_format->start();
    }
    setState(QStringLiteral("starting"));
    if (!m_plan.video) {
        startStream(0, 0); // a speaker or a group: the sound alone
        return;
    }
    m_screen.request(m_device.id, m_device.name, m_plan.mode.size, m_plan.mode.hz * 1000);
}

QString ThrowSession::sinkName() const
{
    return QStringLiteral("throw.") + m_device.id;
}

void ThrowSession::startStream(quint64 serial, quint32 node)
{
    if (m_streamStarted || m_stopping) {
        return;
    }
    m_streamStarted = true;
    // the sink is named as the design names the sound output: "Throw: <device>" (Daniel, 2026-10-14)
    const QString description = i18nc("@item the sound output of a Throw; %1 is the Cast device's name", "Throw: %1", m_device.name);
    if (m_device.address.isNull() || !m_streamer.start(m_plan, serial, node, m_device.address, sinkName(), description)) {
        const QString why = m_device.address.isNull() ? i18nc("@info after a colon: why the stream to a device stopped or could not start", "the device's address is not known") : m_streamer.error();
        fail(QStringLiteral("@info a Throw failed; %1 is the Cast device's name, %2 why the stream could not start"),
             QStringLiteral("The Throw to %1 could not start its stream: %2"), {m_device.name, why},
             QStringLiteral("The Throw to %1 could not start its stream: %2").arg(m_device.name, why));
        return;
    }
    if (m_plan.dlna) {
        // held in the list since start(): its own answers decide whether it is there (the polls)
        return; // the television is asked to play when the encoder has opened and its mark was checked
    }
    m_channel.open(m_device.address.toString(), m_device.port);
}

void ThrowSession::onFramePacking(const PipeWireBaseEncodedStream::FramePacking &packing)
{
    if (m_stopping) {
        return;
    }
    qCInfo(THROW) << "the screen for" << m_device.name << "is" << OutputFormat::words(packing)
                  << (m_format && m_format->swapEyes() ? "with the output's eye swap (KWin draws it; the mark keeps the mode's order)" : "");
    if (!m_streamStarted) {
        // the first reading: the stream starts with it, so the first frame is encoded with its mark
        m_streamer.setFramePacking(packing);
        if (m_screenMade) {
            startStream(m_serial, m_node);
        }
        return;
    }
    // a change while the Throw runs: checked before the encoder gets it, so no frame goes out with a mark it cannot write
    if (!m_streamer.encoderName().isEmpty() && !canMark(packing)) {
        if (!m_dlnaControlSent) {
            checkMark(packing); // not asked to play yet: refused
            return;
        }
        warnUnmarked(packing);
        return;
    }
    clearWarning();
    m_streamer.setFramePacking(packing);
}

void ThrowSession::onFormatUnreadable(const QString &reason)
{
    if (m_stopping) {
        return;
    }
    if (!m_plan.dlna) {
        // a Cast device's player shows the pair as it is drawn; its stream carries no mark
        qCWarning(THROW) << "the 3D format of the screen for" << m_device.name << "cannot be read:" << reason;
        return;
    }
    // a television switches to 3D only by the mark: a screen whose format is not known is not thrown as if it were 2D
    fail(QStringLiteral("@info a Throw cannot start; %1 the television's name, %2 why the screen format cannot be read"),
         QStringLiteral("The 3D format of the screen for %1 cannot be read, so the television could not be told it: %2. The Throw has not started."),
         {m_device.name, reason},
         QStringLiteral("The 3D format of the screen for %1 cannot be read, so the television could not be told it: %2. The Throw has not started.")
             .arg(m_device.name, reason));
}

bool ThrowSession::canMark(const PipeWireBaseEncodedStream::FramePacking &packing) const
{
    const QString encoder = m_streamer.encoderName();
    return packing.type == PipeWireBaseEncodedStream::FramePacking::Type::None || encoder.isEmpty() || !m_plan.dlna
        || PipeWireBaseEncodedStream::canWriteFramePacking(encoder, packing);
}

bool ThrowSession::checkMark(const PipeWireBaseEncodedStream::FramePacking &packing)
{
    if (canMark(packing)) {
        return true;
    }
    // a television switches to 3D by the mark: without it the person would see the pair flat, so this is said. The sentence
    // names no step the person cannot take: a network screen exists only while its Throw runs, and KWin gives the next
    // Throw to the same set the format it kept, so Display Settings has no moment to set it to 2D once the Throw is
    // refused (kscreen-doctor, Display Settings' backend, then lists no network screen)
    const QString encoder = m_plan.info.label;
    const QString message = QStringLiteral("This computer’s %1 encoder cannot write the 3D mark for the format saved for %2: %3. "
                                           "Both eyes would appear in one 2D picture. The Throw has not started.");
    fail(QStringLiteral("@info a Throw cannot carry the 3D mark; %1 a codec's short name, %2 the television's name, %3 the 3D format"), message,
         {encoder, m_device.name, OutputFormat::said(packing)}, QString(message).arg(encoder, m_device.name, OutputFormat::words(packing)));
    return false;
}

void ThrowSession::warnUnmarked(const PipeWireBaseEncodedStream::FramePacking &packing)
{
    // The Throw goes on without the mark, and the person is told at once what that does and what follows: KWin keeps the
    // format for this television's screen, and the next Throw to it would be refused (checkMark) with no moment to set it
    // back, since the screen exists only while a Throw runs. So it is said now, while the screen is in Display Settings
    // (row 888, continuation 4, settled 6; no switch of this program's own).
    const QString encoder = m_plan.info.label;
    const QString format = OutputFormat::words(packing);
    const QString context = QStringLiteral("@info a running Throw cannot carry the 3D mark; %1 a codec's short name, %2 the television's name, %3 the 3D format");
    const QString message = QStringLiteral("This computer’s %1 encoder cannot write the 3D mark for the format of the screen for %2: %3. Both eyes appear in one 2D picture. "
                                           "Open Display Settings now and set this screen to 2D before stopping. Otherwise the next Throw to %2 cannot start.");
    const QString english = QString(message).arg(encoder, m_device.name, format);
    qCWarning(THROW).noquote() << "warning:" << english;
    m_warning = Tell::words(context, message, {encoder, m_device.name, OutputFormat::said(packing)});
    m_said = m_warning;
    Tell::event(QStringLiteral("throwWarning"), m_warning);
    Q_EMIT stateChanged(m_state, m_detail);
}

void ThrowSession::clearWarning()
{
    if (m_warning.isEmpty()) {
        return;
    }
    qCInfo(THROW) << "the screen for" << m_device.name << "is in a format its encoder marks again: the warning is gone";
    if (m_said == m_warning) {
        m_said.clear();
    }
    m_warning.clear();
    Q_EMIT stateChanged(m_state, m_detail);
}

QString ThrowSession::didl() const
{
    // DIDL-Lite (ContentDirectory:1 metadata, AVTransport:1 2.4.1 CurrentURIMetaData): one video item, its res with the same
    // protocolInfo as the HTTP answer
    const QString title = i18nc("@title a television shows it as the name of what it plays; %1 is this computer's name", "Desktop of %1", QHostInfo::localHostName());
    const QString protocolInfo = QStringLiteral("http-get:*:%1:%2").arg(m_plan.info.mime, QString::fromLatin1(Streamer::dlnaFeatures()));
    return QStringLiteral("<DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" "
                          "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\">"
                          "<item id=\"0\" parentID=\"-1\" restricted=\"1\"><dc:title>%1</dc:title><upnp:class>object.item.videoItem</upnp:class>"
                          "<res protocolInfo=\"%2\">%3</res></item></DIDL-Lite>")
        .arg(Upnp::escape(title), Upnp::escape(protocolInfo), Upnp::escape(m_streamer.url()));
}

void ThrowSession::soundBlamedIf(const QString &words)
{
    const Sound s = Codecs::sound(m_plan.info.audioCodec);
    const QString w = words.toLower();
    QStringList names = {QStringLiteral("audio"), QStringLiteral("sound"), m_plan.info.audioCodec.section(QLatin1Char('-'), 0, 0)};
    if (!s.label.isEmpty()) {
        names << s.label.toLower();
    }
    for (const QString &n : std::as_const(names)) {
        if (!n.isEmpty() && w.contains(n)) {
            qCInfo(THROW) << m_device.name << "named the sound in" << words << "; recorded as not played there:" << m_plan.info.audioCodec;
            Q_EMIT soundNotStarted(m_plan.info.audioCodec);
            return;
        }
    }
}

void ThrowSession::failCall(const QString &action, const Upnp::Answer &a, const QString &refusal)
{
    using F = Upnp::Failure;
    qCWarning(THROW) << m_device.name << action << "failed" << a.errorCode << a.error;
    switch (a.failure) {
    case F::Fault: {
        soundBlamedIf(a.error);
        const QString code = QString::number(a.errorCode);
        fail(QStringLiteral("@info a Throw failed; %1 the television's name, %2 its own words, %3 its UPnP error number"), refusal,
             {m_device.name, a.error, code}, QString(refusal).arg(m_device.name, a.error, code));
        return;
    }
    case F::Unreachable:
        fail(CtxDevice, QStringLiteral("%1 could not be reached: %2"), {m_device.name, a.error},
             QStringLiteral("%1 could not be reached: %2").arg(m_device.name, a.error));
        return;
    case F::NoAnswer:
        fail(QStringLiteral("@info a Throw failed; %1 the television's name, %2 a number of seconds"),
             QStringLiteral("%1 did not answer within %2 seconds. Check the television and try again."), {m_device.name, QString::number(Upnp::TotalTimeMs / 1000)},
             QStringLiteral("%1 did not answer within %2 seconds. Check the television and try again.").arg(m_device.name, QString::number(Upnp::TotalTimeMs / 1000)));
        return;
    case F::NoService:
        fail(QStringLiteral("@info a Throw failed; %1 the television's name, %2 why"), QStringLiteral("%1 cannot be asked to play: %2."),
             {m_device.name, a.error}, QStringLiteral("%1 cannot be asked to play: %2.").arg(m_device.name, a.error));
        return;
    case F::Foreign:
    case F::NotSent:
        // the request never left this computer: told as not sent, never as an answer the set did not give; the request's
        // own name stays in the log
        qCWarning(THROW) << "the" << action << "request to" << m_device.name << "was not sent:" << a.error;
        fail(QStringLiteral("@info a Throw failed; %1 the television's name, %2 why the request was not sent"),
             QStringLiteral("This computer did not send its request to %1: %2. The Throw to it has ended."), {m_device.name, a.error},
             QStringLiteral("This computer did not send its request to %1: %2. The Throw to it has ended.").arg(m_device.name, a.error));
        return;
    case F::Compressed:
        fail(QStringLiteral("@info a Throw failed; %1 the television's name"),
             QStringLiteral("%1 answered in a compressed form this computer did not ask for and does not read. The Throw to it has ended."), {m_device.name},
             QStringLiteral("%1 answered in a compressed form this computer did not ask for and does not read. The Throw to it has ended.").arg(m_device.name));
        return;
    case F::Http:
    case F::Redirect:
    case F::TooLarge:
    case F::Malformed:
    case F::None:
        break;
    }
    const auto message = QStringLiteral("This computer could not use the reply from %1: %2.");
    fail(QStringLiteral("@info a Throw failed; %1 the television's name, %2 why its reply is of no use"), message, {m_device.name, a.error},
         message.arg(m_device.name, a.error));
}

void ThrowSession::dlnaStart()
{
    if (!m_renderers) {
        return;
    }
    m_dlnaControlSent = true;
    const QList<QPair<QString, QString>> instance = {{QStringLiteral("InstanceID"), QStringLiteral("0")}};
    // whatever the television plays is stopped first; fault 701 (AVTransport:1 2.4.12: the transition is not available,
    // nothing to stop) is the only answer taken as "nothing was playing"
    m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("Stop"), instance, {}, this, [this, instance](const Upnp::Answer &a) {
        if (m_stopping) {
            return;
        }
        if (!a.ok && !(a.failure == Upnp::Failure::Fault && a.errorCode == 701)) {
            failCall(QStringLiteral("Stop"), a, QStringLiteral("%1 refused to stop what it was playing: %2 (error %3). The Throw has not started."));
            return;
        }
        const QString url = m_streamer.url();
        qCInfo(THROW) << "asking" << m_device.name << "to play" << QString(url).section(QLatin1Char('/'), 0, -2) + QStringLiteral("/(token)") << "as"
                      << m_plan.info.mime;
        m_fetchTimeout.start();
        m_playTimeout.start();
        m_sinceLoad.start();
        m_loadAt = QDateTime::currentMSecsSinceEpoch();
        // the television fetches the stream inside this action (gmediarender, BigNetScreen's notes): the server already
        // answers and the encoder runs
        m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("SetAVTransportURI"),
                          instance + QList<QPair<QString, QString>>{{QStringLiteral("CurrentURI"), url}, {QStringLiteral("CurrentURIMetaData"), didl()}}, {},
                          this, [this, instance](const Upnp::Answer &a) {
            if (m_stopping) {
                return;
            }
            if (!a.ok) {
                failCall(QStringLiteral("SetAVTransportURI"), a, QStringLiteral("%1 refused the stream: %2 (error %3)."));
                return;
            }
            m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("Play"), instance + QList<QPair<QString, QString>>{{QStringLiteral("Speed"), QStringLiteral("1")}},
                              {}, this, [this](const Upnp::Answer &a) {
                if (m_stopping) {
                    return;
                }
                if (!a.ok) {
                    failCall(QStringLiteral("Play"), a, QStringLiteral("%1 refused to play the stream: %2 (error %3)."));
                    return;
                }
                m_transportPoll.start();
                dlnaPoll();
            });
        });
    });
}

void ThrowSession::dlnaPoll()
{
    // one poll at a time: a television that does not answer within the total time is one unanswered poll, not several
    if (m_pollInFlight || !m_renderers) {
        return;
    }
    m_pollInFlight = true;
    m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("GetTransportInfo"), {{QStringLiteral("InstanceID"), QStringLiteral("0")}},
                      {QStringLiteral("CurrentTransportState"), QStringLiteral("CurrentTransportStatus"), QStringLiteral("CurrentSpeed")}, this,
                      [this](const Upnp::Answer &a) {
        m_pollInFlight = false;
        if (m_stopping) {
            return;
        }
        if (!a.answered()) {
            ++m_unanswered;
            qCWarning(THROW) << m_device.name << "did not answer GetTransportInfo (" << m_unanswered << "in a row):" << a.error;
            if (m_unanswered >= UnansweredPollsToEnd) {
                // DLNA has no heartbeat of its own: three polls in a row without an answer end the Throw, and with it the
                // network screen and the "Throw: <set>" sound output (teardown)
                fail(QStringLiteral("@info a Throw ended; %1 is the television's name"), QStringLiteral("%1 no longer answers. The Throw to it has ended."),
                     {m_device.name}, QStringLiteral("%1 no longer answers. The Throw to it has ended.").arg(m_device.name));
            }
            return;
        }
        m_unanswered = 0;
        if (!a.ok) {
            qCWarning(THROW) << m_device.name << "answered GetTransportInfo with" << a.error << a.errorCode;
            return;
        }
        const QString state = a.values.value(QStringLiteral("CurrentTransportState"));
        m_transportState = state;
        m_statusAt = QDateTime::currentMSecsSinceEpoch();
        m_media = QJsonObject{{QStringLiteral("playerState"), state}, {QStringLiteral("idleReason"), a.values.value(QStringLiteral("CurrentTransportStatus"))}};
        if (m_fullLook.isActive()) {
            qCInfo(THROW) << m_device.name << "holds" << m_streamer.waiting() << "bytes of the stream unread and says" << state;
        }
        if (state == QLatin1String("PAUSED_PLAYBACK") && (m_dlnaPlaying || m_fullLook.isActive())) {
            // the person paused it on the television: nothing is queued for it until it plays again
            setPausedOnDevice(true);
            return;
        }
        if (state == QLatin1String("PLAYING")) {
            setPausedOnDevice(false);
            if (!m_dlnaPlaying) {
                m_dlnaPlaying = true;
                m_firstPlayingAt = m_statusAt;
                m_playTimeout.stop();
                const double seconds = m_sinceLoad.isValid() ? m_sinceLoad.elapsed() / 1000.0 : -1;
                qCInfo(THROW) << m_device.name << "plays," << seconds << "s after SetAVTransportURI, with" << m_plan.info.audioCodec;
                Q_EMIT soundPlayed(m_plan.info.audioCodec, seconds);
            }
            if (m_state == QLatin1String("starting")) {
                Tell::clear(m_device.id);
                Tell::event(QStringLiteral("throwStarted"), i18nc("@info:status a Throw runs; %1 is the Cast device's name", "Throwing to %1.", m_device.name));
                setState(QStringLiteral("throwing"));
            }
        } else if (m_dlnaPlaying && (state == QLatin1String("STOPPED") || state == QLatin1String("NO_MEDIA_PRESENT"))) {
            // the television stopped by itself (its remote, another controller, the end of what it could play)
            ended(QStringLiteral("player-gone"), i18nc("@info:status a Throw ended on the device's side; %1 is its name", "%1 closed the Throw.", m_device.name));
        }
    });
}

void ThrowSession::askNow(const Upnp::Reply &reply)
{
    if (!m_renderers) {
        return;
    }
    m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("GetTransportInfo"), {{QStringLiteral("InstanceID"), QStringLiteral("0")}},
                      {QStringLiteral("CurrentTransportState"), QStringLiteral("CurrentTransportStatus"), QStringLiteral("CurrentSpeed")}, this,
                      [this, reply](const Upnp::Answer &a) {
        if (m_stopping || m_state == QLatin1String("stopped") || m_state == QLatin1String("failed")) {
            return;
        }
        reply(a);
    });
}

void ThrowSession::setPausedOnDevice(bool paused)
{
    if (paused) {
        m_fullLook.stop(); // a paused set holds what it holds: nothing more is queued until it plays
    }
    if (paused == m_streamer.paused()) {
        return;
    }
    qCInfo(THROW) << m_device.name << (paused ? "is paused on the device: the stream waits" : "plays again: the stream goes on live");
    m_streamer.setPaused(paused);
    Q_EMIT stateChanged(m_state, m_detail); // the device data says it (pausedOnTelevision)
}

void ThrowSession::onReaderFull(qint64 waiting)
{
    if (m_stopping || m_state == QLatin1String("stopped") || m_state == QLatin1String("failed") || m_fullLook.isActive()) {
        return;
    }
    // A set that falls behind is not ended for it: a television on a weak network says TRANSITIONING or PLAYING and takes
    // its queue a little later. Its queue is looked at every FullLookMs and the set asked (a paused one says so); a set that
    // took its queue goes on live from the next key frame; only one that took nothing for NotTakenEndsMs ends the Throw. A
    // Cast device keeps its published end conditions: it is watched and goes on live, and is never ended here.
    qCWarning(THROW) << m_device.name << "holds" << waiting << "bytes of the stream unread: its queue is looked at every" << FullLookMs << "ms";
    m_fullLastWaiting = waiting;
    m_sinceTaken.start();
    m_fullAsks = 0;
    m_fullLook.start();
    fullLook();
}

void ThrowSession::fullLook()
{
    if (m_stopping) {
        m_fullLook.stop();
        return;
    }
    const qint64 waiting = m_streamer.waiting();
    if (waiting < m_fullLastWaiting) {
        // it took some: the 8 s count again, and so do the questions
        m_fullLastWaiting = waiting;
        m_sinceTaken.restart();
        m_fullAsks = 0;
    }
    if (waiting == 0) {
        m_fullLook.stop();
        qCInfo(THROW) << m_device.name << "took what it held:" << "the stream goes on live";
        m_streamer.goOnLive();
        return;
    }
    if (m_sinceTaken.elapsed() >= NotTakenEndsMs) {
        if (!m_plan.dlna) {
            qCWarning(THROW) << m_device.name << "took nothing of the stream for" << m_sinceTaken.elapsed() / 1000 << "s; a Cast Throw ends only by the device's own state";
            m_sinceTaken.restart();
            return;
        }
        m_fullLook.stop();
        qCWarning(THROW) << m_device.name << "took nothing of the" << waiting << "bytes it holds for" << m_sinceTaken.elapsed() << "ms";
        const QString seconds = QString::number(NotTakenEndsMs / 1000);
        if (m_streamer.fetchRefused()) {
            const auto message = QStringLiteral("%1 has not taken the stream for %2 seconds. This computer could not answer a request for the stream. The Throw has ended.");
            fail(QStringLiteral("@info a Throw ended; %1 is the television's name, %2 a number of seconds"), message,
                 {m_device.name, seconds}, message.arg(m_device.name, seconds));
            return;
        }
        fail(QStringLiteral("@info a Throw ended; %1 is the television's name, %2 a number of seconds"),
             QStringLiteral("%1 has not taken the stream for %2 seconds, so the Throw to it has ended. A weak network between this computer and the television is the "
                            "usual cause."),
             {m_device.name, seconds},
             QStringLiteral("%1 has not taken the stream for %2 seconds, so the Throw to it has ended. A weak network between this computer and the television is the "
                            "usual cause.")
                 .arg(m_device.name, seconds));
        return;
    }
    if (m_plan.dlna && m_fullAsks < FullAsks && !m_pollInFlight) {
        // asked through the poll (one question at a time); its answer tells a pause, and three unanswered end the Throw
        ++m_fullAsks;
        m_transportPoll.start(); // the next regular poll counts from this one
        dlnaPoll();
    }
}

void ThrowSession::goodbyeHeard()
{
    if (m_stopping || !m_plan.dlna || m_state == QLatin1String("stopped") || m_state == QLatin1String("failed")) {
        return;
    }
    // any host on the network can send a goodbye from the set's address (SSDP has no sender check): the set is asked, one
    // question at a time, and the Throw goes on when it answers; the goodbyes that come meanwhile are counted
    if (m_goodbyeAsking) {
        ++m_goodbyesWhileAsking;
        return;
    }
    m_goodbyeAsking = true;
    m_goodbyesWhileAsking = 0;
    askNow([this](const Upnp::Answer &a) {
        m_goodbyeAsking = false;
        if (a.answered()) {
            if (m_renderers) {
                m_renderers->log(m_device.id, QStringLiteral("byeanswered"),
                                 QStringLiteral("SSDP: a goodbye for %1 was received, and %2 more while it was asked, but it answered (%3): ignored")
                                     .arg(m_device.name, QString::number(m_goodbyesWhileAsking),
                                          a.ok ? a.values.value(QStringLiteral("CurrentTransportState")) : a.error));
            }
            return;
        }
        Renderers *renderers = m_renderers;
        const QString id = m_device.id;
        fail(QStringLiteral("@info a Throw ended; %1 is the device's name"),
             QStringLiteral("%1 did not answer after a goodbye for it was received on the network. The Throw to it has ended."), {m_device.name},
             QStringLiteral("%1 did not answer after a goodbye for it was received on the network. The Throw to it has ended.").arg(m_device.name));
        if (renderers) {
            renderers->forget(id, QStringLiteral("byebye"), QStringLiteral("it did not answer after a goodbye for it was received"));
        }
    });
}

void ThrowSession::gone(const QString &why)
{
    if (m_state == QLatin1String("stopped") || m_state == QLatin1String("failed")) {
        return;
    }
    if (why == QLatin1String("byebye")) {
        fail(QStringLiteral("@info a Throw ended; %1 is the device's name"),
             QStringLiteral("A goodbye for %1 was received on the network. The Throw to it has ended."), {m_device.name},
             QStringLiteral("A goodbye for %1 was received on the network. The Throw to it has ended.").arg(m_device.name));
    } else if (why == QLatin1String("network-down")) {
        fail(QStringLiteral("@info a Throw ended; %1 is the device's name"),
             QStringLiteral("The network on which %1 was found went down. The Throw to it has ended."), {m_device.name},
             QStringLiteral("The network on which %1 was found went down. The Throw to it has ended.").arg(m_device.name));
    } else {
        stop();
    }
}

QJsonObject ThrowSession::status() const
{
    return {
        {QStringLiteral("state"), m_state},
        {QStringLiteral("detail"), m_detail},
        {QStringLiteral("playerState"), m_media.value(QStringLiteral("playerState")).toString()},
        {QStringLiteral("idleReason"), m_media.value(QStringLiteral("idleReason")).toString()},
        {QStringLiteral("currentTime"), m_media.value(QStringLiteral("currentTime")).toDouble()},
        {QStringLiteral("bytesFetched"), double(m_streamer.bytesServed())},
        {QStringLiteral("codec"), m_plan.video ? m_plan.info.codec : QString()},
        {QStringLiteral("mode"), m_plan.video ? m_plan.mode.text() : QString()},
        {QStringLiteral("encoder"), encoder()},
        {QStringLiteral("container"), m_plan.info.format},
        {QStringLiteral("sound"), m_plan.info.audioCodec},
        {QStringLiteral("sink"), sinkName()},
        {QStringLiteral("listen"), m_streamer.listenAddress().toString()},
        // the times a person lives with: the device's time t shows what this computer had encoded at readerZeroAt + t, so
        // at statusAt the device is (statusAt - readerZeroAt) / 1000 - currentTime seconds behind the screen
        {QStringLiteral("loadAt"), double(m_loadAt)},
        {QStringLiteral("statusAt"), double(m_statusAt)},
        {QStringLiteral("firstPlayingAt"), double(m_firstPlayingAt)},
        {QStringLiteral("readerZeroAt"), double(m_streamer.readerZeroAt())},
        {QStringLiteral("said"), said()},
        {QStringLiteral("warning"), warning()},
        {QStringLiteral("pausedOnTelevision"), m_streamer.paused()},
    };
}

void ThrowSession::stop()
{
    if (m_state == QLatin1String("stopped") || m_state == QLatin1String("failed")) {
        return;
    }
    if (m_channel.isReady() && !m_sessionId.isEmpty()) {
        m_channel.stopApp(m_sessionId);
    }
    if (m_plan.dlna && m_renderers && m_dlnaControlSent) {
        // sent through the daemon's televisions, which outlive this session
        m_renderers->call(m_device.id, Renderers::Service::AVTransport, QStringLiteral("Stop"), {{QStringLiteral("InstanceID"), QStringLiteral("0")}}, {},
                          m_renderers, [name = m_device.name](const Upnp::Answer &a) {
            qCInfo(THROW) << "Stop sent to" << name << (a.ok ? QStringLiteral("(done)") : QStringLiteral("(it answered: %1)").arg(a.error));
        });
    }
    ended(QStringLiteral("stopped"), i18nc("@info:status a Throw ended; %1 is the Cast device's name", "The Throw to %1 has ended.", m_device.name));
}

void ThrowSession::ended(const QString &code, const QString &text)
{
    Tell::event(QStringLiteral("throwEnded"), text);
    m_said = text;
    m_refetch.stop();
    m_interruption.clear();
    m_warning.clear();
    setState(QStringLiteral("stopped"), code);
    teardown();
}

void ThrowSession::fail(const QString &context, const QString &message, const QStringList &args, const QString &english)
{
    if (m_state == QLatin1String("failed") || m_state == QLatin1String("stopped")) {
        return;
    }
    Tell::failure(m_device.id, context, message, args, english);
    m_said = Tell::words(context, message, args);
    m_refetch.stop();
    m_interruption.clear();
    m_warning.clear();
    setState(QStringLiteral("failed"), english);
    teardown();
}

void ThrowSession::setState(const QString &state, const QString &detail)
{
    m_state = state;
    m_detail = detail;
    qCInfo(THROW) << m_device.name << "->" << state << detail;
    Q_EMIT stateChanged(state, detail);
}

void ThrowSession::teardown()
{
    m_stopping = true;
    m_encoderEnd.stop();
    m_fetchTimeout.stop();
    m_poll.stop();
    m_playTimeout.stop();
    m_transportPoll.stop();
    m_fullLook.stop();
    if (m_plan.dlna && m_renderers) {
        m_renderers->hold(m_device.id, false);
    }
    if (m_format) {
        // later: teardown can run inside one of its signals (a format that cannot be read is said while the screen is made)
        m_format->disconnect(this);
        m_format.release()->deleteLater();
    }
    m_channel.close();
    m_streamer.stop();
    m_screen.close();
    Q_EMIT finished();
}

void ThrowSession::onReceiverStatus(const QJsonObject &status, int)
{
    const QJsonArray applications = status.value(QStringLiteral("applications")).toArray();
    for (const auto &value : applications) {
        const QJsonObject app = value.toObject();
        if (app.value(QStringLiteral("appId")).toString() != DefaultMediaReceiver) {
            continue;
        }
        m_transportId = app.value(QStringLiteral("transportId")).toString();
        m_sessionId = app.value(QStringLiteral("sessionId")).toString();
        if (!m_loadSent && !m_transportId.isEmpty()) {
            m_loadSent = true;
            const QString url = m_streamer.url();
            // the stream's address without its token: the token is what lets a reader fetch the stream
            qCInfo(THROW) << "asking" << m_device.name << "to load" << QString(url).section(QLatin1Char('/'), 0, -2) + QStringLiteral("/(token)");
            m_channel.load(m_transportId, url, m_streamer.contentType());
            m_fetchTimeout.start();
            m_playTimeout.start();
            m_sinceLoad.start();
            m_loadAt = QDateTime::currentMSecsSinceEpoch();
        }
        return;
    }
    if (m_loadSent && m_state == QLatin1String("throwing")) {
        // our player is no longer running on the device: someone else cast to it, or it was closed there
        ended(QStringLiteral("player-gone"), i18nc("@info:status a Throw ended on the device's side; %1 is its name", "%1 closed the Throw.", m_device.name));
    }
}

void ThrowSession::onMediaStatus(const QJsonObject &payload)
{
    const QJsonArray statuses = payload.value(QStringLiteral("status")).toArray();
    for (const auto &value : statuses) {
        const QJsonObject status = value.toObject();
        m_media = status;
        m_statusAt = QDateTime::currentMSecsSinceEpoch();
        const QString player = status.value(QStringLiteral("playerState")).toString();
        // the device plays once its time has run past a second: a real Chromecast says PLAYING at its time 0 and then buffers
        // there for ever with some sounds (E-AC-3, Vorbis; FLAC, Opus and MP3 for tens of seconds), measured on 2026-11-25,
        // so the first PLAYING alone is not playing; it began playing at the status's time less its own time
        const double current = status.value(QStringLiteral("currentTime")).toDouble();
        if (player == QLatin1String("PLAYING") && !m_played && current >= 1.0) {
            // the device plays: the sound it carries is recorded as played on this device, with how long it took
            m_played = true;
            m_firstPlayingAt = m_statusAt - qint64(current * 1000);
            m_playTimeout.stop();
            const double seconds = m_sinceLoad.isValid() ? qMax(0.0, m_sinceLoad.elapsed() / 1000.0 - current) : -1;
            qCInfo(THROW) << m_device.name << "plays, " << seconds << "s after LOAD, with" << m_plan.info.audioCodec;
            Q_EMIT soundPlayed(m_plan.info.audioCodec, seconds);
        }
        if (player == QLatin1String("PAUSED") && m_played) {
            setPausedOnDevice(true);
        } else if (player == QLatin1String("PLAYING") || player == QLatin1String("BUFFERING")) {
            setPausedOnDevice(false);
        }
        if ((player == QLatin1String("PLAYING") || player == QLatin1String("BUFFERING")) && m_state == QLatin1String("starting")) {
            Tell::clear(m_device.id);
            Tell::event(QStringLiteral("throwStarted"), i18nc("@info:status a Throw runs; %1 is the Cast device's name", "Throwing to %1.", m_device.name));
            setState(QStringLiteral("throwing"));
            m_poll.start();
        } else if (player == QLatin1String("IDLE") && status.value(QStringLiteral("idleReason")).toString() == QLatin1String("ERROR")) {
            fail(CtxDevice, QStringLiteral("%1 refused the stream: %2"), {m_device.name, QStringLiteral("ERROR")},
                 QStringLiteral("%1 refused the stream: %2").arg(m_device.name, QStringLiteral("ERROR")));
        }
    }
}

} // namespace Throw
