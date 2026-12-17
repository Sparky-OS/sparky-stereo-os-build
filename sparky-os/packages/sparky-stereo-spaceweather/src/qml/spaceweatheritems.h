// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
#pragma once

#include "../core.h"

#include <QDateTime>
#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QObject>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

namespace SpaceWeather
{
// One reader of the settings and the cache for every item in the process; it never touches the network
class Backend : public QObject
{
    Q_OBJECT
public:
    static Backend *instance();

    Settings settings;
    Grid grid;
    QJsonObject state;
    // Why the person's systemd could not start the timer, as the page says it; empty when it started
    QString timerError;

    bool isStale(const QDateTime &now) const;
    // Read the settings and the cache again now (the watcher does it by itself after a change)
    void reload();

Q_SIGNALS:
    void changed();

private:
    Backend();
    void updateWatches();
    void startUnit(const char *unit);
    // The next moment the Sun's state changes by its class's age alone (flaring to active, then not shown)
    void scheduleSun();

    bool m_loaded = false;
    bool m_wasAurora = false;
    bool m_wasSun = false;
    bool m_wasTimed = false;
    QFileSystemWatcher m_watcher;
    QTimer m_expiry;
    QTimer m_sunExpiry;
    QTimer m_settle;
};

// The aurora over one place, and the Sun's activity in the clear-day icon: give it the place and the widget's own
// condition icon name
class Place : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(SpaceWeather)
    Q_PROPERTY(qreal latitude READ latitude WRITE setLatitude NOTIFY inputChanged)
    Q_PROPERTY(qreal longitude READ longitude WRITE setLongitude NOTIFY inputChanged)
    Q_PROPERTY(QString conditionIcon READ conditionIcon WRITE setConditionIcon NOTIFY inputChanged)
    Q_PROPERTY(bool aurora READ aurora NOTIFY changed)
    // The Sun's state shown in the clear-day icon: "active", "flaring", or empty (the ordinary sun)
    Q_PROPERTY(QString sunState READ sunState NOTIFY changed)
    // True while iconName is not the condition's own name (the aurora, or the Sun's state)
    Q_PROPERTY(bool replaced READ replaced NOTIFY changed)
    Q_PROPERTY(QString iconName READ iconName NOTIFY changed)
    Q_PROPERTY(qreal value READ value NOTIFY changed)
    Q_PROPERTY(QString toolTip READ toolTip NOTIFY changed)

public:
    explicit Place(QObject *parent = nullptr);

    qreal latitude() const { return m_latitude; }
    void setLatitude(qreal latitude);
    qreal longitude() const { return m_longitude; }
    void setLongitude(qreal longitude);
    QString conditionIcon() const { return m_conditionIcon; }
    void setConditionIcon(const QString &name);

    bool aurora() const { return m_aurora; }
    QString sunState() const { return m_sunState; }
    bool replaced() const { return m_aurora || !m_sunState.isEmpty(); }
    QString iconName() const;
    qreal value() const { return m_value; }
    QString toolTip() const { return m_toolTip; }

    // The name to show for a condition name (keeps -symbolic): the aurora's while it shows; the clear-day sun's state
    // while one shows (a -symbolic name only with the colour panel icon, where the engine reads the colour pair); the
    // name itself otherwise
    Q_INVOKABLE QString iconFor(const QString &name) const;

Q_SIGNALS:
    void inputChanged();
    void changed();

private:
    void update();

    qreal m_latitude;
    qreal m_longitude;
    QString m_conditionIcon;
    bool m_aurora = false;
    QString m_sunState;
    bool m_panelColour = true;
    qreal m_value;
    QString m_toolTip;
};

// What the Weather Icons page says about the downloads, and its "Update now"
class Status : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(SpaceWeatherStatus)
    Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
    Q_PROPERTY(bool lookHasAurora READ lookHasAurora NOTIFY changed)
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QString reason READ reason NOTIFY changed)
    Q_PROPERTY(QString lastError READ lastError NOTIFY changed)

public:
    explicit Status(QObject *parent = nullptr);

    bool enabled() const;
    bool lookHasAurora() const;
    QString text() const;
    QString reason() const;
    // Update now's own failure first, then the timer's
    QString lastError() const;

    Q_INVOKABLE void updateNow();

Q_SIGNALS:
    void changed();

private:
    QString m_lastError;
};

QString formatTime(const QDateTime &utc);
}
