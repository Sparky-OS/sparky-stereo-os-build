// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include <QObject>
#include <QQmlEngine>

// The person's choices for the hardware entries by the clock, kept in sparkystereolightsrc so the hardware layer's
// OpenRGB start (sparky-stereo-hardware's openrgb-session) reads the same file at login. One object per process: every
// entry in the panel sees a change the moment another entry's settings page applies it.
class EntrySettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // OpenRGB's SDK server started with OpenRGB at login (the entry talks to OpenRGB only through it)
    Q_PROPERTY(bool serverAtLogin READ serverAtLogin WRITE setServerAtLogin NOTIFY changed)
    // "restore": the lights come back at login as they were when the session ended; "openrgb": OpenRGB's own settings decide.
    // An account whose OpenRGB already had "Load Profile on Open" on when the entry first met it starts on "openrgb"
    Q_PROPERTY(QString lightsAtLogin READ lightsAtLogin WRITE setLightsAtLogin NOTIFY changed)
    // false: one entry per job (Lights, Graphics card); true: one Hardware entry with a section per job
    Q_PROPERTY(bool oneEntry READ oneEntry WRITE setOneEntry NOTIFY changed)
    Q_PROPERTY(bool lightsEntryInstalled READ lightsEntryInstalled CONSTANT)
    // the hardware layer starts OpenRGB at login on this computer (it found lights OpenRGB drives)
    Q_PROPERTY(bool openRgbAtLogin READ openRgbAtLogin CONSTANT)
    Q_PROPERTY(bool graphicsCardEntryInstalled READ graphicsCardEntryInstalled CONSTANT)

public:
    static EntrySettings *instance();
    static EntrySettings *create(QQmlEngine *, QJSEngine *);

    bool serverAtLogin() const;
    void setServerAtLogin(bool on);
    QString lightsAtLogin() const;
    void setLightsAtLogin(const QString &mode);
    // the person has set "Lights at login" on the settings page (the file holds the key): their choice, never changed for them
    bool lightsAtLoginChosen() const;
    bool oneEntry() const;
    void setOneEntry(bool one);
    bool openRgbAtLogin() const;
    bool lightsEntryInstalled() const;
    bool graphicsCardEntryInstalled() const;
    // an autostart entry of the account's that starts OpenRGB (its path), or empty: OpenRGB's own "Start at Login"
    // (OpenRGB.desktop, which OpenRGB rewrites from its settings at every start and removes when that is off) or one the person
    // made; the hardware layer then leaves OpenRGB's start to it, so the switch for the SDK server does not change that start
    Q_INVOKABLE QString ownOpenRgbAutostart() const;

Q_SIGNALS:
    void changed();

private:
    explicit EntrySettings(QObject *parent = nullptr);
    bool m_lightsEntry = false;
    bool m_graphicsCardEntry = false;
};
