// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "openrgblights.h"
#include "entrysettings.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QtEndian>

#include <cerrno>

#include <functional>

#include <sys/syscall.h>
#include <unistd.h>

using namespace OpenRgb;

Q_LOGGING_CATEGORY(LIGHTS, "sparky.stereo.lights", QtInfoMsg)

namespace
{
constexpr int RetryOpenMs = 2000; // while the person looks at the pop-up
constexpr int RetrySoonMs = 5000; // OpenRGB just started, or was just asked to start: its server is about to answer
constexpr int RetryClosedMs = 60000;
constexpr int JustStartedMs = 60000;
constexpr int StartGraceMs = 60000; // OpenRGB detects its devices before its server answers
constexpr int RestoreSettleMs = 3000; // a detection that runs announces itself within this time after the connection
constexpr int ProfileLoadMs = 5000; // the longest a profile load is waited for once OpenRGB announced it
constexpr int OwnChangeMs = 3000; // the notices of the entry's own change of the lights arrive within this time
constexpr int OffCheckMs = 1500; // the lights are read back this long after they were turned off
const QString ClientName = QStringLiteral("Plasma lights entry");

KConfigGroup settings()
{
    return KSharedConfig::openConfig(QStringLiteral("sparkystereolightsrc"))->group(QStringLiteral("OpenRGB"));
}

qint64 now()
{
    return QDateTime::currentMSecsSinceEpoch();
}

bool isOpenRgb(const QString &pid, uid_t me)
{
    QFile comm(QStringLiteral("/proc/%1/comm").arg(pid));
    return comm.open(QIODevice::ReadOnly) && comm.readAll().trimmed() == "openrgb"
        && QFileInfo(QStringLiteral("/proc/%1").arg(pid)).ownerId() == me;
}
}

// OpenRGB's own "Load Profile on Open" (its Settings, Profile Manager) read or set through its server: a short connection of its own,
// since OpenRGB changes a setting only for a "local client" (OpenRGBSDK.md, SETTINGSMANAGER_MODIFY_SETTINGS), and a local
// client is sent every line of OpenRGB's log for as long as it stays connected, which the entry's own connection must not be.
class OpenRgbSettingsWriter : public QObject
{
public:
    explicit OpenRgbSettingsWriter(QObject *parent)
        : QObject(parent)
    {
        m_timeout.setSingleShot(true);
        m_timeout.setInterval(5000);
        connect(&m_timeout, &QTimer::timeout, this, [this] {
            finish(false, NoAnswer);
        });
        connect(&m_socket, &QTcpSocket::connected, this, [this] {
            m_socket.write(packet(0, RequestProtocolVersion, u32(ClientProtocolVersion)));
        });
        connect(&m_socket, &QTcpSocket::errorOccurred, this, [this](QAbstractSocket::SocketError error) {
            if (m_busy) {
                qCWarning(LIGHTS) << "OpenRGB's settings connection:" << error << m_socket.errorString();
                finish(false, NoAnswer);
            }
        });
        connect(&m_socket, &QTcpSocket::readyRead, this, [this] {
            m_buffer += m_socket.readAll();
            Header header;
            while (readHeader(m_buffer, &header) && m_buffer.size() >= HeaderSize + qsizetype(header.size)) {
                const QByteArray body = m_buffer.mid(HeaderSize, header.size);
                m_buffer.remove(0, HeaderSize + header.size);
                handle(header, body);
            }
        });
    }

    enum Outcome { Written, Unchanged, Read, NoAnswer, OldServer, NotLocal, NotKept };
    std::function<void(Outcome)> done;

    void write(int port, bool enabled, const QString &name)
    {
        m_reading = false;
        m_enabled = enabled;
        m_name = name;
        start(port);
    }

    // what OpenRGB's Load Profile on Open says, nothing written: readEnabled() and readName() once done(Read) is called
    void read(int port)
    {
        m_reading = true;
        start(port);
    }
    bool readEnabled() const
    {
        return m_readEnabled;
    }
    // a write of this value is on its way
    bool busyWith(bool enabled, const QString &name) const
    {
        return m_busy && !m_reading && m_enabled == enabled && m_name == name;
    }
    QString readName() const
    {
        return m_readName;
    }

private:
    void start(int port)
    {
        if (m_busy) {
            m_socket.abort();
        }
        m_busy = true;
        m_written = false;
        m_buffer.clear();
        m_timeout.start();
        m_socket.connectToHost(QStringLiteral("127.0.0.1"), quint16(port));
    }

