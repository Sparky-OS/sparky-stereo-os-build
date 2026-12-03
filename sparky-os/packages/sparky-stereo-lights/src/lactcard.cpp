// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "lactcard.h"

#include <KLocalizedString>

#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QProcess>
#include <QStandardPaths>

#include <algorithm>
#include <limits>

Q_LOGGING_CATEGORY(GRAPHICSCARD, "sparky.stereo.graphicscard", QtInfoMsg)

namespace
{
constexpr int RefreshOpenMs = 2000;
// LACT's daemon socket; SPARKY_LACT_SOCKET only for a test of the entry against a daemon somewhere else
QString socketPath()
{
    const QByteArray path = qgetenv("SPARKY_LACT_SOCKET");
    return path.isEmpty() ? QStringLiteral("/run/lactd.sock") : QString::fromLocal8Bit(path);
}

QJsonValue maybeNull(const QString &text)
{
    return text.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(text);
}

QByteArray command(const char *name, const QJsonObject &args = {})
{
    QJsonObject request{{QStringLiteral("command"), QString::fromLatin1(name)}};
    if (!args.isEmpty()) {
        request.insert(QStringLiteral("args"), args);
    }
    return QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n';
}
}

LactCard::LactCard(QObject *parent)
    : QObject(parent)
    , m_socketPath(socketPath())
{
    m_refresh.setInterval(RefreshOpenMs);
    connect(&m_refresh, &QTimer::timeout, this, &LactCard::readStats);
    m_serviceWait.setInterval(2000);
    connect(&m_serviceWait, &QTimer::timeout, this, [this] {
        if (m_state == QLatin1String("ready") || m_state == QLatin1String("noAccess")) {
            m_serviceWait.stop();
            return;
        }
        if (++m_serviceTries > 15) {
            // systemd started the unit, yet no socket answered in half a minute: the daemon ended or is stuck, which its log tells
            m_serviceWait.stop();
            m_startFailed = true;
            setProblem(serviceDidNotStart());
            return;
        }
        attempt();
    });
    connect(&m_socket, &QLocalSocket::connected, this, [this] {
        m_startFailed = false;
        setProblem(QString());
        readAll();
    });
    connect(&m_socket, &QLocalSocket::readyRead, this, &LactCard::onReadyRead);
    connect(&m_socket, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError error) {
        m_pending.clear();
        m_buffer.clear();
        if (error == QLocalSocket::SocketAccessError) {
            // the socket is LACT's daemon's, its group set in /etc/lact/config.yaml (daemon.admin_group; wheel or sudo by default)
            const QFileInfo socket(m_socketPath);
            m_socketGroup = socket.group();
            setState(QStringLiteral("noAccess"));
        } else if (error == QLocalSocket::ServerNotFoundError || error == QLocalSocket::ConnectionRefusedError) {
            setState(QStringLiteral("notRunning"));
        } else if (error != QLocalSocket::PeerClosedError) {
            qCWarning(GRAPHICSCARD) << "LACT's socket:" << error << m_socket.errorString();
            setProblem(i18n("LACT's service could not be reached."));
            setState(QStringLiteral("notRunning"));
        }
    });
    connect(&m_socket, &QLocalSocket::disconnected, this, [this] {
        m_pending.clear();
        m_buffer.clear();
        m_refresh.stop();
        setState(QStringLiteral("notRunning"));
    });
}

LactCard::~LactCard()
{
    m_socket.abort();
}

bool LactCard::active() const
{
    return m_active;
}

void LactCard::setActive(bool active)
{
    if (active == m_active) {
        return;
    }
    m_active = active;
    if (m_active) {
        m_executable = QStandardPaths::findExecutable(QStringLiteral("lact"));
        attempt();
    } else {
        m_refresh.stop();
        m_serviceWait.stop();
        m_socket.abort();
        m_state = QStringLiteral("connecting");
    }
    Q_EMIT changed();
}

bool LactCard::popupOpen() const
{
    return m_popupOpen;
}

void LactCard::setPopupOpen(bool open)
{
    if (open == m_popupOpen) {
        return;
    }
    m_popupOpen = open;
    if (m_popupOpen) {
        // a failed start of the service stays said until the next start or an answer: the pop-up may have closed meanwhile
        if (!m_startFailed) {
            setProblem(QString());
        }
        poke();
        if (m_state == QLatin1String("ready")) {
            m_refresh.start();
        }
    } else {
        m_refresh.stop();
    }
    Q_EMIT changed();
}

bool LactCard::installed() const
{
    return !m_executable.isEmpty();
}

QString LactCard::state() const
{
    return installed() ? m_state : QStringLiteral("absent");
}

QString LactCard::socketGroup() const
{
    return m_socketGroup;
}

QVariantList LactCard::cards() const
{
    QVariantList list;
    for (const QString &id : m_cardIds) {
        list.append(m_cards.value(id));
    }
    return list;
}

