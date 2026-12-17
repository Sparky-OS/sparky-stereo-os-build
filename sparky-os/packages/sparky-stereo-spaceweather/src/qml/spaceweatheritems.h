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

    bool m_loaded = false;
    bool m_wasEnabled = false;
    bool m_wasTimed = false;
    QFileSystemWatcher m_watcher;
    QTimer m_expiry;
    QTimer m_settle;
};

// The aurora over one place: give it the place and the widget's own condition icon name
class Place : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(SpaceWeather)
    Q_PROPERTY(qreal latitude READ latitude WRITE setLatitude NOTIFY inputChanged)
    Q_PROPERTY(qreal longitude READ longitude WRITE setLongitude NOTIFY inputChanged)
    Q_PROPERTY(QString conditionIcon READ conditionIcon WRITE setConditionIcon NOTIFY inputChanged)
    Q_PROPERTY(bool aurora READ aurora NOTIFY changed)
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
    QString iconName() const;
    qreal value() const { return m_value; }
    QString toolTip() const { return m_toolTip; }

    // The aurora's name for a condition name when the aurora is shown, the name itself otherwise (keeps -symbolic)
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