    void handle(const Header &header, const QByteArray &body)
    {
        switch (header.packetId) {
        case RequestProtocolVersion: {
            const quint32 server = body.size() >= 4 ? qFromLittleEndian<quint32>(body.constData()) : 0;
            if (server < 6) {
                finish(false, OldServer);
                return;
            }
            m_socket.write(packet(0, SetClientName, cString(QStringLiteral("Plasma lights entry (Load Profile on Open)"))));
            m_socket.write(packet(0, SetClientFlags, u32(SupportsSettingsManager | RequestLocalClient)));
            break;
        }
        case SetServerFlags: {
            const quint32 flags = body.size() >= 4 ? qFromLittleEndian<quint32>(body.constData()) : 0;
            if (!(flags & LocalClientGranted)) {
                finish(false, NotLocal);
                return;
            }
            // what OpenRGB holds first: nothing is written when it already says the same
            m_socket.write(packet(0, GetSettings, cString(QStringLiteral("ProfileManager"))));
            break;
        }
        case GetSettings: {
            const QJsonObject open = QJsonDocument::fromJson(parseCString(body).toUtf8()).object().value(QStringLiteral("open_profile")).toObject();
            if (m_reading) {
                m_readEnabled = open.value(QStringLiteral("enabled")).toBool();
                m_readName = open.value(QStringLiteral("name")).toString();
                finish(true, Read);
                return;
            }
            const bool same = open.value(QStringLiteral("enabled")).toBool() == m_enabled && (!m_enabled || open.value(QStringLiteral("name")).toString() == m_name);
            if (same) {
                finish(true, m_written ? Written : Unchanged);
            } else if (m_written) {
                // read back after the write: what OpenRGB now holds is the only proof the change was taken
                qCWarning(LIGHTS) << "OpenRGB holds" << QJsonDocument(open).toJson(QJsonDocument::Compact);
                finish(false, NotKept);
            } else {
                // only open_profile is named: OpenRGB merges it into its ProfileManager settings (SettingsManager::ModifySettings)
                QJsonObject profile{{QStringLiteral("enabled"), m_enabled}, {QStringLiteral("name"), m_name}};
                QJsonObject manager{{QStringLiteral("open_profile"), profile}};
                QJsonObject all{{QStringLiteral("ProfileManager"), manager}};
                m_socket.write(packet(0, ModifySettings, cString(QString::fromUtf8(QJsonDocument(all).toJson(QJsonDocument::Compact)))));
                m_socket.write(packet(0, SaveSettings));
                m_socket.write(packet(0, GetSettings, cString(QStringLiteral("ProfileManager"))));
                m_written = true;
            }
            break;
        }
        default:
            break;
        }
    }

    void finish(bool, Outcome outcome)
    {
        m_busy = false;
        m_timeout.stop();
        m_socket.disconnectFromHost();
        if (done) {
            done(outcome);
        }
    }

    QTcpSocket m_socket;
    QTimer m_timeout;
    QByteArray m_buffer;
    bool m_busy = false;
    bool m_written = false;
    bool m_reading = false;
    bool m_enabled = false;
    QString m_name;
    bool m_readEnabled = false;
    QString m_readName;
};

OpenRgbLights::OpenRgbLights(QObject *parent)
    : QObject(parent)
{
    m_lastProfile = settings().readEntry("LastProfile", QString());
    m_retry.setSingleShot(true);
    // the interval's own attempt: someone looks only while the pop-up is open
    connect(&m_retry, &QTimer::timeout, this, [this] {
        attempt(m_popupOpen);
    });
    m_versionWait.setSingleShot(true);
    m_versionWait.setInterval(2000);
    connect(&m_versionWait, &QTimer::timeout, this, [this] {
        // A server of protocol 0 never answers the version request (OpenRGBSDK.md, NET_PACKET_ID_REQUEST_PROTOCOL_VERSION)
        m_protocol = 0;
        m_handshakeDone = true;
        requestControllers();
    });
    m_restoreWait.setSingleShot(true);
    m_restoreWait.setInterval(RestoreSettleMs);
    connect(&m_restoreWait, &QTimer::timeout, this, &OpenRgbLights::restoreAtLogin);
    connect(&m_socket, &QTcpSocket::connected, this, [this] {
        m_refused = false;
        if (m_startEnded) {
            m_startEnded = false;
            clearProblem();
        }
        m_tried = true;
        m_buffer.clear();
        m_restorePending = true;
        m_detecting = false;
        send(0, RequestProtocolVersion, u32(ClientProtocolVersion));
        m_versionWait.start();
        Q_EMIT changed();
    });
    connect(&m_socket, &QTcpSocket::readyRead, this, &OpenRgbLights::onReadyRead);
    connect(&m_socket, &QTcpSocket::errorOccurred, this, [this](QAbstractSocket::SocketError error) {
        if (error == QAbstractSocket::RemoteHostClosedError) {
            return; // the disconnected signal follows
        }
        if (m_socket.state() != QAbstractSocket::ConnectedState && !m_handshakeDone) {
            m_socket.abort();
            refused();
        }
    });
    connect(&m_socket, &QTcpSocket::disconnected, this, [this] {
        dropConnection();
        // OpenRGB closed it: exited, or its server was stopped. One attempt tells which, a moment later (an OpenRGB that is
        // exiting is still in /proc for that moment)
        QTimer::singleShot(1000, this, [this] {
            attempt(true);
        });
    });
    // A change of the settings writes nothing to OpenRGB: its Load Profile on Open is written only to follow a change of the
    // lights made in a session (recordAct), so a person's own setting stays theirs until the lights are changed
    connect(EntrySettings::instance(), &EntrySettings::changed, this, &OpenRgbLights::changed);
    m_profileLoadingEnd.setSingleShot(true);
    m_profileLoadingEnd.setInterval(ProfileLoadMs);
    connect(&m_profileLoadingEnd, &QTimer::timeout, this, [this] {
        m_profileLoading = false;
    });
    m_offCheck.setSingleShot(true);
    m_offCheck.setInterval(OffCheckMs);
    connect(&m_offCheck, &QTimer::timeout, this, [this] {
        // read the lights back rather than trust the notices: the answer decides what is said
        m_offCheckPending = true;
        requestControllers();
    });
    m_writer = new OpenRgbSettingsWriter(this);
    m_writer->done = [this](OpenRgbSettingsWriter::Outcome outcome) {
        const bool reading = m_firstRead;
        m_firstRead = false;
        QString why;
        switch (outcome) {
        case OpenRgbSettingsWriter::Read:
            setSettingsProblem(QString());
            firstRunRead(m_writer->readEnabled(), m_writer->readName());
            return;
        case OpenRgbSettingsWriter::Written:
        case OpenRgbSettingsWriter::Unchanged:
            setSettingsProblem(QString());
            qCInfo(LIGHTS) << "OpenRGB's Load Profile on Open:" << (outcome == OpenRgbSettingsWriter::Written ? "written" : "already so");
            return;
        case OpenRgbSettingsWriter::NoAnswer:
            why = i18n("OpenRGB did not answer.");
            break;
        case OpenRgbSettingsWriter::OldServer:
            why = i18n("This OpenRGB cannot change its settings through its server.");
            break;
        case OpenRgbSettingsWriter::NotLocal:
            why = i18n("OpenRGB did not allow this entry to change its settings.");
            break;
        case OpenRgbSettingsWriter::NotKept:
            why = i18n("OpenRGB did not keep the change.");
            break;
        }
        if (reading) {
            // nothing is written to OpenRGB until this read succeeds: it is tried again at the next connection, and an act of
            // this session waits for it (m_writeAfterRead)
            qCWarning(LIGHTS) << "OpenRGB's Load Profile on Open could not be read:" << outcome;
            setSettingsProblem(i18n("The lights at login could not be read from OpenRGB: %1", why));
            return;
        }
        qCWarning(LIGHTS) << "OpenRGB's Load Profile on Open could not be set:" << outcome;
        setSettingsProblem(i18n("The lights at login could not be set in OpenRGB: %1", why));
    };
    // a tray item that registers may be OpenRGB's own icon at its start: one attempt then, instead of waiting for the interval
    QDBusConnection::sessionBus().connect(QStringLiteral("org.kde.StatusNotifierWatcher"),
                                          QStringLiteral("/StatusNotifierWatcher"),
                                          QStringLiteral("org.kde.StatusNotifierWatcher"),
                                          QStringLiteral("StatusNotifierItemRegistered"),
                                          this,
                                          SLOT(poke()));
}

