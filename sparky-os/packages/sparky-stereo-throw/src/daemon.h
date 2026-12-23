// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// The one engine that knows Cast (org.sparky.Throw on the session bus): the devices found, a Throw to each, and what a
// device lets the PC read and set without the person's Google account. The command and the System Settings page talk
// to it; nothing else speaks Cast.
#pragma once

#include "codecs.h"
#include "devicetable.h"
#include "discovery.h"
#include "throwsession.h"
#include "upnp.h"

#include <QDBusContext>
#include <QDBusMessage>
#include <QHash>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>

namespace Throw
{

class Daemon : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.sparky.Throw")
public:
    explicit Daemon(QObject *parent = nullptr);
    bool start();

public Q_SLOTS:
    // JSON: every device found, with its model row, its mode and its Throw's state
    QString Devices();
    // "" when the Throw is starting, else why it cannot
    QString Throw(const QString &id);
    QString Stop(const QString &id);
    // JSON, answered when the device has: its own information (eureka_info, no account) and its receiver status
    QString DeviceInfo(const QString &id);
    // the receiver's volume and mute, as the device's platform receiver takes them without an account; read back after
    QString SetVolume(const QString &id, double level, int muted);
    // the person's codec and mode for a device ("" for the table's pick), kept per device; JSON of the device, or an error
    QString SetChoice(const QString &id, const QString &codec, const QString &mode);
    // JSON: the Throw's state, what the device reports (player state, buffering) and the bytes it fetched
    QString Status(const QString &id);
    QString SetSound(const QString &id, const QString &sound);
    // JSON: whether devices can appear by themselves (Cast: DNS-SD; televisions: a network interface up)
    QString Searching();

Q_SIGNALS:
    void DevicesChanged();
    void StateChanged(const QString &id, const QString &state, const QString &detail);

private:
    QJsonObject describe(const Device &device) const;
    Plan planFor(const Device &device) const;
    // the device's row: the table's, or for a television what its Sink lists
    ModelRow rowFor(const Device &device) const;
    // a device of either discovery (Cast by DNS-SD, DLNA televisions by SSDP), by its identity
    std::optional<Device> findDevice(const QString &id) const;
    void finishInfo(const QString &id);

    Discovery m_discovery;
    Renderers m_renderers;
    DeviceTable m_table;
    QHash<QString, QPointer<ThrowSession>> m_sessions;
    // the last state of each device's Throw, kept after its session ends so the reason of a failure stays readable
    QHash<QString, QPair<QString, QString>> m_lastState;
    QHash<QString, QString> m_lastSaid; // the last sentence the person was told about a Throw to each device
    QNetworkAccessManager m_network;
    struct InfoRequest {
        QList<QDBusMessage> replies;
        QJsonObject info;
        int pending = 0;
    };
    QHash<QString, InfoRequest> m_info;
};

} // namespace Throw
