// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "coolingkcm.h"

#include <KLocalizedString>
#include <KPluginFactory>

#include <QCollator>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QJsonDocument>
#include <QUrl>

#include <algorithm>
#include <cmath>

K_PLUGIN_CLASS_WITH_JSON(CoolingKcm, "kcm_sparkystereo_cooling.json")

namespace
{
const QString Unit = QStringLiteral("coolercontrold.service");
// The profile "0" is the service's own default: the channel as the board drives it.
const QString DefaultProfile = QStringLiteral("0");
const QString OwnPrefix = QStringLiteral("sparky-cooling-");

QString segment(const QString &s)
{
    return QString::fromLatin1(QUrl::toPercentEncoding(s));
}

QJsonObject parse(const QByteArray &body)
{
    return QJsonDocument::fromJson(body).object();
}

QString key(const QString &a, const QString &b)
{
    return a + QLatin1Char('/') + b;
}
}

CoolingKcm::CoolingKcm(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
{
    // Every change goes to the service at once: there is nothing to apply and no page default to return to.
    setButtons(NoAdditionalButton);
    connect(&m_service, &CoolingService::stateChanged, this, &CoolingKcm::serviceStateChanged);
    m_poll.setInterval(1000);
    connect(&m_poll, &QTimer::timeout, this, [this] {
        switch (m_service.state()) {
        case CoolingService::Ready:
            m_loaded ? readStatus() : readAll();
            break;
        case CoolingService::Connecting:
            // the service closed the idle connection (its grant ended, or it stopped): the next reading asks for a new one,
            // which tells which (Ready again, or Stopped and said); one a second at most, never while one is being asked for
            if (m_service.idle()) {
                m_loaded ? readStatus() : readAll();
            }
            break;
        case CoolingService::Stopped:
        case CoolingService::Busy:
            // the service may be started or freed by other means; ask again now and then, never in a loop
            if (++m_quietTicks % 5 == 0 || m_starting) {
                m_service.reconnect();
                readAll();
            }
            break;
        default:
            break;
        }
    });
}

void CoolingKcm::load()
{
    m_tools = Owners::installed();
    readAll();
    m_poll.start();
}

int CoolingKcm::serviceState() const
{
    return m_service.state();
}

QString CoolingKcm::stateText() const
{
    if (m_starting) {
        return i18n("Starting the cooling service…");
    }
    switch (m_service.state()) {
    case CoolingService::Connecting:
        return m_loaded ? QString() : i18n("Connecting to the cooling service…");
    case CoolingService::Stopped:
        return m_startProblem.isEmpty() ? i18n("The cooling service is not running, so this page cannot show or change the fans.")
                                        : i18n("The cooling service is not running, so this page cannot show or change the fans. %1", m_startProblem);
    case CoolingService::Denied:
        return i18n("Cooling can be seen and changed only from the session that is active at this computer. Switch to that session to use this page.");
    case CoolingService::Busy:
        return i18n("The cooling service is serving too many programs at once. Close other cooling windows, then try again.");
    case CoolingService::HelperMissing:
        return i18n("The part of the cooling service that connects this page to it is missing. Reinstall the package coolercontrold.");
    case CoolingService::Unexpected:
        return i18n("The cooling service answered in a way this page does not understand. Update the packages coolercontrold and sparky-stereo-cooling together.");
    case CoolingService::Ready:
        break;
    }
    if (m_safeMode) {
        return i18n("The cooling service runs in safe mode because one of its settings files is invalid, so nothing can be changed. Its log says which file and how to repair it: journalctl -u coolercontrold");
    }
    if (m_loaded && m_described.isEmpty()) {
        return i18n("The cooling service found no fan and no temperature sensor on this computer. If it has fans, the chip that drives them may need a driver this system does not load. Check again after connecting a cooler or a fan hub.");
    }
    return {};
}

QString CoolingKcm::stateAction() const
{
    if (m_starting) {
        return {};
    }
    switch (m_service.state()) {
    case CoolingService::Stopped:
        return QStringLiteral("start");
    case CoolingService::Denied:
    case CoolingService::Busy:
    case CoolingService::HelperMissing:
    case CoolingService::Unexpected:
        return QStringLiteral("retry");
    case CoolingService::Connecting:
        return {};
    case CoolingService::Ready:
        break;
    }
    return (m_loaded && m_described.isEmpty()) || m_safeMode ? QStringLiteral("retry") : QString();
}

void CoolingKcm::serviceStateChanged()
{
    if (m_service.state() == CoolingService::Ready) {
        m_starting = false;
        m_startProblem.clear();
    }
    if (m_service.state() != CoolingService::Ready && m_service.state() != CoolingService::Connecting) {
        m_loaded = false;
        m_devices = {};
        m_status.clear();
        m_settings.clear();
        describe();
    }
    Q_EMIT stateChanged();
}

void CoolingKcm::retry()
{
    m_tools = Owners::installed();
    m_quietTicks = 0;
    m_service.reconnect();
    readAll();
}

void CoolingKcm::focusGained(const QString &key, QObject *control, int detail)
{
    m_focusKey = key;
    m_focusDetail = detail;
    m_focusControl = control;
    m_focusAddress = control;
}

void CoolingKcm::focusLost(QObject *control)
{
    // the control that holds the key, or one already gone (its replacement asked for the focus before this call)
    if (control == m_focusAddress || (!control && !m_focusControl)) {
        m_focusKey.clear();
        m_focusDetail = 0;
        m_focusControl.clear();
        m_focusAddress = nullptr;
    }
}

void CoolingKcm::dismissRefusal()
{
    m_refusal.clear();
    Q_EMIT refusalChanged();
}

void CoolingKcm::readAll()
{
    // the service's own word on whether it runs in safe mode (an invalid settings file: nothing can be changed)
    m_service.request("GET", QStringLiteral("/handshake"), {}, [this](int status, const QByteArray &body) {
        if (status == 200 && parse(body).value(QStringLiteral("safe_mode")).toBool() != m_safeMode) {
            m_safeMode = !m_safeMode;
            Q_EMIT stateChanged();
        }
    });
    m_service.request("GET", QStringLiteral("/devices"), {}, [this](int status, const QByteArray &body) {
        if (status != 200) {
            return;
        }
        m_devices = parse(body).value(QStringLiteral("devices")).toArray();
        for (const QJsonValue &d : std::as_const(m_devices)) {
            readSettings(d[QStringLiteral("uid")].toString());
        }
        readProfilesAndModes();
        m_service.request("GET", QStringLiteral("/status"), {}, [this](int status, const QByteArray &body) {
            if (status == 200) {
                for (const QJsonValue &d : parse(body).value(QStringLiteral("devices")).toArray()) {
                    const QJsonArray history = d[QStringLiteral("status_history")].toArray();
                    m_status.insert(d[QStringLiteral("uid")].toString(), history.isEmpty() ? QJsonObject() : history.last().toObject());
                }
            }
            m_loaded = true;
            describe();
            Q_EMIT stateChanged();
        });
    });
}

void CoolingKcm::readStatus()
{
    m_service.request("GET", QStringLiteral("/status"), {}, [this](int status, const QByteArray &body) {
        if (status != 200) {
            return;
        }
        for (const QJsonValue &d : parse(body).value(QStringLiteral("devices")).toArray()) {
            const QJsonArray history = d[QStringLiteral("status_history")].toArray();
            m_status.insert(d[QStringLiteral("uid")].toString(), history.isEmpty() ? QJsonObject() : history.last().toObject());
        }
        describe();
    });
    // the modes the service applied by other means (its own window, an alert) show up too
    if (++m_quietTicks % 5 == 0) {
        readProfilesAndModes();
    }
}

void CoolingKcm::readSettings(const QString &device)
{
    m_service.request("GET", QStringLiteral("/devices/%1/settings").arg(segment(device)), {}, [this, device](int status, const QByteArray &body) {
        if (status != 200) {
            return;
        }
        m_settings.insert(device, parse(body).value(QStringLiteral("settings")).toArray());
        describe();
    });
}

void CoolingKcm::readProfilesAndModes()
{
    m_service.request("GET", QStringLiteral("/profiles"), {}, [this](int status, const QByteArray &body) {
        if (status == 200) {
            m_profiles = parse(body).value(QStringLiteral("profiles")).toArray();
        }
    });
    m_service.request("GET", QStringLiteral("/modes"), {}, [this](int status, const QByteArray &body) {
        if (status == 200) {
            m_modes = parse(body).value(QStringLiteral("modes")).toArray();
        }
    });
    m_service.request("GET", QStringLiteral("/modes-active"), {}, [this](int status, const QByteArray &body) {
        if (status == 200) {
            m_activeMode = parse(body).value(QStringLiteral("current_mode_uid")).toString();
            describe();
        }
    });
}

void CoolingKcm::refused(int status, const QByteArray &body)
{
    if (status == 0) {
        m_refusal = i18n("The change did not reach the cooling service.");
    } else {
        const QString reason = parse(body).value(QStringLiteral("error")).toString();
        m_refusal = reason.isEmpty() ? i18n("The cooling service refused the change (HTTP status %1).", status)
                                     : i18n("The cooling service refused the change: %1", reason);
    }
    Q_EMIT refusalChanged();
}

// A change goes to the service at once; what the service then holds is read back, so the page shows the service's state, not its own.
void CoolingKcm::change(const QByteArray &method, const QString &path, const QJsonObject &body, const QString &device)
{
    const QByteArray data = body.isEmpty() && method == "DELETE" ? QByteArray() : QJsonDocument(body).toJson(QJsonDocument::Compact);
    m_service.request(method, path, data, [this, device](int status, const QByteArray &answer) {
        if (status < 200 || status >= 300) {
            refused(status, answer);
        } else if (!m_refusal.isEmpty()) {
            dismissRefusal();
        }
        if (!device.isEmpty()) {
            readSettings(device);
        }
        readProfilesAndModes();
    });
}

void CoolingKcm::setDefault(const QString &device, const QString &channel)
{
    change("PUT", QStringLiteral("/devices/%1/settings/%2/reset").arg(segment(device), segment(channel)), {}, device);
}

void CoolingKcm::setFixed(const QString &device, const QString &channel, int duty)
{
    change("PUT", QStringLiteral("/devices/%1/settings/%2/manual").arg(segment(device), segment(channel)), {{QStringLiteral("speed_fixed"), duty}}, device);
}

void CoolingKcm::setCurve(const QString &device, const QString &channel, const QVariantList &points, const QString &sourceDevice, const QString &sourceTemp)
{
    // The fan's own curve: the profile the page keeps for this one fan, or the curve profile it already follows when no other fan does.
    QString uid = OwnPrefix + QString::fromLatin1(QCryptographicHash::hash(key(device, channel).toUtf8(), QCryptographicHash::Sha256).toHex().left(24));
    QString label = channel;
    for (const QVariant &d : std::as_const(m_described)) {
        for (const QVariant &f : d.toMap().value(QStringLiteral("fans")).toList()) {
            const QVariantMap fan = f.toMap();
            if (d.toMap().value(QStringLiteral("uid")).toString() == device && fan.value(QStringLiteral("name")).toString() == channel) {
                label = fan.value(QStringLiteral("label")).toString();
                if (fan.value(QStringLiteral("mode")).toString() == QLatin1String("curve")) {
                    uid = fan.value(QStringLiteral("profile")).toString();
                }
            }
        }
    }
    QJsonArray speeds;
    for (const QVariant &p : points) {
        const QVariantList pair = p.toList();
        if (pair.size() == 2) {
            speeds.append(QJsonArray{std::round(pair.at(0).toDouble() * 10) / 10, qBound(0, qRound(pair.at(1).toDouble()), 100)});
        }
    }
    const bool exists = std::any_of(m_profiles.cbegin(), m_profiles.cend(), [&uid](const QJsonValue &p) {
        return p[QStringLiteral("uid")].toString() == uid;
    });
    const QJsonObject profile{{QStringLiteral("uid"), uid},
                              {QStringLiteral("name"), i18nc("the name of a fan's curve, kept in the cooling service", "%1 curve", label).left(50)},
                              {QStringLiteral("function_uid"), DefaultProfile},
                              {QStringLiteral("p_type"), QStringLiteral("Graph")},
                              {QStringLiteral("speed_profile"), speeds},
                              {QStringLiteral("temp_source"), QJsonObject{{QStringLiteral("temp_name"), sourceTemp}, {QStringLiteral("device_uid"), sourceDevice}}}};
    const QByteArray body = QJsonDocument(profile).toJson(QJsonDocument::Compact);
    m_service.request(exists ? "PUT" : "POST", QStringLiteral("/profiles"), body, [this, device, channel, uid](int status, const QByteArray &answer) {
        if (status < 200 || status >= 300) {
            refused(status, answer);
            readSettings(device);
            readProfilesAndModes();
            return;
        }
        change("PUT", QStringLiteral("/devices/%1/settings/%2/profile").arg(segment(device), segment(channel)), {{QStringLiteral("profile_uid"), uid}}, device);
    });
}

void CoolingKcm::applyMode(const QString &uid)
{
    m_service.request("POST", QStringLiteral("/modes-active/%1").arg(segment(uid)), QByteArray(""), [this](int status, const QByteArray &answer) {
        if (status < 200 || status >= 300) {
            refused(status, answer);
        }
        for (const QJsonValue &d : std::as_const(m_devices)) {
            readSettings(d[QStringLiteral("uid")].toString());
        }
        readProfilesAndModes();
    });
}

void CoolingKcm::saveMode(const QString &name)
{
    change("POST", QStringLiteral("/modes"), {{QStringLiteral("name"), name.trimmed().left(50)}}, {});
}

void CoolingKcm::removeMode(const QString &uid)
{
    change("DELETE", QStringLiteral("/modes/%1").arg(segment(uid)), {}, {});
}

// The system's own unit action: systemd asks polkit (org.freedesktop.systemd1.manage-units), and polkit asks the administrator.
void CoolingKcm::startService()
{
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.systemd1"),
                                                  QStringLiteral("/org/freedesktop/systemd1"),
                                                  QStringLiteral("org.freedesktop.systemd1.Manager"),
                                                  QStringLiteral("StartUnit"));
    message << Unit << QStringLiteral("replace");
    message.setInteractiveAuthorizationAllowed(true);
    m_starting = true;
    m_startProblem.clear();
    Q_EMIT stateChanged();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message, 300000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        const QDBusPendingReply<QDBusObjectPath> reply = *call;
        if (reply.isError()) {
            m_starting = false;
            const QString name = reply.error().name();
            if (name == QLatin1String("org.freedesktop.DBus.Error.AccessDenied") || name == QLatin1String("org.freedesktop.DBus.Error.InteractiveAuthorizationRequired")) {
                m_startProblem = i18n("Starting it needs the administrator's approval, which was not given.");
            } else {
                m_startProblem = i18n("The system could not start it: %1", reply.error().message());
            }
            Q_EMIT stateChanged();
            return;
        }
        // The job is queued; the service opens its socket when it has read its devices. Ask for a connection each second until then.
        QTimer::singleShot(30000, this, [this] {
            if (m_starting) {
                m_starting = false;
                m_startProblem = i18n("It was started but did not answer within 30 seconds. Its log says why: journalctl -u coolercontrold");
                Q_EMIT stateChanged();
            }
        });
    });
}

