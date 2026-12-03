// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "openrgblights.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KSharedConfig>

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QtEndian>

#include <unistd.h>

using namespace OpenRgb;

namespace
{
constexpr int TickMs = 3000;
constexpr int StartGraceMs = 60000; // OpenRGB detects its devices before its server answers
const QString ClientName = QStringLiteral("Plasma lights entry");

KConfigGroup settings()
{
    return KSharedConfig::openConfig(QStringLiteral("sparkystereolightsrc"))->group(QStringLiteral("OpenRGB"));
}
}

OpenRgbLights::OpenRgbLights(QObject *parent)
    : QObject(parent)
{
    m_lastProfile = settings().readEntry("LastProfile", QString());
    m_tick.setInterval(TickMs);
    connect(&m_tick, &QTimer::timeout, this, &OpenRgbLights::tick);
    m_versionWait.setSingleShot(true);
    m_versionWait.setInterval(2000);
    connect(&m_versionWait, &QTimer::timeout, this, [this] {
        // A server of protocol 0 never answers the version request (OpenRGBSDK.md, NET_PACKET_ID_REQUEST_PROTOCOL_VERSION)
        m_protocol = 0;
        m_handshakeDone = true;
        requestControllers();
    });
    connect(&m_socket, &QTcpSocket::connected, this, [this] {
        m_refused = false;
        m_buffer.clear();
        send(0, RequestProtocolVersion, u32(ClientProtocolVersion));
        m_versionWait.start();
        Q_EMIT changed();
    });
    connect(&m_socket, &QTcpSocket::readyRead, this, &OpenRgbLights::onReadyRead);
    connect(&m_socket, &QTcpSocket::errorOccurred, this, [this](QAbstractSocket::SocketError) {
        m_refused = true;
        dropConnection();
    });
    connect(&m_socket, &QTcpSocket::disconnected, this, [this] {
        dropConnection();
    });
    m_tick.start();
    tick();
}

OpenRgbLights::~OpenRgbLights()
{
    m_socket.abort();
}

bool OpenRgbLights::installed() const
{
    return !m_executable.isEmpty();
}

bool OpenRgbLights::starting() const
{
    return m_startRequested > 0 && QDateTime::currentMSecsSinceEpoch() - m_startRequested < StartGraceMs && !m_handshakeDone;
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
    if (!m_running) {
        return QStringLiteral("notRunning");
    }
    if (m_refused) {
        return QStringLiteral("noServer");
    }
    return QStringLiteral("connecting");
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
    // on while any device that could be read has a LED that is not black
    for (const Controller &c : m_controllers) {
        if (c.valid && !c.allBlack()) {
            return true;
        }
    }
    return false;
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

void OpenRgbLights::tick()
{
    const QString executable = QStandardPaths::findExecutable(QStringLiteral("openrgb"));
    const bool running = openRgbRunning();
    const bool wasStarting = starting();
    if (executable != m_executable || running != m_running) {
        m_executable = executable;
        m_running = running;
        Q_EMIT changed();
    }
    if (!m_running) {
        if (m_socket.state() != QAbstractSocket::UnconnectedState) {
            m_socket.abort();
        }
        if (wasStarting != starting()) {
            Q_EMIT changed();
        }
        return;
    }
    if (m_socket.state() == QAbstractSocket::UnconnectedState) {
        m_port = readPort();
        m_socket.connectToHost(QStringLiteral("127.0.0.1"), quint16(m_port));
    }
}

bool OpenRgbLights::openRgbRunning() const
{
    // A process named openrgb of this person, read from /proc: nothing is asked of OpenRGB or of a device
    const uid_t me = getuid();
    const QStringList pids = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &pid : pids) {
        bool number = false;
        pid.toInt(&number);
        if (!number) {
            continue;
        }
        QFile comm(QStringLiteral("/proc/%1/comm").arg(pid));
        if (!comm.open(QIODevice::ReadOnly)) {
            continue;
        }
        if (comm.readAll().trimmed() == "openrgb" && QFileInfo(QStringLiteral("/proc/%1").arg(pid)).ownerId() == me) {
            return true;
        }
    }
    return false;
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
        requestControllers();
        requestProfiles();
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
    case DeviceListUpdated:
    case SignalUpdate:
        // a device added or gone, or a controller changed (from OpenRGB's own window too): read the state again
        requestControllers();
        break;
    case ProfileList:
    case ProfileListUpdated:
        m_profiles = parseProfileList(body);
        Q_EMIT changed();
        break;
    case GetActiveProfile:
    case ActiveProfileChanged:
        m_activeProfile = parseCString(body);
        if (!m_activeProfile.isEmpty()) {
            rememberProfile(m_activeProfile);
        }
        // a profile loaded from OpenRGB's own window changes the colours too
        requestControllers();
        Q_EMIT changed();
        break;
    case ProfileAboutToLoad:
        // the server waits for every client that handles profiles before it loads one (OpenRGBSDK.md)
        send(header.deviceId, Ack, ackBody(ProfileAboutToLoad, 0));
        break;
    case Ack:
        if (body.size() >= 8) {
            const quint32 acked = qFromLittleEndian<quint32>(body.constData());
            const quint32 status = qFromLittleEndian<quint32>(body.constData() + 4);
            if (status != 0 && (acked == LoadProfile || acked == UpdateLeds || acked == SetCustomMode || acked == ClearActiveProfile)) {
                setProblem(i18n("OpenRGB did not take the change (its answer: %1).", status));
            }
        }
        break;
    default:
        // server names, flags, detection progress and the like: nothing the panel shows
        break;
    }
}

