// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
// sparky-stereo-spaceweather: run by its user timer; fetches NOAA SWPC's global aurora forecast and the Sun's X-ray class
// when they are due and writes the cache the weather widgets and the Weather Icons page read. No request carries a place.
#include "core.h"

#include <KLocalizedString>

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QEventLoop>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkProxyFactory>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QThread>
#include <QTimeZone>

#include <cstdio>

using namespace SpaceWeather;
using namespace Qt::StringLiterals;

namespace
{
constexpr int tickSeconds = 5 * 60; // the timer's period: the first retry and the next look at the connection
constexpr int floorSeconds = 60; // NOAA: "limit the number of retries to 1 minute intervals"
constexpr qint64 largestAnswer = 16 * 1024 * 1024;

void say(const QString &line)
{
    std::fprintf(stdout, "%s\n", qPrintable(line));
    std::fflush(stdout);
}

struct Connection {
    bool known = false; // NetworkManager answered on the system bus
    bool metered = false;
    bool offline = false;
};

// NetworkManager's own words: Metered 1 yes and 3 guess-yes are metered (as Qt and GLib read them); State below 50
// (CONNECTED_LOCAL) or Connectivity 1 (NONE) is no network
Connection readConnection()
{
    Connection connection;
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        return connection;
    }
    auto message = QDBusMessage::createMethodCall(u"org.freedesktop.NetworkManager"_s, u"/org/freedesktop/NetworkManager"_s,
                                                  u"org.freedesktop.DBus.Properties"_s, u"GetAll"_s);
    message << u"org.freedesktop.NetworkManager"_s;
    const QDBusReply<QVariantMap> reply = bus.call(message, QDBus::Block, 3000);
    if (!reply.isValid()) {
        return connection;
    }
    const auto properties = reply.value();
    connection.known = true;
    const uint metered = properties.value(u"Metered"_s).toUInt();
    connection.metered = metered == 1 || metered == 3;
    const uint state = properties.value(u"State"_s).toUInt();
    const uint connectivity = properties.value(u"Connectivity"_s).toUInt();
    connection.offline = (state > 0 && state < 50) || connectivity == 1;
    return connection;
}

struct Answer {
    int status = 0;
    QNetworkReply::NetworkError error = QNetworkReply::NoError;
    QString errorString;
    QByteArray body;
    QByteArray etag;
    QByteArray lastModified;
};

Answer get(QNetworkAccessManager &manager, const QUrl &url, const QByteArray &etag, const QByteArray &lastModified)
{
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArray("sparky-stereo-spaceweather/" SPACEWEATHER_VERSION));
    // Qt would otherwise send the session's languages; the answer is the same for everyone
    request.setRawHeader("Accept-Language", "*");
    if (!etag.isEmpty()) {
        request.setRawHeader("If-None-Match", etag);
    }
    if (!lastModified.isEmpty()) {
        request.setRawHeader("If-Modified-Since", lastModified);
    }
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setTransferTimeout(30 * 1000);
    auto *reply = manager.get(request);
    QObject::connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64) {
        if (received > largestAnswer) {
            reply->abort();
        }
    });
    QEventLoop loop;
    QObject::connect(reply, &QNetworkReply::finished, &loop, &QEventLoop::quit);
    loop.exec();
    Answer answer;
    answer.status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    answer.error = reply->error();
    answer.errorString = reply->errorString();
    // a reply Qt closed (its transfer timeout, or our size limit) has nothing to read: reading it only logs a warning
    if (reply->isOpen()) {
        answer.body = reply->readAll();
    }
    answer.etag = reply->rawHeader("ETag");
    answer.lastModified = reply->rawHeader("Last-Modified");
    reply->deleteLater();
    return answer;
}

