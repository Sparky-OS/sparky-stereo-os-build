// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
// The grid, the lookup and the condition, against the study's NOAA sample of 2026-12-15 02:34 UTC
#include "../src/core.h"
#include "../src/qml/spaceweatheritems.h"

#include <KConfig>
#include <KConfigGroup>

#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QTest>

#include <cmath>
#include <memory>

using namespace SpaceWeather;
using namespace Qt::StringLiterals;

namespace
{
struct PublicPlace {
    const char *name;
    double latitude;
    double longitude;
};
// Published coordinates of public places, as the study used them
constexpr PublicPlace tromso{"Tromso", 69.6492, 18.9553};
constexpr PublicPlace reykjavik{"Reykjavik", 64.1466, -21.9426};
constexpr PublicPlace brasilia{"Brasilia", -15.7939, -47.8828};
constexpr PublicPlace ushuaia{"Ushuaia", -54.8019, -68.3030};
constexpr PublicPlace fairbanks{"Fairbanks", 64.8378, -147.7164};
}

class SpaceWeatherTest : public QObject
{
    Q_OBJECT

    Grid sample()
    {
        QFile file(QStringLiteral(FIXTURES "/ovation-aurora-2026-12-15T0234Z.json"));
        if (!file.open(QIODevice::ReadOnly)) {
            return {};
        }
        QString error;
        return parseOvation(file.readAll(), &error);
    }

    void settings(const QMap<QString, QString> &weather, const QMap<QString, QString> &space)
    {
        const auto path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/sparky-stereo-weatherrc"_s;
        QFile::remove(path);
        KConfig config(path, KConfig::SimpleConfig);
        KConfigGroup w(&config, u"Weather"_s);
        for (auto it = weather.cbegin(); it != weather.cend(); ++it) {
            w.writeEntry(it.key(), it.value());
        }
        KConfigGroup s(&config, u"SpaceWeather"_s);
        for (auto it = space.cbegin(); it != space.cend(); ++it) {
            s.writeEntry(it.key(), it.value());
        }
        QVERIFY(config.sync());
    }

    void cache(Grid grid, int forecastMinutesFromNow)
    {
        const auto now = QDateTime::currentDateTimeUtc();
        grid.observation = now.addSecs(-10 * 60);
        grid.forecast = now.addSecs(forecastMinutesFromNow * 60);
        QString error;
        QVERIFY2(writeCachedGrid(grid, &error), qPrintable(error));
    }