QStringList LactCard::profiles() const
{
    return m_profiles;
}

QString LactCard::currentProfile() const
{
    return m_currentProfile;
}

bool LactCard::autoSwitch() const
{
    return m_autoSwitch;
}

QString LactCard::problem() const
{
    return m_problem;
}

void LactCard::poke()
{
    if (!m_active || !installed()) {
        return;
    }
    if (m_socket.state() == QLocalSocket::ConnectedState) {
        if (m_pending.isEmpty()) {
            readStats();
        }
    } else {
        attempt();
    }
}

void LactCard::attempt()
{
    if (!m_active || !installed() || m_socket.state() != QLocalSocket::UnconnectedState) {
        return;
    }
    m_socket.connectToServer(m_socketPath);
}

void LactCard::readAll()
{
    request(Request::Devices, command("list_devices"));
    request(Request::Profiles, command("list_profiles", {{QStringLiteral("include_state"), false}}));
}

void LactCard::readStats()
{
    for (const QString &id : std::as_const(m_cardIds)) {
        request(Request::Stats, command("device_stats", {{QStringLiteral("id"), id}}), id);
    }
}

void LactCard::request(Request kind, const QByteArray &json, const QString &card)
{
    if (m_socket.state() != QLocalSocket::ConnectedState) {
        return;
    }
    // LACT answers each request with one line, in order
    m_pending.append({kind, card});
    m_socket.write(json);
}

void LactCard::onReadyRead()
{
    m_buffer += m_socket.readAll();
    qsizetype end;
    while ((end = m_buffer.indexOf('\n')) >= 0) {
        const QByteArray line = m_buffer.left(end);
        m_buffer.remove(0, end + 1);
        if (m_pending.isEmpty()) {
            continue;
        }
        const auto [kind, card] = m_pending.takeFirst();
        QJsonParseError error;
        const QJsonDocument reply = QJsonDocument::fromJson(line, &error);
        if (error.error != QJsonParseError::NoError || !reply.isObject()) {
            setProblem(i18n("LACT's service gave an answer that could not be read."));
            continue;
        }
        handle(kind, card, reply.object(), line);
    }
}

// LACT keeps its profiles in its own order (an IndexMap, the order its window lists them in), and QJsonObject sorts its keys:
// each name is placed where it first stands in the answer's text after "profiles" (the first member of LACT's ProfilesInfo);
// a name not found there as written (one LACT escaped differently) goes last, in Qt's order
static QStringList inTextOrder(const QByteArray &raw, const QStringList &keys)
{
    const qsizetype from = raw.indexOf("\"profiles\"");
    QList<std::pair<qsizetype, QString>> placed;
    for (const QString &key : keys) {
        const QByteArray quoted = QJsonDocument(QJsonArray{key}).toJson(QJsonDocument::Compact).mid(1).chopped(1) + ':';
        const qsizetype at = from < 0 ? -1 : raw.indexOf(quoted, from);
        placed.append({at < 0 ? std::numeric_limits<qsizetype>::max() : at, key});
    }
    std::stable_sort(placed.begin(), placed.end(), [](const auto &a, const auto &b) {
        return a.first < b.first;
    });
    QStringList ordered;
    for (const auto &entry : placed) {
        ordered.append(entry.second);
    }
    return ordered;
}