// The reason of a failed answer, as the page says it: result and detail
QPair<QString, QString> failureOf(const Answer &answer)
{
    if (answer.status >= 400) {
        return {answer.status == 404 ? u"notFound"_s : u"httpError"_s, QString::number(answer.status)};
    }
    switch (answer.error) {
    case QNetworkReply::HostNotFoundError:
    case QNetworkReply::TemporaryNetworkFailureError:
    case QNetworkReply::NetworkSessionFailedError:
        return {u"offline"_s, answer.errorString};
    case QNetworkReply::OperationCanceledError:
    case QNetworkReply::TimeoutError:
        return {u"notAnswering"_s, u"timeout"_s};
    default:
        return {u"notAnswering"_s, answer.errorString};
    }
}

bool noticeShown(const QString &name)
{
    QFile file(noticesPath());
    return file.open(QIODevice::ReadOnly) && file.readAll().split('\n').contains(name.toUtf8());
}

void markNotice(const QString &name)
{
    QFile file(noticesPath());
    QByteArray bytes;
    if (file.open(QIODevice::ReadOnly)) {
        bytes = file.readAll();
        file.close();
    }
    bytes += name.toUtf8() + '\n';
    QString error;
    if (!writeFileAtomically(noticesPath(), bytes, &error)) {
        say(u"notice not recorded: "_s + error);
    }
}

// Said once per account: the downloads are held on a metered connection
void notifyHeld(const QJsonObject &state)
{
    const auto fetched = fromIsoUtc(state.value("grid"_L1).toObject().value("fetched"_L1).toString());
    const QString body = fetched.isValid()
        ? i18nd("sparky-stereo-spaceweather",
                "Space weather updates are paused on this metered connection. The last data, from %1, is kept. "
                "They start again by themselves when the connection is not metered.",
                QLocale().toString(fetched.toLocalTime(), QLocale::ShortFormat))
        : i18nd("sparky-stereo-spaceweather",
                "Space weather updates are paused on this metered connection. Nothing has been downloaded yet. "
                "They start by themselves when the connection is not metered.");
    auto message = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                  u"org.freedesktop.Notifications"_s, u"Notify"_s);
    message << i18nd("sparky-stereo-spaceweather", "Space weather") << uint(0) << u"weather-clear-night"_s
            << i18nd("sparky-stereo-spaceweather", "Space weather paused") << body << QStringList() << QVariantMap() << int(-1);
    const auto reply = QDBusConnection::sessionBus().call(message, QDBus::Block, 3000);
    if (reply.type() == QDBusMessage::ErrorMessage) {
        say(u"the metered notice could not be shown: "_s + reply.errorMessage());
        return;
    }
    markNotice(u"metered"_s);
    say(u"said once: held on a metered connection"_s);
}

// With space weather off nothing of it repeats: the person's systemd stops the timer for this session (it starts again
// at the next login, or when the weather widgets or the Weather Icons page see space weather switched on). The reason
// is returned when it could not be stopped.
QString stopTimer()
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return bus.lastError().message().isEmpty() ? u"no session bus"_s : bus.lastError().message();
    }
    auto message = QDBusMessage::createMethodCall(u"org.freedesktop.systemd1"_s, u"/org/freedesktop/systemd1"_s,
                                                  u"org.freedesktop.systemd1.Manager"_s, u"StopUnit"_s);
    message << QString::fromLatin1(TimerUnit) << u"replace"_s;
    const auto reply = bus.call(message, QDBus::Block, 5000);
    return reply.type() == QDBusMessage::ErrorMessage ? reply.errorName() + u": "_s + reply.errorMessage() : QString();
}

// Said once per login: a marker in the login's runtime folder ($XDG_RUNTIME_DIR, which the person's systemd empties when
// their last session ends). Without that folder the line is said at every start, and says why.
bool firstThisLogin(const QString &name, QString *why)
{
    const auto runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (runtime.isEmpty()) {
        *why = u" (said at every start: XDG_RUNTIME_DIR is not set)"_s;
        return true;
    }
    const QString marker = runtime + u"/sparky-stereo-spaceweather/"_s + name;
    if (QFile::exists(marker)) {
        return false;
    }
    QString error;
    if (!writeFileAtomically(marker, QByteArray("said\n"), &error)) {
        *why = u" (said at every start: "_s + error + u')';
    }
    return true;
}

