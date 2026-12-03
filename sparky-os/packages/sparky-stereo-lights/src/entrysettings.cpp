// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "entrysettings.h"

#include <KConfigGroup>
#include <KPluginMetaData>
#include <KSharedConfig>

#include <QFileInfo>
#include <QStandardPaths>

namespace
{
KConfigGroup group(const char *name)
{
    return KSharedConfig::openConfig(QStringLiteral("sparkystereolightsrc"))->group(QString::fromLatin1(name));
}

bool entryInstalled(const QString &applet, const QString &program)
{
    // the entry's package and its program: the entry depends on the program, and a person may still remove either
    return KPluginMetaData::findPluginById(QStringLiteral("plasma/applets"), applet).isValid()
        && !QStandardPaths::findExecutable(program).isEmpty();
}
}

EntrySettings::EntrySettings(QObject *parent)
    : QObject(parent)
    , m_lightsEntry(entryInstalled(QStringLiteral("org.sparky.stereo.lights"), QStringLiteral("openrgb")))
    , m_graphicsCardEntry(entryInstalled(QStringLiteral("org.sparky.stereo.graphicscard"), QStringLiteral("lact")))
{
}

EntrySettings *EntrySettings::instance()
{
    static EntrySettings *settings = new EntrySettings;
    return settings;
}

EntrySettings *EntrySettings::create(QQmlEngine *, QJSEngine *engine)
{
    EntrySettings *settings = instance();
    engine->setObjectOwnership(settings, QJSEngine::CppOwnership);
    return settings;
}

bool EntrySettings::serverAtLogin() const
{
    return group("OpenRGB").readEntry("Server", true);
}

void EntrySettings::setServerAtLogin(bool on)
{
    if (on == serverAtLogin()) {
        return;
    }
    KConfigGroup g = group("OpenRGB");
    g.writeEntry("Server", on);
    g.sync();
    Q_EMIT changed();
}

QString EntrySettings::lightsAtLogin() const
{
    const QString mode = group("OpenRGB").readEntry("LightsAtLogin", QStringLiteral("restore"));
    return mode == QLatin1String("openrgb") ? mode : QStringLiteral("restore");
}

void EntrySettings::setLightsAtLogin(const QString &mode)
{
    const QString value = mode == QLatin1String("openrgb") ? mode : QStringLiteral("restore");
    if (value == lightsAtLogin()) {
        return;
    }
    KConfigGroup g = group("OpenRGB");
    g.writeEntry("LightsAtLogin", value);
    g.deleteEntry("RestoredFor");
    g.sync();
    Q_EMIT changed();
}

bool EntrySettings::oneEntry() const
{
    return group("Entries").readEntry("OneEntry", false);
}

void EntrySettings::setOneEntry(bool one)
{
    if (one == oneEntry()) {
        return;
    }
    KConfigGroup g = group("Entries");
    g.writeEntry("OneEntry", one);
    g.sync();
    Q_EMIT changed();
}

bool EntrySettings::openRgbAtLogin() const
{
    // the hardware layer marks a computer whose lights OpenRGB drives (sparky-stereo-hardware's detection), and starts it at login
    return QFileInfo::exists(QStringLiteral("/var/lib/sparky-stereo-hardware/openrgb-session"));
}

bool EntrySettings::lightsEntryInstalled() const
{
    return m_lightsEntry;
}

bool EntrySettings::graphicsCardEntryInstalled() const
{
    return m_graphicsCardEntry;
}
