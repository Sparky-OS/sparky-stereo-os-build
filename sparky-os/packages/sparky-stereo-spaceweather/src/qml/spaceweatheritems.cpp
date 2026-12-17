// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
#include "spaceweatheritems.h"

#include <KLocalizedString>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QSet>
#include <QStandardPaths>

#include <cmath>
#include <limits>

using namespace Qt::StringLiterals;

namespace SpaceWeather
{
namespace
{
QString tr(const char *text)
{
    return i18nd("sparky-stereo-spaceweather", text);
}
}

QString formatTime(const QDateTime &utc)
{
    const auto local = utc.toLocalTime();
    const QLocale locale;
    if (local.date() == QDate::currentDate()) {
        return locale.toString(local.time(), QLocale::ShortFormat);
    }
    return locale.toString(local, QLocale::ShortFormat);
}

Backend *Backend::instance()
{
    static Backend *backend = new Backend;
    return backend;
}

Backend::Backend()
{
    m_expiry.setSingleShot(true);
    connect(&m_expiry, &QTimer::timeout, this, &Backend::changed);
    m_sunExpiry.setSingleShot(true);
    connect(&m_sunExpiry, &QTimer::timeout, this, [this] {
        scheduleSun();
        Q_EMIT changed();
    });
    // A writer replaces a file by renaming: settle the burst of events into one reload
    m_settle.setSingleShot(true);
    m_settle.setInterval(100);
    connect(&m_settle, &QTimer::timeout, this, [this] {
        reload();
        Q_EMIT changed();
    });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_settle, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    reload();
}

void Backend::updateWatches()
{
    QSet<QString> paths;
    const auto watch = [&paths](const QString &file) {
        if (QFileInfo::exists(file)) {
            paths.insert(file);
        }
        QDir ancestor = QFileInfo(file).dir();
        while (!ancestor.exists() && ancestor.cdUp()) {
        }
        if (ancestor.exists()) {
            paths.insert(ancestor.absolutePath());
        }
    };
    for (const auto &root : QStandardPaths::standardLocations(QStandardPaths::GenericConfigLocation)) {
        watch(QDir(root).filePath(u"sparky-stereo-weatherrc"_s));
    }
    watch(statePath());
    watch(gridPath());
    const auto watched = m_watcher.files() + m_watcher.directories();
    const QSet<QString> current(watched.cbegin(), watched.cend());
    const auto removed = (current - paths).values();
    const auto added = (paths - current).values();
    if (!removed.isEmpty()) {
        m_watcher.removePaths(removed);
    }
    if (!added.isEmpty()) {
        m_watcher.addPaths(added);
    }
}

// The person's systemd starts a unit of the service's: the timer, which the service stops for the session while space
// weather is off or updated only on Update now, and the service itself for a run at once. Asynchronous: this runs in the
// shell's thread. Two calls from one connection reach systemd in the order they were sent.
void Backend::startUnit(const char *unit)
{
    auto message = QDBusMessage::createMethodCall(u"org.freedesktop.systemd1"_s, u"/org/freedesktop/systemd1"_s,
                                                  u"org.freedesktop.systemd1.Manager"_s, u"StartUnit"_s);
    message << QString::fromLatin1(unit) << u"replace"_s;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        const QString error = call->isError() && settings.anyOn()
            ? i18nd("sparky-stereo-spaceweather", "The regular space weather updates could not be started: %1", call->error().message())
            : QString();
        if (error != timerError) {
            timerError = error;
            Q_EMIT changed();
        }
    });
}

void Backend::reload()
{
    updateWatches();
    settings = readSettings();
    grid = readCachedGrid();
    state = readState();
    // The timer runs while space weather (the aurora, the Sun's activity, or both) is on with a timed refresh: started as
    // the module loads and whenever that becomes true. When the person switches the aurora or the Sun's activity on (not
    // at load), the service runs at once too, before the timer starts, so the timer counts its five minutes from that
    // run; it downloads what is due. "Only when I press Update now" starts neither: the page's button does.
    const bool timed = settings.anyOn() && settings.refresh != Refresh::Manual;
    const bool switchedOn = (settings.enabled && !m_wasAurora) || (settings.sunActive() && !m_wasSun);
    if (m_loaded && timed && switchedOn) {
        startUnit(ServiceUnit);
    }
    if (timed && (!m_loaded || !m_wasTimed)) {
        startUnit(TimerUnit);
    }
    if (!timed) {
        timerError.clear();
    }
    m_loaded = true;
    m_wasAurora = settings.enabled;
    m_wasSun = settings.sunActive();
    m_wasTimed = timed;
    scheduleSun();
    m_expiry.stop();
    if (grid.isValid()) {
        const auto left = QDateTime::currentDateTimeUtc().msecsTo(grid.forecast);
        if (left > 0) {
            m_expiry.start(std::min<qint64>(left + 1000, std::numeric_limits<int>::max()));
        }
    }
}