void OpenRgbLights::requestControllers()
{
    if (!m_handshakeDone) {
        return;
    }
    if (m_fetching) {
        // a read already running may have started before OpenRGB applied the change (a profile's "active" notice comes
        // before its colours): read once more when it ends, so the last state shown is never a stale one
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
        if (m_refetch) {
            m_refetch = false;
            requestControllers();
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
    const bool hadData = m_handshakeDone || !m_controllers.isEmpty() || !m_profiles.isEmpty();
    m_handshakeDone = false;
    m_fetching = false;
    m_refetch = false;
    m_pendingIds.clear();
    m_incoming.clear();
    m_controllers.clear();
    m_profiles.clear();
    m_activeProfile.clear();
    if (m_socket.state() != QAbstractSocket::UnconnectedState) {
        m_socket.abort();
    }
    if (hadData || m_refused) {
        Q_EMIT changed();
    }
}

void OpenRgbLights::refresh()
{
    setProblem(QString());
    tick();
    requestControllers();
    requestProfiles();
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
    setProblem(QString());
    rememberProfile(name);
    send(0, LoadProfile, cString(name));
    QTimer::singleShot(400, this, [this] {
        requestControllers();
        requestProfiles();
    });
    Q_EMIT changed();
}

void OpenRgbLights::setLightsOn(bool on)
{
    if (!m_handshakeDone) {
        return;
    }
    setProblem(QString());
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
    // What OpenRGB's own "Lights Off" does (OpenRGBDialog::on_SetAllDevices with black): each device in its custom mode,
    // every LED black, and no profile marked active
    for (const Controller &c : std::as_const(m_controllers)) {
        if (!c.valid) {
            continue;
        }
        send(c.id, SetCustomMode);
        send(c.id, UpdateLeds, updateLedsBody(c.colors.size(), 0));
    }
    if (m_protocol >= 6) {
        send(0, ClearActiveProfile);
    }
    QTimer::singleShot(400, this, [this] {
        requestControllers();
        requestProfiles();
    });
}

void OpenRgbLights::startOpenRgb()
{
    if (!installed() || m_running) {
        return;
    }
    // minimized, with its server on this computer only (OpenRGB's default host is 127.0.0.1)
    if (QProcess::startDetached(m_executable, {QStringLiteral("--startminimized"), QStringLiteral("--server")})) {
        m_startRequested = QDateTime::currentMSecsSinceEpoch();
        setProblem(QString());
    } else {
        setProblem(i18n("OpenRGB could not be started."));
    }
    Q_EMIT changed();
}

void OpenRgbLights::openOpenRgb()
{
    if (!installed()) {
        return;
    }
    if (!m_running) {
        if (QProcess::startDetached(m_executable, {QStringLiteral("--server")})) {
            m_startRequested = QDateTime::currentMSecsSinceEpoch();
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