OpenRgbLights::~OpenRgbLights()
{
    m_socket.abort();
    unwatchPid();
}

bool OpenRgbLights::active() const
{
    return m_active;
}

void OpenRgbLights::setActive(bool active)
{
    if (active == m_active) {
        return;
    }
    m_active = active;
    if (m_active) {
        m_executable = QStandardPaths::findExecutable(QStringLiteral("openrgb"));
        attempt();
    } else {
        m_retry.stop();
        m_socket.abort();
        dropConnection();
        m_tried = false;
    }
    Q_EMIT changed();
}

bool OpenRgbLights::popupOpen() const
{
    return m_popupOpen;
}

void OpenRgbLights::setPopupOpen(bool open)
{
    if (open == m_popupOpen) {
        return;
    }
    m_popupOpen = open;
    if (m_popupOpen) {
        // a problem is the answer to an act and goes when the pop-up opens again, except a start that failed: the pop-up may
        // have been closed meanwhile (OpenRGB's own window takes the focus), so that stays until the next start or an answer
        if (!m_startEnded) {
            clearProblem();
        }
        attempt();
    } else if (m_retry.isActive()) {
        scheduleRetry();
    }
    Q_EMIT changed();
}

bool OpenRgbLights::installed() const
{
    return !m_executable.isEmpty();
}

bool OpenRgbLights::starting() const
{
    return m_startRequested > 0 && now() - m_startRequested < StartGraceMs && !m_handshakeDone;
}

QString OpenRgbLights::state() const
{
    if (!installed()) {
        return QStringLiteral("absent");
    }
    if (m_handshakeDone) {
        return QStringLiteral("ready");
    }
    if (starting()) {
        return QStringLiteral("starting");
    }
    if (!m_tried) {
        return QStringLiteral("connecting");
    }
    if (!m_running) {
        return QStringLiteral("notRunning");
    }
    if (!EntrySettings::instance()->serverAtLogin()) {
        return QStringLiteral("serverOff");
    }
    return QStringLiteral("noServer");
}

int OpenRgbLights::deviceCount() const
{
    return m_controllers.size();
}

QStringList OpenRgbLights::deviceNames() const
{
    QStringList names;
    for (const Controller &c : m_controllers) {
        names.append(c.name);
    }
    return names;
}

QStringList OpenRgbLights::profiles() const
{
    return m_profiles;
}

QString OpenRgbLights::activeProfile() const
{
    return m_activeProfile;
}

QString OpenRgbLights::lastProfile() const
{
    return m_lastProfile;
}

bool OpenRgbLights::lightsOn() const
{
    // on while any device shows light, as a person sees it: an effect is lit whatever its per-LED colours say
    for (const Controller &c : m_controllers) {
        if (c.light() == Light::Lit) {
            return true;
        }
    }
    return false;
}

bool OpenRgbLights::allDark() const
{
    // every device read whole and dark: a device that cannot be told keeps the state unknown
    for (const Controller &c : m_controllers) {
        if (c.light() != Light::Dark) {
            return false;
        }
    }
    return !m_controllers.isEmpty();
}

bool OpenRgbLights::lightsOffState() const
{
    // what OpenRGB's own Lights Off leaves (OpenRGBDialog::on_SetAllDevices with black, OpenRGBDevicePage::SetCustomMode):
    // every device that has a custom mode in it and black; a device without one is left as it was
    bool any = false;
    for (const Controller &c : m_controllers) {
        if (!c.valid) {
            return false;
        }
        const int custom = c.customMode();
        if (custom < 0) {
            continue;
        }
        if (c.activeMode != custom || c.light() != Light::Dark) {
            return false;
        }
        any = true;
    }
    return any;
}