void Backend::scheduleSun()
{
    m_sunExpiry.stop();
    const auto time = fromIsoUtc(state.value("flare"_L1).toObject().value("time"_L1).toString());
    if (!settings.sunActive() || !time.isValid()) {
        return;
    }
    const auto now = QDateTime::currentDateTimeUtc();
    qint64 soonest = -1;
    for (const int limit : {FlaringForSeconds, settings.sunShownForSeconds()}) {
        const auto left = now.msecsTo(time.addSecs(limit));
        if (left > 0 && (soonest < 0 || left < soonest)) {
            soonest = left;
        }
    }
    if (soonest > 0) {
        m_sunExpiry.start(std::min<qint64>(soonest + 1000, std::numeric_limits<int>::max()));
    }
}

bool Backend::isStale(const QDateTime &now) const
{
    return !grid.isValid() || now > grid.forecast;
}

Place::Place(QObject *parent)
    : QObject(parent)
    , m_latitude(std::nan(""))
    , m_longitude(std::nan(""))
    , m_value(std::nan(""))
{
    connect(Backend::instance(), &Backend::changed, this, &Place::update);
    connect(this, &Place::inputChanged, this, &Place::update);
}

void Place::setLatitude(qreal latitude)
{
    if (latitude != m_latitude && !(std::isnan(latitude) && std::isnan(m_latitude))) {
        m_latitude = latitude;
        Q_EMIT inputChanged();
    }
}

void Place::setLongitude(qreal longitude)
{
    if (longitude != m_longitude && !(std::isnan(longitude) && std::isnan(m_longitude))) {
        m_longitude = longitude;
        Q_EMIT inputChanged();
    }
}

void Place::setConditionIcon(const QString &name)
{
    if (name != m_conditionIcon) {
        m_conditionIcon = name;
        Q_EMIT inputChanged();
    }
}

QString Place::iconFor(const QString &name) const
{
    const bool symbolic = name.endsWith("-symbolic"_L1);
    if (m_aurora) {
        return symbolic ? u"weather-aurora-symbolic"_s : u"weather-aurora"_s;
    }
    if (m_sunState.isEmpty() || (symbolic ? name.chopped(9) : name) != "weather-clear"_L1) {
        return name;
    }
    if (symbolic) {
        // the one-colour panel icon reads the look's own -symbolic pair, which has no states
        return m_panelColour ? u"weather-clear-%1-symbolic"_s.arg(m_sunState) : name;
    }
    return u"weather-clear-%1"_s.arg(m_sunState);
}

QString Place::iconName() const
{
    return iconFor(m_conditionIcon);
}

