// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
#include "core.h"

#include <KConfig>
#include <KConfigGroup>

#include <QDataStream>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSaveFile>
#include <QStandardPaths>

#include <QTimeZone>

#include <algorithm>
#include <cmath>

namespace SpaceWeather
{
namespace
{
const QByteArray gridMagic("SWG1");
const QString configName = QStringLiteral("sparky-stereo-weatherrc");

QString entry(const KConfigGroup &group, const char *key, const QString &fallback, const QStringList &valid)
{
    const auto value = group.readEntry(key, fallback);
    return valid.contains(value) ? value : fallback;
}
}

QString cacheDirectory()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/sparky-stereo-spaceweather");
}

QString gridPath()
{
    return cacheDirectory() + QStringLiteral("/aurora.grid");
}

QString statePath()
{
    return cacheDirectory() + QStringLiteral("/state.json");
}

QString requestPath()
{
    return cacheDirectory() + QStringLiteral("/update-now");
}

QString noticesPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/sparky-stereo-spaceweather/notices");
}

bool Settings::lookHasAurora() const
{
    return look == QLatin1String("Vector") || look == QLatin1String("Photoreal") || look == QLatin1String("RealWeather");
}

bool Settings::lookHasSunStates() const
{
    return look == QLatin1String("RealWeather");
}

int Settings::sunShownForSeconds() const
{
    return (refresh == Refresh::Manual ? 60 * 60 : intervalSeconds()) + 10 * 60;
}

SunState sunStateOf(const QString &xrayClass, const QDateTime &classTime, const Settings &settings, const QDateTime &now)
{
    if (xrayClass.isEmpty() || !classTime.isValid()) {
        return SunState::None;
    }
    const qint64 age = std::max<qint64>(0, classTime.secsTo(now));
    if (age > settings.sunShownForSeconds()) {
        return SunState::None;
    }
    switch (xrayClass.at(0).toLatin1()) {
    case 'M':
    case 'X':
        return age <= FlaringForSeconds ? SunState::Flaring : SunState::Active;
    case 'C':
        return SunState::Active;
    case 'A':
    case 'B':
        return SunState::Quiet;
    default:
        return SunState::None;
    }
}

int Settings::intervalSeconds() const
{
    switch (refresh) {
    case Refresh::Quarter:
        return 15 * 60;
    case Refresh::Manual:
        return 0;
    case Refresh::Hourly:
        break;
    }
    return 60 * 60;
}

Settings readSettings()
{
    const KConfig config(configName, KConfig::NoGlobals);
    const KConfigGroup weather(&config, QStringLiteral("Weather"));
    const KConfigGroup space(&config, QStringLiteral("SpaceWeather"));
    Settings settings;
    settings.look = entry(weather, "Look", QStringLiteral("Auto"),
                          {QStringLiteral("Auto"), QStringLiteral("IconTheme"), QStringLiteral("Vector"), QStringLiteral("Photoreal"),
                           QStringLiteral("RealWeather")});
    if (settings.look == QLatin1String("Auto")) {
        settings.look = entry(weather, "HardwareLook", QString(), {QStringLiteral("Photoreal"), QStringLiteral("RealWeather")});
    }
    settings.panelColour = entry(weather, "PanelIcon", QStringLiteral("Colour"), {QStringLiteral("Colour"), QStringLiteral("OneColour")})
        == QLatin1String("Colour");
    const auto enabled = entry(space, "Enabled", QString(), {QStringLiteral("true"), QStringLiteral("false")});
    settings.explicitSwitch = !enabled.isEmpty();
    settings.enabled = settings.explicitSwitch ? enabled == QLatin1String("true") : settings.look == QLatin1String("RealWeather");
    // the Sun's switch follows the look as the aurora's does; the person's choice wins
    const auto sun = entry(space, "Sun", QString(), {QStringLiteral("true"), QStringLiteral("false")});
    settings.sunExplicit = !sun.isEmpty();
    settings.sun = settings.sunExplicit ? sun == QLatin1String("true") : settings.look == QLatin1String("RealWeather");
    settings.level = entry(space, "Level", QStringLiteral("10"), {QStringLiteral("10"), QStringLiteral("50"), QStringLiteral("90")}).toInt();
    settings.metered = entry(space, "Metered", QStringLiteral("false"), {QStringLiteral("true"), QStringLiteral("false")}) == QLatin1String("true");
    const auto refresh = entry(space, "Refresh", QStringLiteral("Hourly"), {QStringLiteral("Hourly"), QStringLiteral("Quarter"), QStringLiteral("Manual")});
    settings.refresh = refresh == QLatin1String("Quarter") ? Refresh::Quarter : refresh == QLatin1String("Manual") ? Refresh::Manual : Refresh::Hourly;
    return settings;
}

bool Grid::isValid() const
{
    return cells.size() == GridCells && observation.isValid() && forecast.isValid();
}