// Nothing of the timer's has anything to do (space weather off, or the refresh only on Update now): the person's systemd
// stops the timer for this session, said in one line; a timer that could not be stopped is said once per login
void stopTimerSaying(const QString &why)
{
    const auto error = stopTimer();
    if (error.isEmpty()) {
        say(why + u": nothing fetched; its timer is stopped for this session"_s);
        return;
    }
    QString note;
    if (firstThisLogin(u"timer-not-stopped"_s, &note)) {
        say(why + u": nothing fetched; its timer could not be stopped (%1), so it looks again in five minutes"_s.arg(error) + note);
    }
}

// The next download: the chosen interval, or five minutes (one timer tick) before the forecast's own time when that
// comes first, so the next forecast arrives before this one runs out; never sooner than five minutes after this
// request. A forecast that has already passed when it arrives is asked for again after the retry spacing that doubles
// from five minutes, never longer than the interval.
qint64 nextDelay(const Settings &settings, const QDateTime &current, const QDateTime &forecast, int passed)
{
    const qint64 interval = settings.intervalSeconds();
    if (passed > 0) {
        return std::min<qint64>(qint64(tickSeconds) << std::min(passed - 1, 10), interval);
    }
    qint64 delay = interval;
    if (forecast.isValid()) {
        delay = std::min<qint64>(delay, current.secsTo(forecast) - tickSeconds);
    }
    return std::max<qint64>(delay, tickSeconds);
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    app.setApplicationName(u"sparky-stereo-spaceweather"_s);
    app.setApplicationVersion(QStringLiteral(SPACEWEATHER_VERSION));
    KLocalizedString::setApplicationDomain("sparky-stereo-spaceweather");
    QCommandLineParser parser;
    parser.setApplicationDescription(u"Fetch NOAA's global aurora forecast for the weather widgets, when it is due."_s);
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption now(u"now"_s, u"Update now, as the Weather Icons page's button asks."_s);
    parser.addOption(now);
    parser.process(app);

    const auto settings = readSettings();
    const bool requested = parser.isSet(now) || QFile::exists(requestPath());
    QFile::remove(requestPath());
    if (!settings.anyOn()) {
        stopTimerSaying(u"space weather is off"_s);
        return 0;
    }
    if (settings.refresh == Refresh::Manual && !requested) {
        stopTimerSaying(u"space weather is updated only when Update now is pressed"_s);
        return 0;
    }

    auto state = readState();
    const auto previousAttempt = state.value("attempt"_L1).toObject();
    auto current = QDateTime::currentDateTimeUtc();
    // Two schedules: the aurora grid's own ("next") while the aurora is on, and the Sun's X-ray class every ten minutes
    // ("flareNext") while the Sun's activity is shown. Update now asks for both.
    const auto next = fromIsoUtc(state.value("next"_L1).toString());
    const auto flareNext = fromIsoUtc(state.value("flareNext"_L1).toString());
    const bool gridDue = settings.enabled && (requested || !next.isValid() || current >= next);
    const bool flareDue = settings.sunActive() && (requested || !flareNext.isValid() || current >= flareNext);
    if (!gridDue && !flareDue) {
        return 0;
    }

    const auto record = [&](const QString &result, const QString &detail) {
        QJsonObject attempt{{"time"_L1, isoUtc(current)}, {"result"_L1, result}, {"detail"_L1, detail}};
        state.insert("attempt"_L1, attempt);
        state.insert("version"_L1, 1);
        QString error;
        if (!writeState(state, &error)) {
            say(u"the state could not be written: "_s + error);
            return false;
        }
        return true;
    };

    const auto connection = readConnection();
    // Without NetworkManager on the system bus a metered connection cannot be seen: the downloads are not held, and the
    // page says so (the state's "networkManager")
    state.insert("networkManager"_L1, connection.known);
    if (!connection.known) {
        say(u"NetworkManager did not answer on the system bus: a metered connection cannot be seen, so nothing is held"_s);
    }
    if (connection.known && connection.metered && !settings.metered) {
        // Held: nothing is asked; the next tick looks at the connection again, so it starts again by itself
        if (previousAttempt.value("result"_L1).toString() != "held"_L1 || requested) {
            say(u"held: the connection is metered; nothing fetched"_s);
            record(u"held"_s, QString());
        }
        if (!noticeShown(u"metered"_s)) {
            notifyHeld(state);
        }
        return 0;
    }
    if (connection.known && connection.offline) {
        if (previousAttempt.value("result"_L1).toString() != "offline"_L1 || requested) {
            say(u"no network: nothing fetched"_s);
            record(u"offline"_s, u"NetworkManager"_s);
        }
        return 0;
    }
    // NOAA's one minute between requests guards requests only: a held or offline answer above sends none, so it is said
    // at once and never waits here
    const auto lastRequest = fromIsoUtc(state.value("lastRequest"_L1).toString());
    if (lastRequest.isValid() && lastRequest.secsTo(current) < floorSeconds) {
        if (!requested) {
            return 0;
        }
        const auto wait = floorSeconds - std::max<qint64>(0, lastRequest.secsTo(current));
        say(u"asked less than a minute after the last request: waiting %1 s"_s.arg(wait));
        QThread::sleep(std::chrono::seconds(wait));
        current = QDateTime::currentDateTimeUtc();
    }

    QNetworkProxyFactory::setUseSystemConfiguration(true);
    QNetworkAccessManager manager;
    manager.setAutoDeleteReplies(false);
    state.insert("lastRequest"_L1, isoUtc(current));

    // The aurora grid, when it is due
    QString result;
    QString detail;
    Answer answer;
    auto grid = state.value("grid"_L1).toObject();
    if (gridDue) {
        answer = get(manager, QUrl(QString::fromLatin1(AuroraAddress)), grid.value("etag"_L1).toString().toLatin1(),
                     grid.value("lastModified"_L1).toString().toLatin1());
        if (answer.error == QNetworkReply::NoError && answer.status == 304) {
            result = u"notModified"_s;
            grid.insert("checked"_L1, isoUtc(current));
        } else if (answer.error == QNetworkReply::NoError && answer.status == 200) {
            QString error;
            const auto parsed = parseOvation(answer.body, &error);
            if (!parsed.isValid()) {
                result = u"badData"_s;
                detail = error;
            } else if (!writeCachedGrid(parsed, &error)) {
                result = u"cacheError"_s;
                detail = error;
            } else {
                result = u"ok"_s;
                grid = QJsonObject{{"observation"_L1, isoUtc(parsed.observation)}, {"forecast"_L1, isoUtc(parsed.forecast)},
                                   {"fetched"_L1, isoUtc(current)}, {"checked"_L1, isoUtc(current)},
                                   {"etag"_L1, QString::fromLatin1(answer.etag)},
                                   {"lastModified"_L1, QString::fromLatin1(answer.lastModified)}, {"bytes"_L1, answer.body.size()}};
            }
        } else {
            std::tie(result, detail) = failureOf(answer);
        }
        state.insert("grid"_L1, grid);
    }
    const bool gridOk = gridDue && (result == "ok"_L1 || result == "notModified"_L1);

    // The Sun's X-ray class: on its own schedule every ten minutes while the Sun's activity is shown, apart from the
    // grid's; with each aurora download (the tooltip's line) while only the aurora is on. Under 1 KB; NOAA's file changes
    // every minute, so the answer is a new one each time.
    if (flareDue || (gridOk && !settings.sunActive())) {
        auto flare = state.value("flare"_L1).toObject();
        const auto flareAnswer = get(manager, QUrl(QString::fromLatin1(FlareAddress)), flare.value("etag"_L1).toString().toLatin1(),
                                     flare.value("lastModified"_L1).toString().toLatin1());
        QString flareResult;
        QString flareDetail;
        if (flareAnswer.error == QNetworkReply::NoError && flareAnswer.status == 200) {
            const auto first = QJsonDocument::fromJson(flareAnswer.body).array().first().toObject();
            const auto cls = first.value("current_class"_L1).toString();
            const auto time = fromIsoUtc(first.value("time_tag"_L1).toString());
            static const QRegularExpression valid(u"^[ABCMX][0-9]+(\\.[0-9])?$"_s);
            if (valid.match(cls).hasMatch() && time.isValid()) {
                flareResult = u"ok"_s;
                flare = QJsonObject{{"class"_L1, cls}, {"time"_L1, isoUtc(time)}, {"fetched"_L1, isoUtc(current)},
                                    {"checked"_L1, isoUtc(current)}, {"etag"_L1, QString::fromLatin1(flareAnswer.etag)},
                                    {"lastModified"_L1, QString::fromLatin1(flareAnswer.lastModified)}};
            } else {
                flareResult = u"badData"_s;
                say(u"the X-ray class could not be read"_s);
            }
        } else if (flareAnswer.error == QNetworkReply::NoError && flareAnswer.status == 304) {
            flareResult = u"notModified"_s;
            flare.insert("checked"_L1, isoUtc(current));
        } else {
            std::tie(flareResult, flareDetail) = failureOf(flareAnswer);
            say(u"the X-ray class was not fetched: "_s + flareResult + u' ' + flareDetail);
        }
        state.insert("flare"_L1, flare);
        state.insert("flareAttempt"_L1, QJsonObject{{"time"_L1, isoUtc(current)}, {"result"_L1, flareResult}, {"detail"_L1, flareDetail}});
        if (!gridDue) {
            say(u"X-ray class: %1 %2 (HTTP %3, %4 bytes)"_s.arg(flareResult, flare.value("class"_L1).toString())
                    .arg(flareAnswer.status)
                    .arg(flareAnswer.body.size()));
        }
    }
    if (settings.sunActive() && settings.refresh != Refresh::Manual) {
        if (flareDue) {
            state.insert("flareNext"_L1, isoUtc(current.addSecs(FlareEverySeconds)));
        }
    } else {
        state.remove("flareNext"_L1);
    }

    if (!gridDue) {
        // A hold or no network recorded earlier is over now that a request went out: the page stops saying "Paused"
        const auto before = previousAttempt.value("result"_L1).toString();
        if (before == "held"_L1 || before == "offline"_L1) {
            return record(u"resumed"_s, QString()) ? 0 : 1;
        }
        QString error;
        if (!writeState(state, &error)) {
            say(u"the state could not be written: "_s + error);
            return 1;
        }
        return 0;
    }

    const bool failed = !gridOk;
    int failures = failed ? state.value("failures"_L1).toInt() + 1 : 0;
    state.insert("failures"_L1, failures);
    if (settings.refresh != Refresh::Manual) {
        const int interval = settings.intervalSeconds();
        qint64 delay;
        if (failed) {
            // A retry spacing that doubles from five minutes, never longer than the chosen refresh
            delay = std::min<qint64>(qint64(tickSeconds) << std::min(failures - 1, 10), interval);
        } else {
            const auto forecast = fromIsoUtc(grid.value("forecast"_L1).toString());
            const int passed = forecast.isValid() && forecast <= current ? state.value("passedForecasts"_L1).toInt() + 1 : 0;
            state.insert("passedForecasts"_L1, passed);
            delay = nextDelay(settings, current, forecast, passed);
            if (passed > 0) {
                say(u"the forecast, for %1, had already passed when it arrived: asked again in %2 minutes"_s.arg(isoUtc(forecast)).arg(delay / 60));
            }
        }
        state.insert("next"_L1, isoUtc(current.addSecs(delay)));
    } else {
        state.remove("next"_L1);
    }
    say(u"aurora forecast: %1 %2 (HTTP %3, %4 bytes)"_s.arg(result, detail).arg(answer.status).arg(answer.body.size()));
    return record(result, detail) ? 0 : 1;
}