bool OpenRgbLights::canTurnOn() const
{
    return !m_lastProfile.isEmpty() && m_profiles.contains(m_lastProfile);
}

QString OpenRgbLights::problem() const
{
    return m_problem;
}

int OpenRgbLights::port() const
{
    return m_port;
}

void OpenRgbLights::poke()
{
    // the pointer on the entry, its pop-up opened, a tray item registered: if OpenRGB is out of reach, try now
    if (m_active && installed() && !m_handshakeDone && m_socket.state() == QAbstractSocket::UnconnectedState) {
        attempt();
    }
}

void OpenRgbLights::attempt(bool looked)
{
    if (!m_active || !installed() || m_socket.state() != QAbstractSocket::UnconnectedState) {
        return;
    }
    m_retry.stop();
    m_attemptLooked = looked;
    if (looked) {
        m_port = readPort(); // the interval's own attempts reuse it: a port changed in OpenRGB is read at the next look
    }
    m_socket.connectToHost(QStringLiteral("127.0.0.1"), quint16(m_port));
}

void OpenRgbLights::scheduleRetry()
{
    if (!m_active || m_handshakeDone) {
        return;
    }
    int interval = RetryClosedMs;
    if (m_popupOpen) {
        interval = RetryOpenMs;
    } else if (starting() || (m_running && now() - m_pidSeen < JustStartedMs)) {
        interval = RetrySoonMs;
    }
    m_retry.start(interval);
}

void OpenRgbLights::refused()
{
    const QString before = state();
    m_tried = true;
    m_refused = true;
    // Refused while nobody looks and nothing happened: what is known stands. An OpenRGB found earlier is watched (its end
    // wakes the entry), and a new one shows its own icon by the clock, which is an event (poke). So /proc is never read on
    // the interval alone, however long OpenRGB stays away (a computer with no lights runs none all session).
    m_running = m_attemptLooked ? openRgbRunning() : m_pid > 0;
    if (state() != before) {
        Q_EMIT changed();
    }
    scheduleRetry();
}

bool OpenRgbLights::openRgbRunning()
{
    // A process named openrgb of this person, read from /proc only after a refused connection: the one known already is
    // checked first, every process only when there is none. Nothing is asked of OpenRGB or of a device.
    const uid_t me = getuid();
    if (m_pid > 0 && isOpenRgb(QString::number(m_pid), me)) {
        return true;
    }
    m_pid = 0;
    unwatchPid();
    const QStringList pids = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &pid : pids) {
        bool number = false;
        const qint64 value = pid.toLongLong(&number);
        if (number && isOpenRgb(pid, me)) {
            m_pid = value;
            m_pidSeen = now();
            watchPid();
            return true;
        }
    }
    return false;
}

void OpenRgbLights::watchPid()
{
    // the kernel makes a pidfd readable when its process ends (pidfd_open(2), Linux 5.3): nothing is read while OpenRGB runs.
    // The system call itself: glibc's <sys/pidfd.h> declares its wrapper without C linkage for C++ (measured: the link fails)
    unwatchPid();
    const int fd = int(syscall(SYS_pidfd_open, pid_t(m_pid), 0U));
    if (fd < 0) {
        qCWarning(LIGHTS) << "OpenRGB's process" << m_pid << "cannot be watched:" << qt_error_string(errno)
                          << "- its end is seen at the next look at the entry";
        return;
    }
    m_pidFd = fd;
    m_pidNotifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    connect(m_pidNotifier, &QSocketNotifier::activated, this, [this] {
        const QString before = state();
        if (starting()) {
            // the OpenRGB this entry started ended before its server answered: said, not left as "Starting OpenRGB…"
            qCWarning(LIGHTS) << "OpenRGB ended" << (now() - m_startRequested) << "ms after the entry started it";
            m_startRequested = 0;
            m_startEnded = true;
            setProblem(i18n("OpenRGB ended right after it started."));
        }
        unwatchPid();
        m_pid = 0;
        m_running = false;
        if (state() != before) {
            Q_EMIT changed();
        }
    });
}

void OpenRgbLights::unwatchPid()
{
    if (m_pidNotifier) {
        m_pidNotifier->setEnabled(false);
        m_pidNotifier->deleteLater();
        m_pidNotifier = nullptr;
    }
    if (m_pidFd >= 0) {
        ::close(m_pidFd);
        m_pidFd = -1;
    }
}

int OpenRgbLights::readPort() const
{
    // OpenRGB keeps its server's port in its own settings ("Server", "default_port"); 6742 is its default (NetworkProtocol.h)
    const QString path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/OpenRGB/OpenRGB.json");
    QFile file(path);
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonObject server = QJsonDocument::fromJson(file.readAll()).object().value(QStringLiteral("Server")).toObject();
        const int port = server.value(QStringLiteral("default_port")).toInt(0);
        if (port > 0 && port < 65536) {
            return port;
        }
    }
    return 6742;
}

void OpenRgbLights::send(quint32 deviceId, quint32 packetId, const QByteArray &body)
{
    if (m_socket.state() == QAbstractSocket::ConnectedState) {
        m_socket.write(packet(deviceId, packetId, body));
    }
}

