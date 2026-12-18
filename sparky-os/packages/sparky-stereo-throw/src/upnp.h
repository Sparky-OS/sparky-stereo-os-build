// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// DLNA televisions on the network, as UPnP media renderers announce themselves (row 888): SSDP search for
// urn:schemas-upnp-org:device:MediaRenderer:1 on each up, multicast, non-loopback IPv4 interface and every NOTIFY heard,
// the description (its UDN checked against the USN), ConnectionManager's GetProtocolInfo, and the SOAP actions of
// AVTransport and RenderingControl. The rules are those of kcm-ums's controller (SSDP on each interface, the UDN checked,
// SOAP faults shown with the device's own words) and the ideas of BigNetScreen (Tales A. Mendonça, BigCommunity;
// GPL-3.0, read, never copied): MediaRenderer:1, devices keyed by their identity.
#pragma once

#include "discovery.h"

#include <QHash>
#include <QHostAddress>
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QUdpSocket>
#include <functional>
#include <memory>
#include <vector>

namespace Throw
{

namespace Upnp
{
constexpr auto AVTransport = "urn:schemas-upnp-org:service:AVTransport:1";
constexpr auto RenderingControl = "urn:schemas-upnp-org:service:RenderingControl:1";
constexpr auto ConnectionManager = "urn:schemas-upnp-org:service:ConnectionManager:1";

// a SOAP answer: the out arguments, or the device's fault (its UPnP errorCode and errorDescription) or a network error
struct Answer {
    bool ok = false;
    QHash<QString, QString> values;
    int errorCode = 0; // the UPnP errorCode of a fault, 0 for a network or HTTP failure
    QString error; // the device's errorDescription, or what failed
};
using Reply = std::function<void(const Answer &)>;

// one action on one service of a device; the reply comes on the event loop, never blocking it
void soap(QNetworkAccessManager *network, const QString &controlUrl, const QString &serviceType, const QString &action,
          const QList<QPair<QString, QString>> &arguments, QObject *context, Reply reply, int timeoutMs = 8000);
QString escape(const QString &text);
}

class Renderers : public QObject
{
    Q_OBJECT
public:
    explicit Renderers(QObject *parent = nullptr);
    // false when no interface could be searched: error() says why
    bool start();
    QString error() const
    {
        return m_error;
    }
    QList<Device> devices() const;
    std::optional<Device> device(const QString &id) const;
    QNetworkAccessManager *network()
    {
        return &m_network;
    }

Q_SIGNALS:
    void deviceAdded(const Throw::Device &device);
    void deviceRemoved(const QString &id);

private:
    void search();
    void onDatagram(QUdpSocket *socket);
    void onAnnouncement(const QHostAddress &from, const QHash<QByteArray, QByteArray> &headers, bool searchAnswer);
    void fetchDescription(const QString &usnId, const QHostAddress &from, const QUrl &location, int maxAge);
    void expire();

    QNetworkAccessManager m_network;
    std::vector<std::unique_ptr<QUdpSocket>> m_searchSockets;
    std::unique_ptr<QUdpSocket> m_listener;
    QTimer m_searchTimer;
    QTimer m_expiry;
    QHash<QString, Device> m_devices; // by UDN without "uuid:"
    QHash<QString, qint64> m_expires; // msecs since epoch when the announcement runs out
    QHash<QString, bool> m_pending; // descriptions being fetched
    QString m_error;
};

} // namespace Throw