void Place::update()
{
    const auto *backend = Backend::instance();
    const auto &settings = backend->settings;
    const auto now = QDateTime::currentDateTimeUtc();
    const bool active = settings.enabled && settings.lookHasAurora();
    const qreal value = active && !backend->isStale(now) ? backend->grid.valueAt(m_latitude, m_longitude) : std::nan("");
    const bool aurora = !std::isnan(value) && value >= settings.level && isDarkClearCondition(m_conditionIcon);
    QString toolTip;
    if (aurora) {
        toolTip = i18nd("sparky-stereo-spaceweather", "Aurora likely over this place around %1 (NOAA's aurora forecast: %2 %).",
                        formatTime(backend->grid.forecast), QLocale().toString(qRound(value)));
    }
    // The Sun's state in the clear-day icon of the Sparky Stereo Real Weather look, from NOAA's X-ray class and its age
    const auto flare = backend->state.value("flare"_L1).toObject();
    const auto flareTime = fromIsoUtc(flare.value("time"_L1).toString());
    const auto flareClass = flare.value("class"_L1).toString();
    const bool sunShown = settings.sunActive();
    const auto sun = sunShown ? sunStateOf(flareClass, flareTime, settings, now) : SunState::None;
    QString base = m_conditionIcon;
    if (base.endsWith("-symbolic"_L1)) {
        base.chop(9);
    }
    const bool clearDay = base == "weather-clear"_L1;
    const QString sunState = !clearDay || aurora ? QString() : sun == SunState::Flaring ? u"flaring"_s : sun == SunState::Active ? u"active"_s : QString();
    if ((active || sunShown) && flareTime.isValid() && !flareClass.isEmpty()) {
        // the line says the class behind the state the icon shows
        QString line;
        if (clearDay && !aurora && sun == SunState::Flaring) {
            line = i18nd("sparky-stereo-spaceweather", "The Sun is flaring: X-ray class %2 at %1 (NOAA).", formatTime(flareTime), flareClass);
        } else if (clearDay && !aurora && sun == SunState::Active) {
            line = i18nd("sparky-stereo-spaceweather", "The Sun is active: X-ray class %2 at %1 (NOAA).", formatTime(flareTime), flareClass);
        } else if (clearDay && !aurora && sun == SunState::Quiet) {
            line = i18nd("sparky-stereo-spaceweather", "The Sun is quiet: X-ray class %2 at %1 (NOAA).", formatTime(flareTime), flareClass);
        } else {
            line = i18nd("sparky-stereo-spaceweather", "The Sun's X-ray class at %1: %2 (NOAA).", formatTime(flareTime), flareClass);
        }
        toolTip = toolTip.isEmpty() ? line : toolTip + u'\n' + line;
    }
    const bool valueChanged = !(value == m_value || (std::isnan(value) && std::isnan(m_value)));
    if (aurora != m_aurora || valueChanged || toolTip != m_toolTip || sunState != m_sunState || settings.panelColour != m_panelColour) {
        m_aurora = aurora;
        m_value = value;
        m_toolTip = toolTip;
        m_sunState = sunState;
        m_panelColour = settings.panelColour;
        Q_EMIT changed();
    }
}

Status::Status(QObject *parent)
    : QObject(parent)
{
    connect(Backend::instance(), &Backend::changed, this, &Status::changed);
}

bool Status::enabled() const
{
    return Backend::instance()->settings.anyOn();
}

bool Status::lookHasAurora() const
{
    return Backend::instance()->settings.lookHasAurora();
}

QString Status::text() const
{
    const auto *backend = Backend::instance();
    if (!backend->settings.anyOn()) {
        return tr("Space weather is off: nothing is downloaded.");
    }
    // the aurora's forecast when the aurora is on, else the Sun's X-ray class
    const bool aurora = backend->settings.enabled;
    const auto grid = backend->state.value(aurora ? "grid"_L1 : "flare"_L1).toObject();
    const auto fetched = fromIsoUtc(grid.value("fetched"_L1).toString());
    const auto checked = fromIsoUtc(grid.value("checked"_L1).toString());
    const auto updated = checked.isValid() && checked > fetched ? checked : fetched;
    const auto next = fromIsoUtc(backend->state.value(aurora ? "next"_L1 : "flareNext"_L1).toString());
    const bool manual = backend->settings.refresh == Refresh::Manual;
    if (!updated.isValid()) {
        return manual ? tr("Not downloaded yet. It is downloaded only when you press Update now.") : tr("Not downloaded yet.");
    }
    if (manual) {
        return i18nd("sparky-stereo-spaceweather", "Updated %1. It is updated only when you press Update now.", formatTime(updated));
    }
    if (!next.isValid() || next < QDateTime::currentDateTimeUtc()) {
        return i18nd("sparky-stereo-spaceweather", "Updated %1, next within five minutes.", formatTime(updated));
    }
    return i18nd("sparky-stereo-spaceweather", "Updated %1, next about %2.", formatTime(updated), formatTime(next));
}

