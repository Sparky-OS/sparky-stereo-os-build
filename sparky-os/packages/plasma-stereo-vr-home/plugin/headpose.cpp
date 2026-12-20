/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "headpose.h"

#include <core/backendoutput.h>
#include <core/output.h>
#include <core/renderloop.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include "poserule.h"
#include "problems.h"

#include <QLoggingCategory>
#include <QQuickWindow>

#include <cerrno>
#include <cmath>
#include <cstring>
#include <ctime>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

Q_LOGGING_CATEGORY(VRHOME_POSE, "org.sparky.vrhome.pose", QtWarningMsg)

namespace
{
// the record (KRdp's HeadsetPoseConsumer and src/StereoPose.h; the runtime's target_rdp_head.c reads the same)
constexpr int RecordSize = 160;
constexpr quint16 Abi = 1;
enum Kind : quint16 {
    Register = 0,
    Pose = 1,
    Invalidate = 2,
    Unregister = 3,
};
const char *const Reasons[] = {"none", "no sensor", "unsupported version", "permission denied", "camera unavailable",
                               "encoder unavailable", "tracker unavailable", "timing unavailable", "stale input",
                               "invalid message", "calibration required", "peer disconnected", "sensor restarted"};
// the protocol page's limits for a usable pose (poserule.h), which the runtime's target_rdp_head.c keeps too
constexpr quint64 MaxAgeNs = PoseRule::MaxAgeNs;
constexpr double NormTolerance = 0.001;
// Row 1308: when a stop of head tracking is told, decided here, in the home, and what is told is shown (continuation 5
// of row 1301). The notifier shows a record 300 ms after the store changes and closes its message when the record
// clears (sparky-stereo-problems-plasma, src/notifier.cpp lines 75 and 139 to 145), so the home writes the record the
// way it is to be shown and keeps it long enough to be read; no second timer judges it.
// - After StopAfterMs without a usable pose (the stopAfter property's default) the record "the pose stopped" is kept with
//   the engine's "notify": false: the Problems page lists it, the notifier stays silent.
// - When the stop has lasted StopAfterMs + ToldAfterMs and the phone session's message is free (no stop of this session
//   was told yet, or tracking held SteadyTrackingNs from the poses' last return to this stop's beginning), the record is
//   kept again in place, same key and message, without "notify": false. That write is the moment the stop counts as
//   told. When the message is not free the record stays listed.
// - A record kept to be shown stands at least ShownForMs after that write, also when poses return sooner; the poses'
//   return is still what the 60 s of steady tracking count from. A stop that begins while it is held changes nothing.
// All four figures are the main session's (continuations 3 and 5 of row 1301), not Daniel's words and not measured.
constexpr int StopAfterMs = 1000;
constexpr quint64 ToldAfterMs = 500;
constexpr quint64 ShownForMs = 5000;
constexpr quint64 SteadyTrackingNs = 60'000'000'000;

quint64 bootNs()
{
    timespec ts{};
    clock_gettime(CLOCK_BOOTTIME, &ts);
    return quint64(ts.tv_sec) * 1'000'000'000ull + quint64(ts.tv_nsec);
}

template<typename T>
T readLe(const unsigned char *p)
{
    T value;
    std::memcpy(&value, p, sizeof(T));
    return value; // little endian host (amd64, arm64)
}

bool nonZero(const unsigned char *p, int size)
{
    for (int i = 0; i < size; ++i) {
        if (p[i]) {
            return true;
        }
    }
    return false;
}

QString reasonName(quint16 reason)
{
    return reason < std::size(Reasons) ? QString::fromLatin1(Reasons[reason]) : QStringLiteral("reason %1").arg(reason);
}
}

HeadPose::HeadPose(QObject *parent)
    : QObject(parent)
{
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    m_socketPath = runtime.isEmpty() ? QString() : runtime + QStringLiteral("/stereodroidvr/pose");
    m_stopAfterMs = StopAfterMs;
    m_staleTimer.setInterval(20);
    connect(&m_staleTimer, &QTimer::timeout, this, &HeadPose::checkStale);
}

HeadPose::~HeadPose()
{
    stop();
}

bool HeadPose::active() const
{
    return m_active;
}

void HeadPose::setActive(bool active)
{
    if (m_active == active) {
        return;
    }
    m_active = active;
    if (active) {
        listen();
    } else {
        stop();
    }
    Q_EMIT activeChanged();
}

QString HeadPose::socketPath() const
{
    return m_socketPath;
}