void OpenRgbLights::onReadyRead()
{
    m_buffer += m_socket.readAll();
    while (m_buffer.size() >= HeaderSize) {
        Header header;
        // OpenRGB's largest packet is a controller with its zones and LEDs, far below this; a size above it is not OpenRGB
        constexpr quint32 MaxPacket = 16 * 1024 * 1024;
        if (!readHeader(m_buffer, &header) || header.size > MaxPacket) {
            // not OpenRGB's protocol on that port: say so and stop, never guess
            setProblem(i18n("Something other than OpenRGB answers on port %1.", m_port));
            m_socket.abort();
            return;
        }
        if (m_buffer.size() < HeaderSize + qsizetype(header.size)) {
            return;
        }
        const QByteArray body = m_buffer.mid(HeaderSize, header.size);
        m_buffer.remove(0, HeaderSize + header.size);
        handle(header, body);
    }
}

void OpenRgbLights::handle(const Header &header, const QByteArray &body)
{
    switch (header.packetId) {
    case RequestProtocolVersion: {
        m_versionWait.stop();
        const quint32 server = body.size() >= 4 ? qFromLittleEndian<quint32>(body.constData()) : 0;
        m_protocol = qMin(server, ClientProtocolVersion);
        send(0, SetClientName, cString(ClientName));
        if (m_protocol >= 6) {
            send(0, SetClientFlags, u32(SupportsRgbController | SupportsProfileManager));
        }
        m_handshakeDone = true;
        m_startRequested = 0;
        m_retry.stop();
        requestControllers();
        requestProfiles();
        firstRun();
        Q_EMIT changed();
        break;
    }
    case RequestControllerCount: {
        m_pendingIds = parseControllerIds(body, m_protocol, nullptr);
        m_incoming.clear();
        requestNextController();
        break;
    }
    case RequestControllerData: {
        Controller c = parseController(body, m_protocol);
        c.id = header.deviceId;
        m_incoming.append(c);
        requestNextController();
        break;
    }
    case SignalUpdate:
        signalUpdate(header.deviceId, body);
        break;
    case DeviceListUpdated:
        // a device added or gone (also while OpenRGB detects its devices): read the list again
        requestControllers();
        break;
    case DetectionStarted:
    case DetectionProgressChanged:
        m_detecting = true;
        m_restoreWait.stop();
        break;
    case DetectionComplete:
        m_detecting = false;
        requestControllers();
        if (m_restorePending) {
            m_restoreWait.start();
        }
        break;
    case ProfileList:
    case ProfileListUpdated:
        m_profiles = parseProfileList(body);
        Q_EMIT changed();
        break;
    case GetActiveProfile:
    case ActiveProfileChanged:
        // the colours of a profile, also one loaded from OpenRGB's own window, come as controller notices (protocol 6)
        m_activeProfile = parseCString(body);
        if (!m_activeProfile.isEmpty()) {
            rememberProfile(m_activeProfile);
        }
        if (header.packetId == ActiveProfileChanged) {
            m_profileLoading = false;
            m_profileLoadingEnd.stop();
            // A profile loaded in the session, from the entry, OpenRGB's window or another client, is an act; the answer to the
            // entry's own question, and a profile OpenRGB loads at its start before the lights at login are settled, are readings.
            // An empty name is OpenRGB clearing the active profile (its Lights Off starts so): what follows decides.
            if (!m_activeProfile.isEmpty() && !m_restorePending && !m_detecting) {
                recordAct(true, m_activeProfile, "a profile was loaded");
            }
        }
        Q_EMIT changed();
        break;
    case ProfileAboutToLoad:
        // the server waits for every client that handles profiles before it loads one (OpenRGBSDK.md); the colours that come
        // until the profile is announced are the profile's, not anyone's act of their own
        m_profileLoading = true;
        m_profileLoadingEnd.start();
        send(header.deviceId, Ack, ackBody(ProfileAboutToLoad, 0));
        break;
    case ProfileLoaded:
        m_profileLoading = false;
        m_profileLoadingEnd.stop();
        observe();
        break;
    case Ack:
        if (body.size() >= 8) {
            const quint32 acked = qFromLittleEndian<quint32>(body.constData());
            const quint32 status = qFromLittleEndian<quint32>(body.constData() + 4);
            if (status != 0 && (acked == LoadProfile || acked == UpdateLeds || acked == SetCustomMode || acked == UpdateMode || acked == ClearActiveProfile)) {
                setProblem(i18n("OpenRGB did not take the change (its answer: %1).", status));
            }
        }
        break;
    default:
        // server names, flags and the like: nothing the panel shows
        break;
    }
}

void OpenRgbLights::signalUpdate(quint32 deviceId, const QByteArray &body)
{
    // OpenRGB sends this to every protocol 6 client at each UpdateLEDs of a device: many times a second while an effect runs.
    // What changed is in the notice itself, so nothing is asked back, and the panel is told only when what it shows changes.
    qsizetype index = -1;
    for (qsizetype i = 0; i < m_controllers.size(); ++i) {
        if (m_controllers.at(i).id == deviceId) {
            index = i;
            break;
        }
    }
    if (index < 0) {
        return; // a device not read yet: the device list notice that announced it brings it
    }
    quint32 reason = 0;
    QList<quint32> colors;
    Controller controller;
    if (!parseSignalUpdate(body, m_protocol, &reason, &colors, &controller)) {
        requestControllers();
        return;
    }
    if (reason == UpdateReasonLeds) {
        m_controllers[index].colors = colors;
    } else {
        controller.id = deviceId;
        m_controllers[index] = controller;
    }
    shown();
    observe();
}

void OpenRgbLights::requestControllers()
{
    if (!m_handshakeDone) {
        return;
    }
    if (m_fetching) {
        // a read already running may have started before OpenRGB applied the change: read once more when it ends, so the
        // last state shown is never a stale one
        m_refetch = true;
        return;
    }
    m_fetching = true;
    send(0, RequestControllerCount);
}

