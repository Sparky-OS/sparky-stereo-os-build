// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include "coolingservice.h"
#include "owners.h"

#include <KQuickConfigModule>

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QPointer>
#include <QTimer>
#include <QVariantList>

// The Cooling page: what the computer has (devices, temperatures, fans, live), how each fan the service can drive is driven
// (as the board drives it, a fixed speed, a curve against a temperature), and the service's modes. Every change goes to the
// service at once and is the service's: nothing is kept by the page, so Apply and Defaults have nothing to do.
class CoolingKcm : public KQuickConfigModule
{
    Q_OBJECT
    Q_PROPERTY(int serviceState READ serviceState NOTIFY stateChanged)
    Q_PROPERTY(QString stateText READ stateText NOTIFY stateChanged)
    Q_PROPERTY(QString stateAction READ stateAction NOTIFY stateChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)
    Q_PROPERTY(QString refusal READ refusal NOTIFY refusalChanged)
    // The page's layout: each device (uid, name, type, owner), its temperatures and its fans (name and label only). It changes only
    // when a device, a sensor or a fan comes or goes, so a change of how a fan is driven never rebuilds the page's controls (which
    // would take the keyboard's focus away and scroll the page back to its top).
    Q_PROPERTY(QVariantList devices READ devices NOTIFY layoutChanged)
    // How each fan is, by "DEVICE/CHANNEL": its control, way, fixed speed, curve, temperature source, limits and profile.
    Q_PROPERTY(QVariantMap fans READ fans NOTIFY fansChanged)
    Q_PROPERTY(QVariantList sources READ sources NOTIFY dataChanged)
    Q_PROPERTY(QVariantList modes READ modes NOTIFY dataChanged)
    // The readings, apart from the page's structure so that a reading never rebuilds a control being used:
    // "T:DEVICE/SENSOR" a temperature in °C, "F:DEVICE/CHANNEL" [rpm, duty %] (-1 where the service gives none)
    Q_PROPERTY(QVariantMap live READ live NOTIFY liveChanged)
    Q_PROPERTY(bool loaded READ loaded NOTIFY dataChanged)


public:
    CoolingKcm(QObject *parent, const KPluginMetaData &data);

    int serviceState() const;
    QString stateText() const;
    // "start" (the service is not running), "retry" (something the person can try again), or empty
    QString stateAction() const;
    bool busy() const
    {
        return m_starting;
    }
    QString refusal() const
    {
        return m_refusal;
    }
    QVariantList devices() const
    {
        return m_layout;
    }
    QVariantMap fans() const
    {
        return m_fans;
    }
    QVariantList sources() const
    {
        return m_sources;
    }
    QVariantList modes() const
    {
        return m_modeList;
    }
    QVariantMap live() const
    {
        return m_live;
    }
    bool loaded() const
    {
        return m_loaded;
    }

    Q_INVOKABLE void setDefault(const QString &device, const QString &channel);
    Q_INVOKABLE void setFixed(const QString &device, const QString &channel, int duty);
    // points: [[temperature, duty], ...] in ascending temperature
    Q_INVOKABLE void setCurve(const QString &device, const QString &channel, const QVariantList &points, const QString &sourceDevice, const QString &sourceTemp);
    Q_INVOKABLE void applyMode(const QString &uid);
    Q_INVOKABLE void saveMode(const QString &name);
    Q_INVOKABLE void removeMode(const QString &uid);
    Q_INVOKABLE void startService();
    Q_INVOKABLE void retry();
    Q_INVOKABLE void dismissRefusal();
    // The control that has the keyboard's focus, by a key of its own (device, fan, what), and a detail of it (the curve's chosen
    // point): a change rebuilds the page's controls, and the new control with that key takes the focus back (read when it is made).
    // A keyed control took the focus, or lost it (called a moment later: a control destroyed by a rebuild loses it too, and its
    // replacement has asked for it by then); only the control that holds the key clears it.
    Q_INVOKABLE void focusGained(const QString &key, QObject *control, int detail = 0);
    Q_INVOKABLE void focusLost(QObject *control);
    Q_INVOKABLE QString focusKey() const
    {
        return m_focusKey;
    }
    Q_INVOKABLE int focusDetail() const
    {
        return m_focusDetail;
    }

    void load() override;

Q_SIGNALS:
    void stateChanged();
    void refusalChanged();
    void dataChanged();
    void liveChanged();
    void layoutChanged();
    void fansChanged();

private:
    void readAll();
    void readStatus();
    void readSettings(const QString &device);
    void readProfilesAndModes();
    void change(const QByteArray &method, const QString &path, const QJsonObject &body, const QString &device);
    void refused(int status, const QByteArray &body);
    void describe();
    void serviceStateChanged();

    CoolingService m_service;
    Owners::Tools m_tools;
    QTimer m_poll;
    bool m_loaded = false;
    bool m_starting = false;
    bool m_safeMode = false;
    QString m_startProblem;
    QString m_refusal;
    int m_quietTicks = 0;

    QJsonArray m_devices;
    QHash<QString, QJsonArray> m_settings;
    QHash<QString, QJsonObject> m_status;
    QJsonArray m_profiles;
    QJsonArray m_modes;
    QString m_activeMode;

    QVariantList m_described;
    QVariantList m_layout;
    QVariantMap m_fans;
    QVariantList m_sources;
    QVariantList m_modeList;
    QVariantMap m_live;

    QString m_focusKey;
    int m_focusDetail = 0;
    QPointer<QObject> m_focusControl;
    QObject *m_focusAddress = nullptr;
};