QString Status::reason() const
{
    const auto *backend = Backend::instance();
    if (!backend->settings.anyOn()) {
        // the person's Sun switch on in a look without the states: nothing is downloaded for it, and that is said
        return backend->settings.sun && !backend->settings.lookHasSunStates()
            ? tr("The Sun's activity is shown only in the Sparky Stereo Real Weather look: with this look the clear-day icon stays as it is, and nothing is downloaded for it.")
            : QString();
    }
    QStringList lines;
    const auto attempt = backend->state.value("attempt"_L1).toObject();
    const auto result = attempt.value("result"_L1).toString();
    const auto detail = attempt.value("detail"_L1).toString();
    if (result == "held"_L1) {
        lines << tr("Paused: this connection is metered. It starts again by itself when the connection is not metered.");
    } else if (result == "offline"_L1) {
        lines << tr("No network: nothing could be downloaded.");
    } else if (!backend->settings.enabled) {
        // only the Sun's activity is on: no aurora forecast is asked for, so no sentence about one (its own line is below)
    } else if (result == "notAnswering"_L1) {
        lines << (detail == "timeout"_L1 ? tr("NOAA's Space Weather Prediction Center did not answer in time.")
                                         : i18nd("sparky-stereo-spaceweather", "NOAA's Space Weather Prediction Center did not answer (%1).", detail));
    } else if (result == "notFound"_L1) {
        lines << tr("NOAA's server did not find the aurora forecast (HTTP 404).");
    } else if (result == "httpError"_L1) {
        lines << i18nd("sparky-stereo-spaceweather", "NOAA's server answered with an error (HTTP %1).", detail);
    } else if (result == "badData"_L1) {
        lines << tr("NOAA's aurora forecast could not be read.");
    } else if (result == "cacheError"_L1) {
        lines << i18nd("sparky-stereo-spaceweather", "The aurora forecast could not be saved: %1", detail);
    }
    const bool failed = !lines.isEmpty();
    // the Sun's X-ray class, when its last request failed
    const auto flareAttempt = backend->state.value("flareAttempt"_L1).toObject();
    const auto flareResult = flareAttempt.value("result"_L1).toString();
    if (backend->settings.sunActive() && !flareResult.isEmpty() && flareResult != "ok"_L1 && flareResult != "notModified"_L1) {
        const auto flareDetail = flareAttempt.value("detail"_L1).toString();
        lines << i18nd("sparky-stereo-spaceweather", "The Sun's X-ray class could not be downloaded (%1).",
                       flareResult == "notFound"_L1 || flareResult == "httpError"_L1 ? u"HTTP "_s + flareDetail
                           : flareDetail.isEmpty() ? flareResult : flareDetail);
    }
    if (!backend->state.value("networkManager"_L1).toBool(true) && !backend->settings.metered) {
        lines << tr("NetworkManager did not answer, so this computer cannot tell whether the connection is metered: updates are not paused.");
    }
    const auto &grid = backend->grid;
    if (backend->settings.enabled && grid.isValid()) {
        if (failed) {
            lines << i18nd("sparky-stereo-spaceweather", "The last forecast, for %1, is kept.", formatTime(grid.forecast));
        }
        if (backend->isStale(QDateTime::currentDateTimeUtc())) {
            lines << i18nd("sparky-stereo-spaceweather", "The aurora forecast was for %1, which has passed: no aurora is shown until a newer one is downloaded.",
                           formatTime(grid.forecast));
        }
    }
    if (backend->settings.enabled && !backend->settings.lookHasAurora()) {
        lines << tr("The aurora icon is part of the Vector, Photoreal and Sparky Stereo Real Weather looks: with this look no aurora is shown.");
    }
    if (backend->settings.sun && !backend->settings.lookHasSunStates()) {
        lines << tr("The Sun's activity is shown only in the Sparky Stereo Real Weather look: with this look the clear-day icon stays as it is, and nothing is downloaded for it.");
    }
    return lines.join(u'\n');
}

QString Status::lastError() const
{
    return m_lastError.isEmpty() ? Backend::instance()->timerError : m_lastError;
}

void Status::updateNow()
{
    QString error;
    if (!writeFileAtomically(requestPath(), QByteArray("now\n"), &error)) {
        m_lastError = error;
        Q_EMIT changed();
        return;
    }
    auto message = QDBusMessage::createMethodCall(u"org.freedesktop.systemd1"_s, u"/org/freedesktop/systemd1"_s,
                                                  u"org.freedesktop.systemd1.Manager"_s, u"StartUnit"_s);
    message << QString::fromLatin1(ServiceUnit) << u"replace"_s;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        const QString error = call->isError()
            ? i18nd("sparky-stereo-spaceweather", "The update could not be started: %1", call->error().message())
            : QString();
        if (error != m_lastError) {
            m_lastError = error;
            Q_EMIT changed();
        }
    });
}
}