void OpenRgbLights::requestNextController()
{
    if (m_pendingIds.isEmpty()) {
        m_controllers = m_incoming;
        m_incoming.clear();
        m_fetching = false;
        Q_EMIT changed();
        shown();
        observe();
        if (m_offCheckPending && !m_refetch) {
            checkOff();
        }
        if (m_refetch) {
            m_refetch = false;
            requestControllers();
        } else if (m_restorePending && !m_detecting && !m_restoreWait.isActive()) {
            m_restoreWait.start();
        }
        return;
    }
    const quint32 id = m_pendingIds.takeFirst();
    send(id, RequestControllerData, m_protocol >= 1 ? u32(m_protocol) : QByteArray());
}

void OpenRgbLights::requestProfiles()
{
    if (m_protocol >= 2) {
        send(0, ProfileList);
    }
    if (m_protocol >= 6) {
        send(0, GetActiveProfile);
    }
}

void OpenRgbLights::dropConnection()
{
    m_versionWait.stop();
    m_restoreWait.stop();
    const bool hadData = m_handshakeDone || !m_controllers.isEmpty() || !m_profiles.isEmpty();
    m_handshakeDone = false;
    m_fetching = false;
    m_refetch = false;
    m_restorePending = false;
    m_profileLoading = false;
    m_profileLoadingEnd.stop();
    m_offCheck.stop();
    m_offCheckPending = false;
    m_baseValid = false;
    m_pendingIds.clear();
    m_incoming.clear();
    m_controllers.clear();
    m_profiles.clear();
    m_activeProfile.clear();
    m_shownNames.clear();
    m_shownLightsOn = false;
    if (m_socket.state() != QAbstractSocket::UnconnectedState) {
        m_socket.abort();
    }
    if (hadData) {
        Q_EMIT changed();
    }
}

void OpenRgbLights::shown()
{
    const bool on = lightsOn();
    const QStringList names = deviceNames();
    if (on == m_shownLightsOn && names == m_shownNames) {
        return;
    }
    m_shownLightsOn = on;
    m_shownNames = names;
    Q_EMIT changed();
}

void OpenRgbLights::observe()
{
    // What OpenRGB's own window (or another client) does to the lights, read from its notices (protocol 6): "on" when lights
    // that were all dark light up with no profile behind them, "off" for OpenRGB's own Lights Off. Only a change seen on this
    // connection counts: the first reading, a detection, the colours of a profile on its way and the entry's own changes are
    // never someone's act, and a device that cannot be told keeps everything as it was.
    if (!m_handshakeDone || m_controllers.isEmpty()) {
        m_baseValid = false;
        return;
    }
    QList<quint32> ids;
    for (const Controller &c : std::as_const(m_controllers)) {
        ids.append(c.id);
    }
    const bool off = lightsOffState();
    const bool dark = allDark();
    const bool quiet = m_protocol >= 6 && !m_restorePending && !m_detecting && !m_profileLoading && now() >= m_ownChangeUntil;
    if (quiet && m_baseValid && ids == m_baseIds && m_activeProfile.isEmpty()) {
        if (off && !m_baseOff) {
            recordAct(false, QString(), "OpenRGB's Lights Off");
        } else if (m_baseDark && lightsOn()) {
            recordAct(true, QString(), "the lights were turned on in OpenRGB");
        }
    }
    m_baseIds = ids;
    m_baseOff = off;
    m_baseDark = dark;
    m_baseValid = true;
}

void OpenRgbLights::recordAct(bool on, const QString &profile, const char *what)
{
    // The lights at login follow the last act of the session: a profile loaded, the lights turned off, the lights turned on.
    // Kept under keys of their own: 0.2.0's LastState was read from colours and is never used.
    KConfigGroup group = settings();
    const QString act = on ? QStringLiteral("on") : QStringLiteral("off");
    if (group.readEntry("LastAct", QString()) != act || group.readEntry("LastActProfile", QString()) != profile) {
        group.writeEntry("LastAct", act);
        group.writeEntry("LastActProfile", profile);
        group.sync();
    }
    qCInfo(LIGHTS) << "the lights:" << act << profile << "(" << what << ")";
    followAct(on, profile);
}

void OpenRgbLights::followAct(bool on, const QString &profile)
{
    // "As they were when the session ended": OpenRGB's own Load Profile on Open follows the act, on with the profile loaded,
    // off when the lights were turned off. Lights turned on without a profile give OpenRGB nothing to load at its start, so
    // nothing is written for them. OpenRGB changes a setting only through protocol 6 (OpenRGB 1.0).
    if (EntrySettings::instance()->lightsAtLogin() != QLatin1String("restore") || m_protocol < 6 || (on && profile.isEmpty())) {
        return;
    }
    if (m_firstRead || !settings().readEntry("FirstRunRead", false)) {
        // the person's own setting is not known yet: the first run's read is on its way, or it failed and is tried again at
        // the next connection. Nothing is written until it is known; then an act of this session is followed (the read may
        // also hand the setting to OpenRGB). An act of an earlier session is never followed: that would be a write before
        // any act of this one
        m_writeAfterRead = true;
        return;
    }
    // OpenRGB announces one profile load more than once (ProfileManager::SetActiveProfile sends the notice itself and again
    // through SignalProfileManagerUpdate): the same value already on its way is not started again
    if (m_writer->busyWith(on, on ? profile : QString())) {
        return;
    }
    m_writer->write(m_port, on, on ? profile : QString());
}