void CoolingKcm::describe()
{
    QHash<QString, int> users;
    for (auto it = m_settings.cbegin(); it != m_settings.cend(); ++it) {
        for (const QJsonValue &s : it.value()) {
            const QString p = s[QStringLiteral("profile_uid")].toString();
            if (!p.isEmpty()) {
                users[p] += 1;
            }
        }
    }
    QHash<QString, QJsonObject> profiles;
    for (const QJsonValue &p : std::as_const(m_profiles)) {
        profiles.insert(p[QStringLiteral("uid")].toString(), p.toObject());
    }
    QCollator natural;
    natural.setNumericMode(true);

    QVariantList described;
    QVariantList sources;
    QVariantMap live;
    QString cpuSource;
    for (const QJsonValue &dv : std::as_const(m_devices)) {
        const QJsonObject d = dv.toObject();
        const QString uid = d[QStringLiteral("uid")].toString();
        const QString type = d[QStringLiteral("type")].toString();
        const QString name = d[QStringLiteral("name")].toString();
        const QJsonObject info = d[QStringLiteral("info")].toObject();
        const QJsonObject status = m_status.value(uid);
        const QString owner = Owners::drivenBy(type, name, m_tools);

        QHash<QString, double> temperature;
        for (const QJsonValue &t : status[QStringLiteral("temps")].toArray()) {
            temperature.insert(t[QStringLiteral("name")].toString(), t[QStringLiteral("temp")].toDouble());
        }
        QHash<QString, QJsonObject> channelStatus;
        for (const QJsonValue &c : status[QStringLiteral("channels")].toArray()) {
            channelStatus.insert(c[QStringLiteral("name")].toString(), c.toObject());
        }

        QVariantList temps;
        const QJsonObject tempInfo = info[QStringLiteral("temps")].toObject();
        QStringList tempNames = tempInfo.keys();
        std::sort(tempNames.begin(), tempNames.end(), [&](const QString &a, const QString &b) {
            return tempInfo[a][QStringLiteral("number")].toInt() < tempInfo[b][QStringLiteral("number")].toInt();
        });
        for (const QString &t : std::as_const(tempNames)) {
            const QString label = tempInfo[t][QStringLiteral("label")].toString(t);
            temps << QVariantMap{{QStringLiteral("name"), t}, {QStringLiteral("label"), label}};
            if (temperature.contains(t)) {
                live.insert(QStringLiteral("T:") + key(uid, t), temperature.value(t));
            }
            sources << QVariantMap{{QStringLiteral("device"), uid}, {QStringLiteral("temp"), t}, {QStringLiteral("text"), i18nc("a temperature: the device's name, then the sensor's", "%1: %2", name, label)}};
            if (type == QLatin1String("CPU") && cpuSource.isEmpty()) {
                cpuSource = key(uid, t);
            }
        }

        // A fan is a channel the service can drive (speed options) or one that only reports a speed.
        QJsonArray settings = m_settings.value(uid);
        QVariantList fans;
        const QJsonObject channels = info[QStringLiteral("channels")].toObject();
        QStringList fanNames;
        for (auto it = channels.constBegin(); it != channels.constEnd(); ++it) {
            if (!it.value()[QStringLiteral("speed_options")].isNull() && it.value()[QStringLiteral("speed_options")].isObject()) {
                fanNames << it.key();
            }
        }
        for (auto it = channelStatus.cbegin(); it != channelStatus.cend(); ++it) {
            if (it.value().contains(QStringLiteral("rpm")) && !fanNames.contains(it.key())) {
                fanNames << it.key();
            }
        }
        std::sort(fanNames.begin(), fanNames.end(), [&natural](const QString &a, const QString &b) {
            return natural.compare(a, b) < 0;
        });
        for (const QString &c : std::as_const(fanNames)) {
            const QJsonObject options = channels[c][QStringLiteral("speed_options")].toObject();
            const QJsonObject reading = channelStatus.value(c);
            QVariantMap fan{{QStringLiteral("name"), c},
                            {QStringLiteral("label"), channels[c][QStringLiteral("label")].toString(c)},
                            {QStringLiteral("minDuty"), options[QStringLiteral("min_duty")].toInt(0)},
                            {QStringLiteral("maxDuty"), options[QStringLiteral("max_duty")].toInt(100)}};
            if (!owner.isEmpty()) {
                fan[QStringLiteral("control")] = QStringLiteral("owned");
            } else if (options[QStringLiteral("fixed_enabled")].toBool()) {
                fan[QStringLiteral("control")] = QStringLiteral("free");
            } else {
                fan[QStringLiteral("control")] = QStringLiteral("readonly");
            }
            QString mode = QStringLiteral("default");
            int fixed = -1;
            for (const QJsonValue &s : std::as_const(settings)) {
                if (s[QStringLiteral("channel_name")].toString() != c) {
                    continue;
                }
                if (s[QStringLiteral("speed_fixed")].isDouble()) {
                    mode = QStringLiteral("fixed");
                    fixed = s[QStringLiteral("speed_fixed")].toInt();
                }
                const QString p = s[QStringLiteral("profile_uid")].toString();
                if (!p.isEmpty() && p != DefaultProfile) {
                    const QJsonObject profile = profiles.value(p);
                    fan[QStringLiteral("profile")] = p;
                    fan[QStringLiteral("profileName")] = profile[QStringLiteral("name")].toString(p);
                    const bool graph = profile[QStringLiteral("p_type")].toString() == QLatin1String("Graph");
                    mode = graph && (users.value(p) <= 1 || p.startsWith(OwnPrefix)) ? QStringLiteral("curve") : QStringLiteral("profile");
                    if (graph) {
                        QVariantList points;
                        for (const QJsonValue &pt : profile[QStringLiteral("speed_profile")].toArray()) {
                            points << QVariant(QVariantList{pt[0].toDouble(), pt[1].toInt()});
                        }
                        fan[QStringLiteral("points")] = points;
                        const QJsonObject source = profile[QStringLiteral("temp_source")].toObject();
                        fan[QStringLiteral("sourceDevice")] = source[QStringLiteral("device_uid")].toString();
                        fan[QStringLiteral("sourceTemp")] = source[QStringLiteral("temp_name")].toString();
                    }
                }
            }
            fan[QStringLiteral("mode")] = mode;
            fan[QStringLiteral("fixed")] = fixed;
            live.insert(QStringLiteral("F:") + key(uid, c),
                        QVariantList{reading.contains(QStringLiteral("rpm")) ? reading[QStringLiteral("rpm")].toInt() : -1,
                                     reading.contains(QStringLiteral("duty")) ? reading[QStringLiteral("duty")].toDouble() : -1.0});
            fans << fan;
        }
        if (temps.isEmpty() && fans.isEmpty()) {
            continue;
        }
        described << QVariantMap{{QStringLiteral("uid"), uid},
                                 {QStringLiteral("name"), name},
                                 {QStringLiteral("type"), type},
                                 {QStringLiteral("owner"), owner},
                                 {QStringLiteral("temps"), temps},
                                 {QStringLiteral("fans"), fans}};
    }
    std::stable_sort(sources.begin(), sources.end(), [&natural](const QVariant &a, const QVariant &b) {
        return natural.compare(a.toMap().value(QStringLiteral("text")).toString(), b.toMap().value(QStringLiteral("text")).toString()) < 0;
    });
    // The service lists its devices in no fixed order: the page keeps one, processors and graphics cards first, then by name.
    auto rank = [](const QString &type) {
        return type == QLatin1String("CPU") ? 0 : type == QLatin1String("GPU") ? 1 : 2;
    };
    std::stable_sort(described.begin(), described.end(), [&](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        const int rx = rank(x.value(QStringLiteral("type")).toString()), ry = rank(y.value(QStringLiteral("type")).toString());
        if (rx != ry) {
            return rx < ry;
        }
        const int byName = natural.compare(x.value(QStringLiteral("name")).toString(), y.value(QStringLiteral("name")).toString());
        return byName != 0 ? byName < 0 : x.value(QStringLiteral("uid")).toString() < y.value(QStringLiteral("uid")).toString();
    });
    // A curve with no source yet starts on the processor's temperature, which every board fan follows by default.
    for (QVariant &dv : described) {
        QVariantMap d = dv.toMap();
        QVariantList fans = d.value(QStringLiteral("fans")).toList();
        for (QVariant &fv : fans) {
            QVariantMap fan = fv.toMap();
            if (!fan.contains(QStringLiteral("sourceDevice"))) {
                const QString first = cpuSource.isEmpty() && !sources.isEmpty()
                    ? key(sources.first().toMap().value(QStringLiteral("device")).toString(), sources.first().toMap().value(QStringLiteral("temp")).toString())
                    : cpuSource;
                fan[QStringLiteral("sourceDevice")] = first.section(QLatin1Char('/'), 0, 0);
                fan[QStringLiteral("sourceTemp")] = first.section(QLatin1Char('/'), 1);
            }
            if (!fan.contains(QStringLiteral("points"))) {
                const int low = fan.value(QStringLiteral("minDuty")).toInt();
                const int high = fan.value(QStringLiteral("maxDuty")).toInt();
                QVariantList points;
                for (const auto &[t, dt] : {std::pair{30.0, 25}, {45.0, 40}, {60.0, 60}, {75.0, 85}, {85.0, 100}}) {
                    points << QVariant(QVariantList{t, qBound(low, dt, high)});
                }
                fan[QStringLiteral("points")] = points;
            }
            fv = fan;
        }
        d[QStringLiteral("fans")] = fans;
        dv = d;
    }
    QVariantList modes;
    for (const QJsonValue &m : std::as_const(m_modes)) {
        modes << QVariantMap{{QStringLiteral("uid"), m[QStringLiteral("uid")].toString()},
                             {QStringLiteral("name"), m[QStringLiteral("name")].toString()},
                             {QStringLiteral("active"), m[QStringLiteral("uid")].toString() == m_activeMode}};
    }
    if (live != m_live) {
        m_live = live;
        Q_EMIT liveChanged();
    }
    // the layout and the fans' state, apart (see the properties in coolingkcm.h)
    QVariantList layout;
    QVariantMap fanState;
    for (const QVariant &dv : std::as_const(described)) {
        QVariantMap d = dv.toMap();
        QVariantList names;
        for (const QVariant &fv : d.value(QStringLiteral("fans")).toList()) {
            const QVariantMap fan = fv.toMap();
            names << QVariantMap{{QStringLiteral("name"), fan.value(QStringLiteral("name"))}, {QStringLiteral("label"), fan.value(QStringLiteral("label"))}};
            fanState.insert(key(d.value(QStringLiteral("uid")).toString(), fan.value(QStringLiteral("name")).toString()), fan);
        }
        d[QStringLiteral("fans")] = names;
        layout << d;
    }
    // the state first: a new layout's controls read their fan at once
    if (fanState != m_fans) {
        m_fans = fanState;
        Q_EMIT fansChanged();
    }
    if (layout != m_layout) {
        m_layout = layout;
        Q_EMIT layoutChanged();
    }
    const bool emptyBefore = m_described.isEmpty();
    if (described != m_described || sources != m_sources || modes != m_modeList) {
        m_described = described;
        m_sources = sources;
        m_modeList = modes;
        Q_EMIT dataChanged();
    }
    if (emptyBefore != m_described.isEmpty()) {
        Q_EMIT stateChanged();
    }
}

#include "coolingkcm.moc"
