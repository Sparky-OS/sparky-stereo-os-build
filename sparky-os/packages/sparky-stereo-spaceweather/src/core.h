// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QJsonObject>
#include <QString>

namespace SpaceWeather
{
// NOAA SWPC's global OVATION grid: 360 longitudes (0 to 359 east) by 181 latitudes (-90 to 90), one degree
inline constexpr int GridLongitudes = 360;
inline constexpr int GridLatitudes = 181;
inline constexpr int GridCells = GridLongitudes * GridLatitudes;

inline constexpr auto AuroraAddress = "https://services.swpc.noaa.gov/json/ovation_aurora_latest.json";
inline constexpr auto FlareAddress = "https://services.swpc.noaa.gov/json/goes/primary/xray-flares-latest.json";

// The person's systemd units: the service downloads when due, the timer looks every five minutes while space weather is on
inline constexpr auto ServiceUnit = "sparky-stereo-spaceweather.service";
inline constexpr auto TimerUnit = "sparky-stereo-spaceweather.timer";

QString cacheDirectory();
QString gridPath();
QString statePath();
QString requestPath();
QString noticesPath();

enum class Refresh { Hourly, Quarter, Manual };

struct Settings {
    bool enabled = false; // effective value: the person's switch, or on for the Real Weather look
    bool explicitSwitch = false;
    QString look; // effective look: Vector, Photoreal, RealWeather, IconTheme or empty
    int level = 10;
    bool metered = false; // also download on a metered connection
    Refresh refresh = Refresh::Hourly;

    bool lookHasAurora() const;
    int intervalSeconds() const;
};

// The settings as KConfig's cascade gives them (/etc/xdg, then the person's file)
Settings readSettings();

struct Grid {
    QDateTime observation;
    QDateTime forecast;
    QByteArray cells; // GridCells bytes, latitude rows from -90, longitudes from 0 east
    bool isValid() const;
    // The place's own cell, blended from the four around it, longitude wrapped at 360
    double valueAt(double latitude, double longitude) const;
};

// Reads NOAA's JSON; on failure returns an invalid grid and the reason in error
Grid parseOvation(const QByteArray &json, QString *error);
Grid readCachedGrid();
bool writeCachedGrid(const Grid &grid, QString *error);

QJsonObject readState();
bool writeState(const QJsonObject &state, QString *error);
bool writeFileAtomically(const QString &path, const QByteArray &bytes, QString *error);

QString isoUtc(const QDateTime &time);
QDateTime fromIsoUtc(const QString &text);

// A condition name that says the place is dark and the sky is clear or lightly clouded
bool isDarkClearCondition(const QString &conditionIcon);
}