void OpenRgbLights::firstRun()
{
    // The first time the entry meets OpenRGB: a person who had already set OpenRGB's own Load Profile on Open keeps it, and
    // the entry starts on "As OpenRGB's own setting says". Read only, through OpenRGB's server; nothing is written to OpenRGB
    // until it is known. Not a first run: the person chose on the settings page, or 0.2.0 ran (its RestoredFor or LastState in
    // an account without FirstRunRead). This version writes FirstRunRead, false until the read succeeds, before its own
    // RestoredFor: a read that got no answer, or an OpenRGB older than 1.0, is read again at the next connection.
    KConfigGroup group = settings();
    if (group.readEntry("FirstRunRead", false)) {
        return;
    }
    const bool met = group.hasKey("FirstRunRead");
    if (EntrySettings::instance()->lightsAtLoginChosen() || (!met && (group.hasKey("RestoredFor") || group.hasKey("LastState")))) {
        group.writeEntry("FirstRunRead", true);
        group.sync();
        followPendingAct();
        return;
    }
    if (!met) {
        group.writeEntry("FirstRunRead", false);
        group.sync();
    }
    if (m_protocol < 6 || m_firstRead) {
        return; // an OpenRGB older than 1.0 has no settings to read; the entry writes nothing to it either
    }
    m_firstRead = true;
    m_writer->read(m_port);
}

void OpenRgbLights::firstRunRead(bool enabled, const QString &name)
{
    KConfigGroup group = settings();
    group.writeEntry("FirstRunRead", true);
    group.sync();
    if (enabled) {
        qCInfo(LIGHTS) << "OpenRGB's Load Profile on Open was on before the entry's first run (" << name << "): the lights at login stay OpenRGB's";
        EntrySettings::instance()->setLightsAtLogin(QStringLiteral("openrgb"));
    }
    followPendingAct();
}

void OpenRgbLights::followPendingAct()
{
    // an act of this session that waited for the person's own setting to be known
    if (!m_writeAfterRead) {
        return;
    }
    m_writeAfterRead = false;
    const KConfigGroup group = settings();
    followAct(group.readEntry("LastAct", QString()) == QLatin1String("on"), group.readEntry("LastActProfile", QString()));
}

QString OpenRgbLights::openRgbInstance()
{
    // this start of OpenRGB: its process and the time it started (/proc/PID/stat, field 22), on this boot
    if (!openRgbRunning()) {
        return {};
    }
    QFile stat(QStringLiteral("/proc/%1/stat").arg(m_pid));
    QFile boot(QStringLiteral("/proc/sys/kernel/random/boot_id"));
    if (!stat.open(QIODevice::ReadOnly) || !boot.open(QIODevice::ReadOnly)) {
        return {};
    }
    const QByteArray line = stat.readAll();
    const QList<QByteArray> fields = line.mid(line.lastIndexOf(')') + 2).split(' ');
    // fields after the name start at field 3 (state), so field 22 (starttime) is at index 19
    return fields.size() > 19 ? QString::fromLatin1(boot.readAll().trimmed() + ':' + QByteArray::number(m_pid) + ':' + fields.at(19)) : QString();
}

void OpenRgbLights::restoreAtLogin()
{
    if (!m_restorePending || m_detecting || !m_handshakeDone || m_controllers.isEmpty()) {
        return;
    }
    m_restorePending = false;
    // once per start of OpenRGB, as its own Load Profile on Open: a panel restarted in the session puts nothing back
    const QString instance = openRgbInstance();
    KConfigGroup group = settings();
    const bool already = !instance.isEmpty() && group.readEntry("RestoredFor", QString()) == instance;
    if (!instance.isEmpty() && !already) {
        group.writeEntry("RestoredFor", instance);
        group.sync();
    }
    if (!already && !instance.isEmpty() && EntrySettings::instance()->lightsAtLogin() == QLatin1String("restore")) {
        // On with a profile comes back through OpenRGB's own Load Profile on Open (written at the act); off is not a profile,
        // so it is put back here, once per start of OpenRGB, only when the last act of a session turned the lights off and
        // nothing has been loaded since. Never from what the lights show: a reading is not an act.
        if (group.readEntry("LastAct", QString()) == QLatin1String("off") && m_activeProfile.isEmpty()) {
            qCInfo(LIGHTS) << "the lights were turned off in an earlier session: turning them off";
            turnOff(); // putting back, not an act: nothing is recorded or written
        }
    }
    observe(); // the lights as they are now are the reading later changes are told from
}

void OpenRgbLights::rememberProfile(const QString &name)
{
    if (name == m_lastProfile) {
        return;
    }
    m_lastProfile = name;
    KConfigGroup group = settings();
    group.writeEntry("LastProfile", name);
    group.sync();
}

void OpenRgbLights::clearProblem()
{
    // the answer to an act goes; a problem with OpenRGB's own settings stands until a later read or write of them succeeds,
    // since it comes at login or after an act made in OpenRGB's window, often with the pop-up closed
    setProblem(m_settingsProblem);
}

void OpenRgbLights::setSettingsProblem(const QString &text)
{
    const bool shown = m_problem == m_settingsProblem;
    m_settingsProblem = text;
    if (shown || !text.isEmpty()) {
        setProblem(text);
    }
}

void OpenRgbLights::setProblem(const QString &text)
{
    if (text != m_problem) {
        m_problem = text;
        Q_EMIT changed();
    }
}