    bool auroraAt(const PublicPlace &place, const QString &condition)
    {
        Backend::instance()->reload();
        Place item;
        item.setLatitude(place.latitude);
        item.setLongitude(place.longitude);
        item.setConditionIcon(condition);
        return item.aurora();
    }

private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        QDir(cacheDirectory()).removeRecursively();
        QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedKingdom));
    }

    void parsesTheSample()
    {
        const auto grid = sample();
        QVERIFY(grid.isValid());
        QCOMPARE(grid.cells.size(), 65160);
        QCOMPARE(grid.observation, QDateTime(QDate(2026, 12, 15), QTime(2, 25), QTimeZone::UTC));
        QCOMPARE(grid.forecast, QDateTime(QDate(2026, 12, 15), QTime(3, 27), QTimeZone::UTC));
        // The study's readings of the same file (STUDY.md section 3): blended values
        QCOMPARE(qRound(grid.valueAt(tromso.latitude, tromso.longitude) * 10), 104);
        QCOMPARE(qRound(grid.valueAt(reykjavik.latitude, reykjavik.longitude)), 17);
        QCOMPARE(qRound(grid.valueAt(fairbanks.latitude, fairbanks.longitude)), 3);
        QCOMPARE(qRound(grid.valueAt(ushuaia.latitude, ushuaia.longitude)), 1);
        QCOMPARE(qRound(grid.valueAt(brasilia.latitude, brasilia.longitude)), 0);
        // Longitude east and west of 0 are the same cells
        QCOMPARE(grid.valueAt(70, -1), grid.valueAt(70, 359));
        QCOMPARE(grid.valueAt(70, 359.5), (grid.valueAt(70, 359) + grid.valueAt(70, 0)) / 2);
        QVERIFY(std::isnan(grid.valueAt(std::nan(""), 0)));
    }

    void refusesBadData()
    {
        QString error;
        QVERIFY(!parseOvation("{}", &error).isValid());
        QVERIFY(error.contains(u"Observation Time"_s));
        QVERIFY(!parseOvation(R"({"Observation Time":"2026-12-15T02:25:00Z","Forecast Time":"2026-12-15T03:27:00Z","coordinates":[[0,0,1]]})", &error).isValid());
        QVERIFY(error.contains(u"65160"_s));
        QVERIFY(!parseOvation("<html>404</html>", &error).isValid());
    }

    void keepsTheCacheCompact()
    {
        cache(sample(), 50);
        QCOMPARE(QFileInfo(gridPath()).size(), 4 + 16 + 65160);
        const auto read = readCachedGrid();
        QVERIFY(read.isValid());
        QCOMPARE(read.cells, sample().cells);
    }

    void conditionNames()
    {
        QVERIFY(isDarkClearCondition(u"weather-clear-night"_s));
        QVERIFY(isDarkClearCondition(u"weather-few-clouds-night-symbolic"_s));
        QVERIFY(!isDarkClearCondition(u"weather-clouds-night"_s));
        QVERIFY(!isDarkClearCondition(u"weather-clear"_s));
        QVERIFY(!isDarkClearCondition(u"weather-snow-scattered-night"_s));
    }

    void auroraRows()
    {
        const auto real = QMap<QString, QString>{{u"Look"_s, u"RealWeather"_s}};
        cache(sample(), 50);
        settings(real, {});
        // E1: a place inside the oval, at night, clear sky, the default level (10): the aurora, north
        QVERIFY(auroraAt(tromso, u"weather-clear-night"_s));
        QVERIFY(auroraAt(reykjavik, u"weather-few-clouds-night"_s));
        {
            Backend::instance()->reload();
            Place item;
            item.setLatitude(tromso.latitude);
            item.setLongitude(tromso.longitude);
            item.setConditionIcon(u"weather-clear-night-symbolic"_s);
            QCOMPARE(item.iconName(), u"weather-aurora-symbolic"_s);
            QCOMPARE(item.iconFor(u"weather-clear-night"_s), u"weather-aurora"_s);
            QVERIFY(item.toolTip().startsWith(u"Aurora likely over this place around"_s));
            QVERIFY(item.toolTip().contains(u"10 %"_s));
            QVERIFY(item.toolTip().contains(u"B3.5"_s) || !QFile::exists(statePath()));
        }
        // E2: by day, under cloud, below the chosen level, the option off, another look
        QVERIFY(!auroraAt(tromso, u"weather-clear"_s));
        QVERIFY(!auroraAt(tromso, u"weather-clouds-night"_s));
        QVERIFY(!auroraAt(tromso, u"weather-overcast"_s));
        settings(real, {{u"Level"_s, u"50"_s}});
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        QVERIFY(!auroraAt(reykjavik, u"weather-clear-night"_s));
        settings(real, {{u"Enabled"_s, u"false"_s}});
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        settings({{u"Look"_s, u"Photoreal"_s}}, {});
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        settings({{u"Look"_s, u"Auto"_s}, {u"HardwareLook"_s, u"Photoreal"_s}}, {});
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        settings({{u"Look"_s, u"Auto"_s}, {u"HardwareLook"_s, u"RealWeather"_s}}, {});
        QVERIFY(auroraAt(tromso, u"weather-clear-night"_s));
        // The person's switch wins over the look's default, in each of the three looks
        for (const auto &look : {u"Vector"_s, u"Photoreal"_s}) {
            settings({{u"Look"_s, look}}, {{u"Enabled"_s, u"true"_s}});
            QVERIFY(auroraAt(tromso, u"weather-clear-night"_s));
        }
        // The person's icon theme has no aurora model: never asked for
        settings({{u"Look"_s, u"IconTheme"_s}}, {{u"Enabled"_s, u"true"_s}});
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        Status status;
        QVERIFY(status.reason().contains(u"no aurora is shown"_s));
        // E3: outside the oval, never
        settings(real, {});
        QVERIFY(!auroraAt(brasilia, u"weather-clear-night"_s));
        // E4: the south, with a grid that has a southern value at Ushuaia
        QVERIFY(!auroraAt(ushuaia, u"weather-clear-night"_s));
        auto south = sample();
        for (int lat : {-55, -54}) {
            for (int lon : {291, 292}) {
                south.cells[(lat + 90) * GridLongitudes + lon] = char(40);
            }
        }
        cache(south, 50);
        QVERIFY(auroraAt(ushuaia, u"weather-clear-night"_s));
        QVERIFY(!auroraAt(ushuaia, u"weather-clear"_s));
        // The forecast's own validity: once its Forecast Time has passed, no aurora
        cache(sample(), -1);
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        QVERIFY(Status().reason().contains(u"which has passed"_s));
        // No data at all
        QFile::remove(gridPath());
        QVERIFY(!auroraAt(tromso, u"weather-clear-night"_s));
        QVERIFY(!auroraAt({"nowhere", std::nan(""), std::nan("")}, u"weather-clear-night"_s));
    }

    // The Sun's activity in the clear-day icon (queue row 857, continuation 3): the class and its age decide the state
    void sunStates()
    {
        const auto real = QMap<QString, QString>{{u"Look"_s, u"RealWeather"_s}};
        const auto flare = [](const QString &cls, int minutesOld) {
            const auto now = QDateTime::currentDateTimeUtc();
            QJsonObject state{{u"flare"_s, QJsonObject{{u"class"_s, cls}, {u"time"_s, isoUtc(now.addSecs(-minutesOld * 60))},
                                                       {u"fetched"_s, isoUtc(now)}}}};
            QString error;
            QVERIFY(writeState(state, &error));
        };
        const auto at = [](const QString &condition) {
            Backend::instance()->reload();
            auto *item = new Place;
            item->setLatitude(brasilia.latitude);
            item->setLongitude(brasilia.longitude);
            item->setConditionIcon(condition);
            return std::unique_ptr<Place>(item);
        };
        settings(real, {});
        flare(u"B3.5"_s, 2);
        auto item = at(u"weather-clear"_s);
        QCOMPARE(item->sunState(), QString());
        QCOMPARE(item->iconName(), u"weather-clear"_s);
        QVERIFY(!item->replaced());
        QVERIFY(item->toolTip().contains(u"The Sun is quiet: X-ray class B3.5"_s));
        flare(u"C1.2"_s, 2);
        item = at(u"weather-clear"_s);
        QCOMPARE(item->sunState(), u"active"_s);
        QCOMPARE(item->iconName(), u"weather-clear-active"_s);
        QVERIFY(item->replaced());
        QVERIFY(item->toolTip().contains(u"The Sun is active: X-ray class C1.2"_s));
        flare(u"M2.0"_s, 5);
        item = at(u"weather-clear"_s);
        QCOMPARE(item->iconName(), u"weather-clear-flaring"_s);
        QVERIFY(item->toolTip().contains(u"The Sun is flaring: X-ray class M2.0"_s));
        // the panel: the colour panel icon reads the state's colour pair; the one-colour one keeps the look's own
        QCOMPARE(item->iconFor(u"weather-clear-symbolic"_s), u"weather-clear-flaring-symbolic"_s);
        QCOMPARE(item->iconFor(u"weather-few-clouds"_s), u"weather-few-clouds"_s);
        flare(u"X1.1"_s, 15);
        QCOMPARE(at(u"weather-clear"_s)->sunState(), u"flaring"_s);
        // sixteen minutes old: never flaring
        flare(u"M2.0"_s, 16);
        item = at(u"weather-clear"_s);
        QCOMPARE(item->sunState(), u"active"_s);
        QVERIFY(item->toolTip().contains(u"The Sun is active: X-ray class M2.0"_s));
        // older than the chosen refresh plus ten minutes: the ordinary sun, the class still said with its time
        flare(u"M2.0"_s, 69);
        QCOMPARE(at(u"weather-clear"_s)->sunState(), u"active"_s);
        flare(u"M2.0"_s, 71);
        item = at(u"weather-clear"_s);
        QCOMPARE(item->sunState(), QString());
        QCOMPARE(item->iconName(), u"weather-clear"_s);
        QVERIFY(item->toolTip().contains(u"The Sun's X-ray class at"_s));
        settings(real, {{u"Refresh"_s, u"Quarter"_s}});
        flare(u"C1.2"_s, 24);
        QCOMPARE(at(u"weather-clear"_s)->sunState(), u"active"_s);
        flare(u"C1.2"_s, 26);
        QCOMPARE(at(u"weather-clear"_s)->sunState(), QString());
        settings(real, {{u"Refresh"_s, u"Manual"_s}});
        flare(u"C1.2"_s, 69);
        QCOMPARE(at(u"weather-clear"_s)->sunState(), u"active"_s);
        // by night the night icon, whatever the class
        settings(real, {});
        flare(u"M2.0"_s, 2);
        item = at(u"weather-clear-night"_s);
        QCOMPARE(item->sunState(), QString());
        QCOMPARE(item->iconName(), u"weather-clear-night"_s);
        // only the clear-day icon
        QCOMPARE(at(u"weather-few-clouds"_s)->iconName(), u"weather-few-clouds"_s);
        // the one-colour panel icon
        settings({{u"Look"_s, u"RealWeather"_s}, {u"PanelIcon"_s, u"OneColour"_s}}, {});
        item = at(u"weather-clear"_s);
        QCOMPARE(item->iconName(), u"weather-clear-flaring"_s);
        QCOMPARE(item->iconFor(u"weather-clear-symbolic"_s), u"weather-clear-symbolic"_s);
        // the switch off; another look (the switch follows the look; the person's choice wins, but the look has no states)
        settings(real, {{u"Sun"_s, u"false"_s}});
        QCOMPARE(at(u"weather-clear"_s)->iconName(), u"weather-clear"_s);
        settings({{u"Look"_s, u"Photoreal"_s}}, {});
        QVERIFY(!readSettings().sun);
        QCOMPARE(at(u"weather-clear"_s)->iconName(), u"weather-clear"_s);
        settings({{u"Look"_s, u"Photoreal"_s}}, {{u"Sun"_s, u"true"_s}});
        QVERIFY(readSettings().sun);
        QCOMPARE(at(u"weather-clear"_s)->iconName(), u"weather-clear"_s);
        QVERIFY(Status().reason().contains(u"only in the Sparky Stereo Real Weather look"_s));
        QVERIFY(!readSettings().sunActive());
        QVERIFY(!readSettings().anyOn());
        // no class at all: the ordinary sun, no line
        QFile::remove(statePath());
        settings(real, {});
        item = at(u"weather-clear"_s);
        QCOMPARE(item->iconName(), u"weather-clear"_s);
        QVERIFY(item->toolTip().isEmpty());
    }

    void statusSentences()
    {
        settings({{u"Look"_s, u"RealWeather"_s}}, {});
        cache(sample(), 50);
        const auto now = QDateTime::currentDateTimeUtc();
        const auto write = [&](const QString &result, const QString &detail) {
            QJsonObject state{{u"grid"_s, QJsonObject{{u"fetched"_s, isoUtc(now)}, {u"checked"_s, isoUtc(now)}}},
                              {u"next"_s, isoUtc(now.addSecs(3600))},
                              {u"attempt"_s, QJsonObject{{u"time"_s, isoUtc(now)}, {u"result"_s, result}, {u"detail"_s, detail}}}};
            QString error;
            QVERIFY(writeState(state, &error));
            Backend::instance()->reload();
        };
        write(u"ok"_s, {});
        Status status;
        QVERIFY(status.text().startsWith(u"Updated "_s));
        QVERIFY(status.text().contains(u"next about"_s));
        QVERIFY(status.reason().isEmpty());
        write(u"held"_s, {});
        QVERIFY(status.reason().startsWith(u"Paused: this connection is metered."_s));
        QVERIFY(status.reason().contains(u"is kept"_s));
        write(u"offline"_s, u"NetworkManager"_s);
        QVERIFY(status.reason().startsWith(u"No network"_s));
        write(u"notAnswering"_s, u"timeout"_s);
        QVERIFY(status.reason().contains(u"did not answer in time"_s));
        write(u"notAnswering"_s, u"Connection closed"_s);
        QVERIFY(status.reason().contains(u"(Connection closed)"_s));
        write(u"notFound"_s, u"404"_s);
        QVERIFY(status.reason().contains(u"HTTP 404"_s));
        settings({{u"Look"_s, u"RealWeather"_s}}, {{u"Refresh"_s, u"Manual"_s}});
        Backend::instance()->reload();
        QVERIFY(status.text().contains(u"only when you press Update now"_s));
        settings({{u"Look"_s, u"Photoreal"_s}}, {});
        Backend::instance()->reload();
        QVERIFY(!status.enabled());
        QVERIFY(status.text().contains(u"nothing is downloaded"_s));
    }
};

QTEST_GUILESS_MAIN(SpaceWeatherTest)
#include "tst_spaceweather.moc"
