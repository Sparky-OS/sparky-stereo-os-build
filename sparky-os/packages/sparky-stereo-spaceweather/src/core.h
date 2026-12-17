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

// The Sun's X-ray class is asked for every ten minutes while the Sun's activity is shown (queue row 857, continuation 3)
inline constexpr int FlareEverySeconds = 10 * 60;
// A class older than this is never shown as flaring
inline constexpr int FlaringForSeconds = 15 * 60;

struct Settings {
    bool enabled = false; // the aurora: the person's switch, or on for the Real Weather look
    bool explicitSwitch = false;
    bool sun = false; // the Sun's activity in the clear-day icon: the person's switch, or on for the Real Weather look
    bool sunExplicit = false;
    QString look; // effective look: Vector, Photoreal, RealWeather, IconTheme or empty
    bool panelColour = true; // [Weather] PanelIcon: Colour (the engine strips -symbolic) or OneColour
    int level = 10;
    bool metered = false; // also download on a metered connection
    Refresh refresh = Refresh::Hourly;

    bool lookHasAurora() const;
    // Only the Sparky Stereo Real Weather look has the Sun's states (weather-clear-active and weather-clear-flaring)
    bool lookHasSunStates() const;
    // The Sun's states can be shown: the switch is on and the look has them. Only then is the X-ray class asked for on
    // its own schedule (a look without the states would download every ten minutes for nothing)
    bool sunActive() const { return sun && lookHasSunStates(); }
    // Anything of space weather is on: the service has work
    bool anyOn() const { return enabled || sunActive(); }
    int intervalSeconds() const;
    // A class older than this is not shown at all: the chosen refresh plus ten minutes (Manual counts as an hour)
    int sunShownForSeconds() const;
};

// The Sun's state from NOAA's current X-ray class: below C quiet, C active, M and X flaring (M1 is where NOAA's radio
// blackout scale starts). Flaring only while the class is at most 15 minutes old, then active; not shown at all once it
// is older than the chosen refresh plus ten minutes, or when there is no class.
enum class SunState { None, Quiet, Active, Flaring };
SunState sunStateOf(const QString &xrayClass, const QDateTime &classTime, const Settings &settings, const QDateTime &now);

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