QQuaternion HeadPose::orientation() const
{
    return m_orientation;
}

bool HeadPose::tracking() const
{
    return m_tracking;
}

QString HeadPose::state() const
{
    return m_state;
}

quint64 HeadPose::origin() const
{
    return m_origin;
}

bool HeadPose::registered() const
{
    return m_registered;
}

QString HeadPose::outputId() const
{
    return m_outputId;
}

bool HeadPose::stopKept() const
{
    return m_stopKept;
}

void HeadPose::setRegistered(bool registered, const QString &outputId)
{
    if (!registered) {
        clearStop();
        m_inStop = false;
    }
    if (m_registered == registered && m_outputId == outputId) {
        return;
    }
    if (registered && !m_registered) {
        // a new phone session: its message is free
        m_stopToldInSession = false;
        m_posesReturnedAt = 0;
        m_inStop = false;
    }
    m_registered = registered;
    m_outputId = outputId;
    m_registeredAt = registered ? bootNs() : 0;
    m_phoneNotTracking = false;
    qCInfo(VRHOME_POSE).noquote() << "head pose:" << (registered ? QStringLiteral("a phone registered for the output id %1").arg(outputId)
                                                                : QStringLiteral("no phone registered"));
    Q_EMIT registeredChanged();
}

// the pose stopped: one key, said in the person's language by the problems engine; NOTIFY false keeps it listed, not shown
bool HeadPose::keepRecord(bool notify)
{
    return Problems::keep(QStringLiteral("pose-stopped"), QStringLiteral("LOCAL2"),
                          {m_outputName.isEmpty() ? m_outputId : m_outputName, m_phoneNotTracking ? QStringLiteral("@LOCAL4") : QStringLiteral("@LOCAL3")},
                          notify ? QByteArray() : QByteArrayLiteral("{\"data\":{\"notify\":false}}"));
}

// StopAfterMs without a usable pose: the record is kept, listed and not shown, whatever the session's state
void HeadPose::keepStop()
{
    if (m_stopKept) {
        return;
    }
    m_stopToldAt = 0;
    m_holdUntil = 0;
    m_stopJudged = false;
    if (qEnvironmentVariableIsSet("VRH_NO_PROBLEMS")) { // the rig's red "noproblems"
        qCInfo(VRHOME_POSE) << "head pose: stopped; not kept (VRH_NO_PROBLEMS)";
        m_stopKept = true;
        Q_EMIT stopKeptChanged();
        return;
    }
    m_stopKept = keepRecord(false);
    if (m_stopKept) {
        qCInfo(VRHOME_POSE, "head pose: no usable pose for %d ms: the record \"the pose stopped\" is kept, listed and not shown", m_stopAfterMs);
        Q_EMIT stopKeptChanged();
    }
}

// StopAfterMs + ToldAfterMs without a usable pose: the record is kept again to be shown when the session's message is
// free; SINCE is when the stop began (its last usable pose, or the registration)
void HeadPose::tellStop(quint64 since)
{
    m_stopJudged = true;
    if (qEnvironmentVariableIsSet("VRH_NO_PROBLEMS")) {
        return;
    }
    const quint64 tracked = m_posesReturnedAt && since >= m_posesReturnedAt ? since - m_posesReturnedAt : 0;
    if (m_stopToldInSession && tracked < SteadyTrackingNs) {
        qCInfo(VRHOME_POSE, "head pose: stopped again %.1f s after tracking came back, less than the %.0f s of steady tracking after which it is told again: "
                            "kept, not notified",
               tracked / 1e9, SteadyTrackingNs / 1e9);
        return;
    }
    if (keepRecord(true)) {
        m_stopToldAt = bootNs();
        m_stopToldInSession = true;
        qCInfo(VRHOME_POSE, "head pose: no usable pose for %llu ms: the record \"the pose stopped\" is kept again to be shown (told); it stands at least %llu ms",
               static_cast<unsigned long long>((m_stopToldAt - since) / 1'000'000), static_cast<unsigned long long>(ShownForMs));
    }
}