void LactCard::handle(Request kind, const QString &card, const QJsonObject &reply, const QByteArray &raw)
{
    const QJsonValue data = reply.value(QStringLiteral("data"));
    if (reply.value(QStringLiteral("status")).toString() != QLatin1String("ok")) {
        // LACT's own words (English) go to the journal; the pop-up says it in the person's language
        qCWarning(GRAPHICSCARD) << "LACT refused" << int(kind) << card << data.toString();
        setProblem(i18n("LACT's service refused the request."));
        return;
    }
    switch (kind) {
    case Request::Devices: {
        m_cardIds.clear();
        QHash<QString, QVariantMap> cards;
        for (const QJsonValue &entry : data.toArray()) {
            const QJsonObject device = entry.toObject();
            const QString id = device.value(QStringLiteral("id")).toString();
            if (id.isEmpty()) {
                continue;
            }
            QVariantMap map = m_cards.value(id);
            map.insert(QStringLiteral("id"), id);
            const QString name = device.value(QStringLiteral("name")).toString();
            map.insert(QStringLiteral("name"), name.isEmpty() ? id : name);
            cards.insert(id, map);
            m_cardIds.append(id);
        }
        m_cards = cards;
        setState(QStringLiteral("ready"));
        readStats();
        if (m_popupOpen && !m_refresh.isActive()) {
            m_refresh.start();
        }
        Q_EMIT changed();
        break;
    }
    case Request::Stats: {
        if (!m_cards.contains(card)) {
            break;
        }
        const QJsonObject stats = data.toObject();
        QVariantMap map = m_cards.value(card);
        // the temperature LACT marks as primary, the card's edge sensor first (amdgpu's own name for it)
        const QJsonObject temps = stats.value(QStringLiteral("temps")).toObject();
        double temperature = -1;
        for (const QString &key : {QStringLiteral("edge"), QString()}) {
            for (auto it = temps.begin(); it != temps.end() && temperature < 0; ++it) {
                const QJsonObject t = it.value().toObject();
                if ((key.isEmpty() || it.key() == key) && t.value(QStringLiteral("primary")).toBool(true) && t.value(QStringLiteral("current")).isDouble()) {
                    temperature = t.value(QStringLiteral("current")).toDouble();
                }
            }
        }
        map.insert(QStringLiteral("temperature"), temperature);
        const QJsonObject fan = stats.value(QStringLiteral("fan")).toObject();
        const double pwm = fan.value(QStringLiteral("pwm_current")).toDouble(-1);
        const double pwmMax = fan.value(QStringLiteral("pwm_max")).toDouble(255);
        map.insert(QStringLiteral("fanPercent"), pwm >= 0 && pwmMax > 0 ? qRound(pwm * 100 / pwmMax) : -1);
        map.insert(QStringLiteral("fanRpm"), fan.value(QStringLiteral("speed_current")).toDouble(-1));
        const QJsonObject power = stats.value(QStringLiteral("power")).toObject();
        double watts = power.value(QStringLiteral("current")).toDouble(-1);
        if (watts < 0) {
            watts = power.value(QStringLiteral("average")).toDouble(-1);
        }
        map.insert(QStringLiteral("power"), watts);
        map.insert(QStringLiteral("powerCap"), power.value(QStringLiteral("cap_current")).toDouble(-1));
        if (map != m_cards.value(card)) {
            m_cards.insert(card, map);
            Q_EMIT changed();
        }
        break;
    }
    case Request::Profiles: {
        const QJsonObject info = data.toObject();
        m_profiles = inTextOrder(raw, info.value(QStringLiteral("profiles")).toObject().keys());
        m_currentProfile = info.value(QStringLiteral("current_profile")).toString();
        m_autoSwitch = info.value(QStringLiteral("auto_switch")).toBool();
        Q_EMIT changed();
        break;
    }
    case Request::SetProfile:
        request(Request::Profiles, command("list_profiles", {{QStringLiteral("include_state"), false}}));
        readStats();
        break;
    }
}

void LactCard::setProfile(const QString &name)
{
    // a profile chosen here is the person's choice: LACT's automatic switching by its rules stops, as in LACT's window
    setProblem(QString());
    request(Request::SetProfile, command("set_profile", {{QStringLiteral("name"), maybeNull(name)}, {QStringLiteral("auto_switch"), false}}));
}

void LactCard::startService()
{
    // systemctl asks systemd, and polkit asks for an administrator's password through the session's agent; systemctl returns
    // when the start is done or refused, so its exit code is read: a refused or failed start is said, never left as a wait.
    // Then the entry tries LACT's socket for half a minute (the daemon makes it after it starts).
    if (m_serviceStart) {
        return;
    }
    m_startFailed = false;
    setProblem(QString());
    m_serviceWait.stop();
    m_serviceStart = new QProcess(this);
    connect(m_serviceStart, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const QByteArray said = m_serviceStart->readAllStandardError().trimmed();
        m_serviceStart->deleteLater();
        m_serviceStart = nullptr;
        if (status != QProcess::NormalExit || code != 0) {
            qCWarning(GRAPHICSCARD) << "systemctl start lactd.service exited" << code << said;
            m_startFailed = true;
            setProblem(serviceDidNotStart());
            return;
        }
        m_serviceTries = 0;
        m_serviceWait.start();
        attempt();
    });
    connect(m_serviceStart, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            qCWarning(GRAPHICSCARD) << "systemctl:" << m_serviceStart->errorString();
            m_serviceStart->deleteLater();
            m_serviceStart = nullptr;
            m_startFailed = true;
            setProblem(i18n("LACT's service could not be started."));
        }
    });
    m_serviceStart->start(QStringLiteral("systemctl"), {QStringLiteral("start"), QStringLiteral("lactd.service")});
}

QString LactCard::serviceDidNotStart()
{
    return i18n("LACT's service did not start. If an administrator's password was given, LACT's own log says why: journalctl -b -u lactd.service");
}

void LactCard::openLact()
{
    if (!installed() || !QProcess::startDetached(m_executable, {QStringLiteral("gui")})) {
        setProblem(i18n("LACT could not be started."));
    }
}

void LactCard::setState(const QString &state)
{
    if (state != m_state) {
        m_state = state;
        if (m_state != QLatin1String("ready")) {
            m_refresh.stop();
        }
        Q_EMIT changed();
    }
}

void LactCard::setProblem(const QString &text)
{
    if (text != m_problem) {
        m_problem = text;
        Q_EMIT changed();
    }
}