void OpenRgbLights::loadProfile(const QString &name)
{
    if (!m_handshakeDone || m_protocol < 2 || name.isEmpty()) {
        return;
    }
    clearProblem();
    rememberProfile(name);
    m_restorePending = false;
    send(0, LoadProfile, cString(name));
    if (m_protocol < 6) {
        // an older server sends no notices (the act is recorded from ActiveProfileChanged on protocol 6): the choice is the
        // act, and what it did is read back
        recordAct(true, name, "a profile was chosen in the entry");
        QTimer::singleShot(400, this, [this] {
            requestControllers();
            requestProfiles();
        });
    }
    Q_EMIT changed();
}

void OpenRgbLights::setLightsOn(bool on)
{
    if (!m_handshakeDone) {
        return;
    }
    clearProblem();
    if (on) {
        if (canTurnOn()) {
            loadProfile(m_lastProfile);
        } else {
            setProblem(i18n("Choose a profile to turn the lights on."));
        }
        return;
    }
    if (!m_activeProfile.isEmpty()) {
        rememberProfile(m_activeProfile);
    }
    m_restorePending = false;
    turnOff();
    recordAct(false, QString(), "the entry's switch");
}

void OpenRgbLights::turnOff()
{
    // What OpenRGB's own "Lights Off" does (OpenRGBDialog::on_SetAllDevices with black, OpenRGBDevicePage::SetCustomMode):
    // each device in its custom mode, black, and no profile marked active. A custom mode with colours of its own (Static on
    // many coolers) is sent back black with every other field as the device has it, which is the only form the server takes
    // (RGBController::SetModeValuesFromMode). A device with no custom mode goes to its own off mode, as "off" is what a
    // person sees; one with neither stays as it is, and the read-back says so.
    m_ownChangeUntil = now() + OwnChangeMs;
    for (const Controller &c : std::as_const(m_controllers)) {
        if (!c.valid) {
            continue;
        }
        if (const int custom = c.customMode(); custom >= 0) {
            Mode mode = c.modes.at(custom);
            if (mode.colorMode == ColorModePerLed) {
                send(c.id, SetCustomMode);
                send(c.id, UpdateLeds, updateLedsBody(c.colors.size(), 0));
            } else {
                for (quint32 &color : mode.colors) {
                    color = 0;
                }
                send(c.id, UpdateMode, updateModeBody(custom, mode, m_protocol));
            }
        } else if (const int off = c.offMode(); off >= 0) {
            send(c.id, UpdateMode, updateModeBody(off, c.modes.at(off), m_protocol));
        }
    }
    if (m_protocol >= 6) {
        send(0, ClearActiveProfile);
    } else {
        QTimer::singleShot(400, this, [this] {
            requestControllers();
            requestProfiles();
        });
    }
    m_offCheck.start();
}

void OpenRgbLights::checkOff()
{
    // the lights read back after they were turned off: any device still lit is named, never left looking off
    m_offCheckPending = false;
    QStringList lit;
    for (const Controller &c : std::as_const(m_controllers)) {
        if (c.light() == Light::Lit) {
            lit.append(c.name);
        }
    }
    if (!lit.isEmpty()) {
        qCWarning(LIGHTS) << "still lit after turning off:" << lit;
        setProblem(i18n("OpenRGB could not turn off: %1", lit.join(QStringLiteral(", "))));
    }
}

QStringList OpenRgbLights::serverArguments(bool minimized) const
{
    // the server as the person set it (Lights settings: OpenRGB's SDK server at login); OpenRGB binds it to 127.0.0.1
    QStringList arguments;
    if (minimized) {
        arguments << QStringLiteral("--startminimized");
    }
    if (EntrySettings::instance()->serverAtLogin()) {
        arguments << QStringLiteral("--server");
    }
    return arguments;
}

void OpenRgbLights::startOpenRgb()
{
    if (!installed() || m_running) {
        return;
    }
    if (startWatched(serverArguments(true))) {
        clearProblem();
        scheduleRetry();
    } else {
        setProblem(i18n("OpenRGB could not be started."));
    }
    Q_EMIT changed();
}

bool OpenRgbLights::startWatched(const QStringList &arguments)
{
    // the pid QProcess gives is OpenRGB's own (it forks twice), so its end is seen through a pidfd as for an OpenRGB found
    qint64 pid = 0;
    if (!QProcess::startDetached(m_executable, arguments, QString(), &pid)) {
        return false;
    }
    m_startRequested = now();
    if (m_startEnded) {
        m_startEnded = false;
        clearProblem();
    }
    if (pid > 0) {
        m_pid = pid;
        m_pidSeen = m_startRequested;
        m_running = true;
        watchPid();
    }
    return true;
}

void OpenRgbLights::switchServerOn()
{
    // the lasting switch; a running OpenRGB starts its server only from its own SDK Server tab, which the pop-up names
    EntrySettings::instance()->setServerAtLogin(true);
}

void OpenRgbLights::openOpenRgb()
{
    if (!installed()) {
        return;
    }
    if (!m_running && !m_handshakeDone) {
        if (startWatched(serverArguments(false))) {
            scheduleRetry();
        } else {
            setProblem(i18n("OpenRGB could not be started."));
        }
        Q_EMIT changed();
        return;
    }
    // A second OpenRGB, started without --server, connects to a local server that answers and then detects no device of its own
    // (ResourceManager::Initialize: "Local OpenRGB server connected, running in client mode", detection_enabled = false). Without
    // an answering server it would detect the devices itself, a second owner: so it is started only while the server answers.
    if (!m_handshakeDone) {
        setProblem(i18n("OpenRGB is running without its SDK server. Open it from its own icon by the clock."));
        return;
    }
    if (!QProcess::startDetached(m_executable, {})) {
        setProblem(i18n("OpenRGB could not be started."));
    }
}