// a usable pose after a stop: the record goes, unless it was kept to be shown less than ShownForMs ago; then it is held
// until then, so the notifier keeps the message on the screen that long
void HeadPose::posesReturned(quint64 now)
{
    if (!m_inStop) {
        return;
    }
    m_inStop = false;
    m_posesReturnedAt = now; // the 60 s of steady tracking count from here, never from the record's clearing
    if (m_holdUntil) {
        qCInfo(VRHOME_POSE, "head pose: poses returned again; the record \"the pose stopped\" stays shown %llu ms more, as it was",
               static_cast<unsigned long long>((m_holdUntil > now ? m_holdUntil - now : 0) / 1'000'000));
        return;
    }
    if (m_stopKept && m_stopToldAt && now - m_stopToldAt < ShownForMs * 1'000'000) {
        m_holdUntil = m_stopToldAt + ShownForMs * 1'000'000;
        qCInfo(VRHOME_POSE, "head pose: poses returned %llu ms after the record \"the pose stopped\" was kept to be shown: it stays until %llu ms after "
                            "that, %llu ms from now",
               static_cast<unsigned long long>((now - m_stopToldAt) / 1'000'000), static_cast<unsigned long long>(ShownForMs),
               static_cast<unsigned long long>((m_holdUntil - now) / 1'000'000));
        return;
    }
    clearStop();
}

// the record shown stood ShownForMs: it goes, or, when a stop that began while it was held still runs, it stays listed
// for that stop as any stop the session's message is not free for
void HeadPose::endHold()
{
    m_holdUntil = 0;
    if (m_inStop && keepRecord(false)) {
        m_stopToldAt = 0;
        m_stopJudged = false;
        qCInfo(VRHOME_POSE, "head pose: the record \"the pose stopped\" was shown for %llu ms; a stop that began meanwhile still runs: listed, not shown",
               static_cast<unsigned long long>(ShownForMs));
        return;
    }
    qCInfo(VRHOME_POSE, "head pose: the record \"the pose stopped\" was shown for %llu ms: cleared", static_cast<unsigned long long>(ShownForMs));
    clearStop();
}

// the record goes at once: poses returned after a stop that was not shown, the record's time to be shown is over, or the
// phone session ended
void HeadPose::clearStop()
{
    if (!m_stopKept) {
        return;
    }
    m_stopKept = false;
    m_stopToldAt = 0;
    m_holdUntil = 0;
    m_stopJudged = false;
    if (!qEnvironmentVariableIsSet("VRH_NO_PROBLEMS")) {
        Problems::clear(QStringLiteral("pose-stopped"));
    }
    Q_EMIT stopKeptChanged();
}

void HeadPose::setState(bool tracking, const QString &state)
{
    if (m_tracking == tracking && m_state == state) {
        return;
    }
    m_tracking = tracking;
    m_state = state;
    qCInfo(VRHOME_POSE).noquote() << "head pose:" << state;
    Q_EMIT stateChanged();
}

void HeadPose::listen()
{
    if (m_socketPath.isEmpty()) {
        setState(false, QStringLiteral("no XDG_RUNTIME_DIR, so no pose socket: the head stays where it is"));
        return;
    }
    const QByteArray path = QFile::encodeName(m_socketPath);
    const QByteArray dir = QFile::encodeName(QFileInfo(m_socketPath).path());
    if (mkdir(dir.constData(), 0700) != 0 && errno != EEXIST) {
        setState(false, QStringLiteral("cannot make %1: %2").arg(QString::fromLocal8Bit(dir), QString::fromLocal8Bit(strerror(errno))));
        return;
    }
    sockaddr_un address{};
    address.sun_family = AF_UNIX;
    if (size_t(path.size()) >= sizeof(address.sun_path)) {
        setState(false, QStringLiteral("the pose socket's path is too long: %1").arg(m_socketPath));
        return;
    }
    std::memcpy(address.sun_path, path.constData(), path.size());
    m_listenFd = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (bind(m_listenFd, reinterpret_cast<sockaddr *>(&address), sizeof(address)) != 0 && errno == EADDRINUSE) {
        // a live owner is never displaced (the runtime's rule): only a socket nobody answers is taken over
        const int probe = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
        const bool live = ::connect(probe, reinterpret_cast<sockaddr *>(&address), sizeof(address)) == 0;
        close(probe);
        if (live) {
            close(m_listenFd);
            m_listenFd = -1;
            setState(false, QStringLiteral("another program owns the pose socket %1: the head stays where it is").arg(m_socketPath));
            return;
        }
        unlink(path.constData());
        if (bind(m_listenFd, reinterpret_cast<sockaddr *>(&address), sizeof(address)) != 0) {
            setState(false, QStringLiteral("cannot bind %1: %2").arg(m_socketPath, QString::fromLocal8Bit(strerror(errno))));
            close(m_listenFd);
            m_listenFd = -1;
            return;
        }
    }
    chmod(path.constData(), 0600);
    if (::listen(m_listenFd, 1) != 0) {
        setState(false, QStringLiteral("cannot listen on %1").arg(m_socketPath));
        return;
    }
    m_listenNotifier = std::make_unique<QSocketNotifier>(m_listenFd, QSocketNotifier::Read);
    connect(m_listenNotifier.get(), &QSocketNotifier::activated, this, &HeadPose::accept);
    m_staleTimer.start();
    setState(false, QStringLiteral("waiting for the phone on %1").arg(m_socketPath));
}