double Grid::valueAt(double latitude, double longitude) const
{
    if (cells.size() != GridCells || std::isnan(latitude) || std::isnan(longitude)) {
        return std::nan("");
    }
    const auto cell = [this](int lat, int lon) {
        return double(quint8(cells[(lat + 90) * GridLongitudes + lon]));
    };
    double east = std::fmod(longitude, 360.0);
    if (east < 0) {
        east += 360.0;
    }
    const double lat = std::clamp(latitude, -90.0, 90.0);
    const int lon0 = int(std::floor(east)) % GridLongitudes;
    const int lon1 = (lon0 + 1) % GridLongitudes;
    const double fl = east - std::floor(east);
    const int lat0 = std::min(int(std::floor(lat)), 90);
    const int lat1 = std::min(lat0 + 1, 90);
    const double fa = lat - lat0;
    return cell(lat0, lon0) * (1 - fl) * (1 - fa) + cell(lat0, lon1) * fl * (1 - fa) + cell(lat1, lon0) * (1 - fl) * fa
        + cell(lat1, lon1) * fl * fa;
}

Grid parseOvation(const QByteArray &json, QString *error)
{
    QJsonParseError parseError;
    const auto document = QJsonDocument::fromJson(json, &parseError);
    if (!document.isObject()) {
        *error = QStringLiteral("not a JSON object: ") + parseError.errorString();
        return {};
    }
    const auto object = document.object();
    Grid grid;
    grid.observation = fromIsoUtc(object.value(QLatin1String("Observation Time")).toString());
    grid.forecast = fromIsoUtc(object.value(QLatin1String("Forecast Time")).toString());
    if (!grid.observation.isValid() || !grid.forecast.isValid()) {
        *error = QStringLiteral("no Observation Time or Forecast Time");
        return {};
    }
    const auto points = object.value(QLatin1String("coordinates")).toArray();
    if (points.size() != GridCells) {
        *error = QStringLiteral("%1 points, %2 expected").arg(points.size()).arg(GridCells);
        return {};
    }
    QByteArray cells(GridCells, '\0');
    QByteArray seen(GridCells, '\0');
    for (const auto &value : points) {
        const auto point = value.toArray();
        if (point.size() != 3 || !point[0].isDouble() || !point[1].isDouble() || !point[2].isDouble()) {
            *error = QStringLiteral("a point is not [longitude, latitude, aurora]");
            return {};
        }
        const double lon = point[0].toDouble();
        const double lat = point[1].toDouble();
        const double aurora = point[2].toDouble();
        if (lon != std::floor(lon) || lat != std::floor(lat) || lon < 0 || lon >= GridLongitudes || lat < -90 || lat > 90 || aurora < 0
            || aurora > 255) {
            *error = QStringLiteral("a point is outside the one-degree grid or its value outside 0 to 255");
            return {};
        }
        const int index = (int(lat) + 90) * GridLongitudes + int(lon);
        if (seen[index]) {
            *error = QStringLiteral("a point is given twice");
            return {};
        }
        seen[index] = 1;
        cells[index] = char(quint8(std::lround(aurora)));
    }
    grid.cells = cells;
    return grid;
}

Grid readCachedGrid()
{
    QFile file(gridPath());
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    const auto bytes = file.readAll();
    if (bytes.size() != 4 + 16 + GridCells || !bytes.startsWith(gridMagic)) {
        return {};
    }
    QDataStream stream(bytes.mid(4, 16));
    stream.setByteOrder(QDataStream::LittleEndian);
    qint64 observation = 0;
    qint64 forecast = 0;
    stream >> observation >> forecast;
    Grid grid;
    grid.observation = QDateTime::fromSecsSinceEpoch(observation, QTimeZone::UTC);
    grid.forecast = QDateTime::fromSecsSinceEpoch(forecast, QTimeZone::UTC);
    grid.cells = bytes.mid(20);
    return grid;
}

bool writeCachedGrid(const Grid &grid, QString *error)
{
    QByteArray bytes = gridMagic;
    QByteArray times;
    QDataStream stream(&times, QIODevice::WriteOnly);
    stream.setByteOrder(QDataStream::LittleEndian);
    stream << qint64(grid.observation.toSecsSinceEpoch()) << qint64(grid.forecast.toSecsSinceEpoch());
    bytes += times + grid.cells;
    return writeFileAtomically(gridPath(), bytes, error);
}

QJsonObject readState()
{
    QFile file(statePath());
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QJsonDocument::fromJson(file.readAll()).object();
}

bool writeState(const QJsonObject &state, QString *error)
{
    return writeFileAtomically(statePath(), QJsonDocument(state).toJson(QJsonDocument::Indented), error);
}

bool writeFileAtomically(const QString &path, const QByteArray &bytes, QString *error)
{
    if (!QDir().mkpath(QFileInfo(path).absolutePath())) {
        *error = QStringLiteral("cannot create ") + QFileInfo(path).absolutePath();
        return false;
    }
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit()) {
        *error = path + QStringLiteral(": ") + file.errorString();
        return false;
    }
    return true;
}

QString isoUtc(const QDateTime &time)
{
    return time.isValid() ? time.toUTC().toString(Qt::ISODate) : QString();
}

QDateTime fromIsoUtc(const QString &text)
{
    auto time = QDateTime::fromString(text, Qt::ISODate);
    if (time.isValid() && time.timeSpec() == Qt::LocalTime && !text.endsWith(QLatin1Char('Z'))) {
        return {};
    }
    return time.toUTC();
}

bool isDarkClearCondition(const QString &conditionIcon)
{
    QString name = conditionIcon;
    if (name.endsWith(QLatin1String("-symbolic"))) {
        name.chop(9);
    }
    return name == QLatin1String("weather-clear-night") || name == QLatin1String("weather-few-clouds-night");
}
}