void HeadPose::stop()
{
    m_staleTimer.stop();
    setRegistered(false, QString());
    m_peerNotifier.reset();
    m_listenNotifier.reset();
    if (m_peerFd >= 0) {
        close(m_peerFd);
        m_peerFd = -1;
    }
    if (m_listenFd >= 0) {
        close(m_listenFd);
        m_listenFd = -1;
        unlink(QFile::encodeName(m_socketPath).constData());
    }
}

void HeadPose::accept()
{
    const int fd = accept4(m_listenFd, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC);
    if (fd < 0) {
        return;
    }
    ucred credentials{};
    socklen_t length = sizeof(credentials);
    if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &credentials, &length) != 0 || credentials.uid != getuid()) {
        qCWarning(VRHOME_POSE) << "head pose: refused a peer of another user";
        close(fd);
        return;
    }
    if (m_peerFd >= 0) {
        qCWarning(VRHOME_POSE) << "head pose: refused a second peer; the first stays";
        close(fd);
        return;
    }
    m_peerFd = fd;
    setRegistered(false, QString());
    m_lastCapture = 0;
    m_peerNotifier = std::make_unique<QSocketNotifier>(fd, QSocketNotifier::Read);
    connect(m_peerNotifier.get(), &QSocketNotifier::activated, this, &HeadPose::readPeer);
    setState(false, QStringLiteral("phone connected, waiting for its registration"));
}

void HeadPose::dropPeer(const QString &why)
{
    m_peerNotifier.reset();
    if (m_peerFd >= 0) {
        close(m_peerFd);
        m_peerFd = -1;
    }
    setRegistered(false, QString());
    setState(false, QStringLiteral("%1; the head holds its last orientation").arg(why));
}

void HeadPose::readPeer()
{
    // like the runtime, at most 16 records per wake
    for (int i = 0; i < 16; ++i) {
        unsigned char record[RecordSize + 1];
        const ssize_t size = recv(m_peerFd, record, sizeof(record), 0);
        if (size == 0) {
            dropPeer(QStringLiteral("the phone left"));
            return;
        }
        if (size < 0) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) {
                return;
            }
            dropPeer(QStringLiteral("the pose socket failed: %1").arg(QString::fromLocal8Bit(strerror(errno))));
            return;
        }
        if (size != RecordSize || std::memcmp(record, "SDVR", 4) != 0 || readLe<quint16>(record + 4) != Abi || nonZero(record + 150, 10)) {
            dropPeer(QStringLiteral("a pose record of the wrong form (%1 bytes)").arg(size));
            return;
        }
        const quint16 kind = readLe<quint16>(record + 6);
        if (kind == Register) {
            if (!nonZero(record + 8, 16) || !nonZero(record + 24, 16) || !nonZero(record + 40, 16) || !nonZero(record + 56, 16)) {
                dropPeer(QStringLiteral("a registration without its four identities"));
                return;
            }
            setRegistered(true, QString::fromLatin1(QByteArray(reinterpret_cast<const char *>(record + 56), 16).toHex()));
            setState(false, QStringLiteral("phone registered, waiting for a pose"));
            continue;
        }
        if (!m_registered) {
            dropPeer(QStringLiteral("a record before the registration"));
            return;
        }
        if (kind == Unregister) {
            dropPeer(QStringLiteral("the phone ended its session"));
            return;
        }
        const quint16 reason = readLe<quint16>(record + 148);
        if (kind == Invalidate) {
            m_phoneNotTracking = true;
            setState(false, QStringLiteral("the phone is not tracking (%1); the head holds its last orientation").arg(reasonName(reason)));
            continue;
        }
        if (kind != Pose) {
            dropPeer(QStringLiteral("a record of unknown kind %1").arg(kind));
            return;
        }
        const quint64 now = bootNs();
        const quint64 capture = readLe<quint64>(record + 72);
        const quint64 uncertainty = readLe<quint64>(record + 88);
        const quint64 origin = readLe<quint64>(record + 96);
        const double x = readLe<double>(record + 104);
        const double y = readLe<double>(record + 112);
        const double z = readLe<double>(record + 120);
        const double w = readLe<double>(record + 128);
        const quint32 valid = readLe<quint32>(record + 144);
        const double norm = x * x + y * y + z * z + w * w;
        QString refused;
        if (valid != 1) {
            refused = QStringLiteral("the phone says its orientation is not valid (%1)").arg(reasonName(reason));
        } else if (capture <= m_lastCapture) {
            refused = QStringLiteral("a pose not newer than the last one");
        } else if (const auto judged = PoseRule::judge(capture, uncertainty, now); judged.verdict == PoseRule::Verdict::Uncertain) {
            refused = QStringLiteral("a pose whose time is uncertain by %1 ms")
                          .arg(QString::fromStdString(PoseRule::msAbove(uncertainty, PoseRule::MaxUncertaintyNs)));
        } else if (judged.verdict == PoseRule::Verdict::FromTheFuture) {
            const int decimals = PoseRule::decimalsAbove(judged.aheadNs, uncertainty);
            refused = QStringLiteral("a pose from the future (%1 ms ahead, uncertain by %2 ms)")
                          .arg(QString::fromStdString(PoseRule::msCut(judged.aheadNs, decimals)), QString::fromStdString(PoseRule::msCut(uncertainty, decimals)));
        } else if (judged.verdict == PoseRule::Verdict::TooOld) {
            refused = QStringLiteral("a pose %1 ms old").arg(QString::fromStdString(PoseRule::msAbove(judged.ageNs, MaxAgeNs)));
        } else if (!std::isfinite(norm) || std::abs(norm - 1.0) > NormTolerance) {
            refused = QStringLiteral("an orientation that is not a unit quaternion");
        }
        if (!refused.isEmpty()) {
            setState(false, QStringLiteral("%1; the head holds its last orientation").arg(refused));
            continue;
        }
        m_lastCapture = capture;
        m_lastArrival = now;
        m_lastValidArrival = now;
        if (origin != m_origin) {
            m_origin = origin;
            Q_EMIT originChanged();
        }
        m_orientation = QQuaternion(float(w), float(x), float(y), float(z));
        m_phoneNotTracking = false;
        posesReturned(now);
        setState(true, QStringLiteral("tracking"));
        Q_EMIT orientationChanged();
    }
}

void HeadPose::checkStale()
{
    const quint64 now = bootNs();
    if (m_tracking && now - m_lastValidArrival > MaxAgeNs) {
        setState(false, QStringLiteral("no pose for more than 100 ms; the head holds its last orientation"));
    }
    if (m_holdUntil && now >= m_holdUntil) {
        endHold();
    }
    if (m_registered && !m_tracking) {
        const quint64 since = std::max(m_lastValidArrival, m_registeredAt);
        const quint64 stopped = now - since;
        if (stopped > quint64(m_stopAfterMs) * 1'000'000ull) {
            m_inStop = true;
            if (!m_stopKept) {
                keepStop();
            } else if (!m_stopToldAt && !m_stopJudged && stopped > (quint64(m_stopAfterMs) + ToldAfterMs) * 1'000'000ull) {
                tellStop(since);
            }
        }
    }
}

void HeadPose::watchRendering(QQuickItem *item)
{
    if (!item || !item->window()) {
        return;
    }
    connect(item->window(), &QQuickWindow::afterRendering, this, [this]() {
        if (m_lastCapture && m_lastCapture != m_renderedCapture) {
            m_renderedCapture = m_lastCapture;
            m_renderedArrival = m_lastArrival;
            m_renderedAt = bootNs();
            m_presentPending = true;
        }
    }, Qt::DirectConnection);
}

void HeadPose::watchOutput(KWin::LogicalOutput *output)
{
    if (!output || !output->backendOutput()) {
        return;
    }
    connect(output->backendOutput()->renderLoop(), &KWin::RenderLoop::framePresented, this, [this]() {
        if (!m_presentPending) {
            return;
        }
        m_presentPending = false;
        const quint64 now = bootNs();
        qCInfo(VRHOME_POSE, "pose-to-picture ms: capture-to-arrival %.3f arrival-to-drawn %.3f drawn-to-presented %.3f total %.3f",
               (m_renderedArrival - m_renderedCapture) / 1e6, (m_renderedAt - m_renderedArrival) / 1e6,
               (now - m_renderedAt) / 1e6, (now - m_renderedCapture) / 1e6);
    });
}
