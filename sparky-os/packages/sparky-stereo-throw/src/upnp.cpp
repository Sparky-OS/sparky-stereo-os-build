// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "upnp.h"
#include "logging.h"

#include <QDateTime>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QPointer>
#include <QXmlStreamReader>

namespace Throw
{

namespace
{
const QHostAddress SsdpGroup(QStringLiteral("239.255.255.250"));
constexpr quint16 SsdpPort = 1900;
constexpr int SearchEveryMs = 120000;
constexpr auto MediaRenderer = "urn:schemas-upnp-org:device:MediaRenderer:1";

QHash<QByteArray, QByteArray> parseHeaders(const QByteArray &datagram, QByteArray *startLine)
{
    QHash<QByteArray, QByteArray> headers;
    const QList<QByteArray> lines = datagram.split('\n');
    for (int i = 0; i < lines.size(); ++i) {
        const QByteArray line = lines[i].trimmed();
        if (i == 0) {
            *startLine = line;
            continue;
        }
        const int colon = line.indexOf(':');
        if (colon > 0) {
            headers.insert(line.left(colon).trimmed().toLower(), line.mid(colon + 1).trimmed());
        }
    }
    return headers;
}

int maxAgeOf(const QByteArray &cacheControl)
{
    const int at = cacheControl.toLower().indexOf("max-age");
    if (at < 0) {
        return 1800;
    }
    const int eq = cacheControl.indexOf('=', at);
    bool ok = false;
    const int seconds = cacheControl.mid(eq + 1).trimmed().split(',').value(0).trimmed().toInt(&ok);
    return ok && seconds > 0 ? seconds : 1800;
}

// the identity of a USN: "uuid:XYZ::urn:..." gives XYZ
QString usnIdentity(const QByteArray &usn)
{
    QByteArray id = usn;
    const int sep = id.indexOf("::");
    if (sep >= 0) {
        id = id.left(sep);
    }
    if (id.toLower().startsWith("uuid:")) {
        id = id.mid(5);
    }
    return QString::fromUtf8(id).trimmed();
}
} // namespace

namespace Upnp
{
QString escape(const QString &text)
{
    return text.toHtmlEscaped();
}

void soap(QNetworkAccessManager *network, const QString &controlUrl, const QString &serviceType, const QString &action,
          const QList<QPair<QString, QString>> &arguments, QObject *context, Reply reply, int timeoutMs)
{
    QString body = QStringLiteral(
                       "<?xml version=\"1.0\" encoding=\"utf-8\"?>\r\n"
                       "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\">"
                       "<s:Body><u:%1 xmlns:u=\"%2\">")
                       .arg(action, serviceType);
    for (const auto &[name, value] : arguments) {
        body += QStringLiteral("<%1>%2</%1>").arg(name, escape(value));
    }
    body += QStringLiteral("</u:%1></s:Body></s:Envelope>").arg(action);
    QNetworkRequest request{QUrl(controlUrl)};
    request.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("text/xml; charset=\"utf-8\""));
    request.setRawHeader("SOAPACTION", QStringLiteral("\"%1#%2\"").arg(serviceType, action).toUtf8());
    request.setTransferTimeout(timeoutMs);
    QNetworkReply *r = network->post(request, body.toUtf8());
    QObject::connect(r, &QNetworkReply::finished, context, [r, reply, action] {
        r->deleteLater();
        const QByteArray data = r->readAll();
        const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        Answer a;
        QXmlStreamReader xml(data);
        bool inResponse = false;
        while (!xml.atEnd()) {
            xml.readNext();
            if (!xml.isStartElement()) {
                continue;
            }
            const QString name = xml.name().toString();
            if (name == action + QLatin1String("Response")) {
                inResponse = true;
            } else if (name == QLatin1String("errorCode")) {
                a.errorCode = xml.readElementText().trimmed().toInt();
            } else if (name == QLatin1String("errorDescription")) {
                a.error = xml.readElementText().trimmed();
            } else if (inResponse) {
                a.values.insert(name, xml.readElementText());
            }
        }
        if (status == 200 && r->error() == QNetworkReply::NoError && inResponse) {
            a.ok = true;
        } else if (a.errorCode == 0 && a.error.isEmpty()) {
            a.error = r->error() != QNetworkReply::NoError ? r->errorString() : QStringLiteral("HTTP %1").arg(status);
        }
        reply(a);
    });
}
} // namespace Upnp

Renderers::Renderers(QObject *parent)
    : QObject(parent)
{
    m_searchTimer.setInterval(SearchEveryMs);
    connect(&m_searchTimer, &QTimer::timeout, this, &Renderers::search);
    m_expiry.setInterval(10000);
    connect(&m_expiry, &QTimer::timeout, this, &Renderers::expire);
}

bool Renderers::start()
{
    QStringList searched;
    m_listener = std::make_unique<QUdpSocket>();
    const bool listening = m_listener->bind(QHostAddress::AnyIPv4, SsdpPort, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint);
    if (listening) {
        connect(m_listener.get(), &QUdpSocket::readyRead, this, [this] {
            onDatagram(m_listener.get());
        });
    } else {
        qCWarning(THROW) << "SSDP: announcements cannot be heard on port 1900:" << m_listener->errorString() << "(searching still finds televisions)";
    }
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        const auto flags = iface.flags();
        if (!(flags & QNetworkInterface::IsUp) || !(flags & QNetworkInterface::CanMulticast) || (flags & QNetworkInterface::IsLoopBack)) {
            continue;
        }
        for (const QNetworkAddressEntry &entry : iface.addressEntries()) {
            if (entry.ip().protocol() != QAbstractSocket::IPv4Protocol) {
                continue;
            }
            auto socket = std::make_unique<QUdpSocket>();
            if (!socket->bind(entry.ip(), 0)) {
                qCWarning(THROW) << "SSDP: cannot search on" << iface.name() << entry.ip() << socket->errorString();
                continue;
            }
            socket->setMulticastInterface(iface);
            socket->setSocketOption(QAbstractSocket::MulticastTtlOption, 2);
            QUdpSocket *raw = socket.get();
            connect(raw, &QUdpSocket::readyRead, this, [this, raw] {
                onDatagram(raw);
            });
            m_searchSockets.push_back(std::move(socket));
            if (listening) {
                m_listener->joinMulticastGroup(SsdpGroup, iface);
            }
            searched << QStringLiteral("%1 (%2)").arg(iface.name(), entry.ip().toString());
            break; // one search per interface
        }
    }
    if (m_searchSockets.empty()) {
        m_error = QStringLiteral("no network interface that can search for televisions is up");
        return false;
    }
    qCInfo(THROW) << "SSDP: searching for media renderers on" << searched.join(QStringLiteral(", "));
    search();
    QTimer::singleShot(3000, this, &Renderers::search); // a second search soon: SSDP is UDP
    m_searchTimer.start();
    m_expiry.start();
    return true;
}

void Renderers::search()
{
    const QByteArray msearch = QByteArrayLiteral("M-SEARCH * HTTP/1.1\r\n"
                                                 "HOST: 239.255.255.250:1900\r\n"
                                                 "MAN: \"ssdp:discover\"\r\n"
                                                 "MX: 2\r\n"
                                                 "ST: ")
        + MediaRenderer + QByteArrayLiteral("\r\nUSER-AGENT: Linux UPnP/1.1 sparky-stereo-throw/0.4\r\n\r\n");
    for (const auto &socket : m_searchSockets) {
        socket->writeDatagram(msearch, SsdpGroup, SsdpPort);
    }
}

void Renderers::onDatagram(QUdpSocket *socket)
{
    while (socket->hasPendingDatagrams()) {
        QByteArray data(int(socket->pendingDatagramSize()), Qt::Uninitialized);
        QHostAddress from;
        socket->readDatagram(data.data(), data.size(), &from);
        QByteArray start;
        const auto headers = parseHeaders(data, &start);
        if (start.startsWith("HTTP/1.1 200")) {
            onAnnouncement(from, headers, true);
        } else if (start.startsWith("NOTIFY")) {
            onAnnouncement(from, headers, false);
        }
    }
}

void Renderers::onAnnouncement(const QHostAddress &from, const QHash<QByteArray, QByteArray> &headers, bool searchAnswer)
{
    const QByteArray type = searchAnswer ? headers.value("st") : headers.value("nt");
    if (!type.startsWith("urn:schemas-upnp-org:device:MediaRenderer:")) {
        return;
    }
    const QString id = usnIdentity(headers.value("usn"));
    if (id.isEmpty()) {
        return;
    }
    if (!searchAnswer && headers.value("nts") == "ssdp:byebye") {
        if (m_devices.remove(id)) {
            m_expires.remove(id);
            qCInfo(THROW) << "SSDP: renderer" << id << "said goodbye";
            Q_EMIT deviceRemoved(id);
        }
        return;
    }
    const int maxAge = maxAgeOf(headers.value("cache-control"));
    if (m_devices.contains(id)) {
        m_expires.insert(id, QDateTime::currentMSecsSinceEpoch() + qint64(maxAge) * 1000);
        return;
    }
    const QUrl location(QString::fromUtf8(headers.value("location")));
    // an answer cannot send the daemon to another computer: the description is read only from the address that answered
    if (!location.isValid() || location.scheme() != QLatin1String("http")
        || !QHostAddress(location.host()).isEqual(from, QHostAddress::ConvertV4MappedToIPv4)) {
        qCWarning(THROW) << "SSDP: ignored a renderer whose description" << location << "is not on the address that answered," << from;
        return;
    }
    fetchDescription(id, from, location, maxAge);
}

void Renderers::fetchDescription(const QString &usnId, const QHostAddress &from, const QUrl &location, int maxAge)
{
    if (m_pending.value(usnId)) {
        return;
    }
    m_pending.insert(usnId, true);
    QNetworkRequest request(location);
    request.setTransferTimeout(5000);
    QNetworkReply *reply = m_network.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply, usnId, from, location, maxAge] {
        reply->deleteLater();
        m_pending.remove(usnId);
        if (reply->error() != QNetworkReply::NoError) {
            qCWarning(THROW) << "SSDP: the description of" << usnId << "could not be read:" << reply->errorString();
            return;
        }
        Device d;
        d.dlna = true;
        d.address = from;
        d.location = location.toString();
        d.port = quint16(location.port(80));
        d.host = location.host();
        QUrl base = location;
        bool rendererDevice = false;
        QString udn;
        QXmlStreamReader xml(reply->readAll());
        QString serviceType;
        QString controlUrl;
        QHash<QString, QString> controls;
        int deviceDepth = 0;
        while (!xml.atEnd()) {
            xml.readNext();
            if (xml.isStartElement()) {
                const auto name = xml.name();
                if (name == QLatin1String("device")) {
                    ++deviceDepth;
                } else if (name == QLatin1String("URLBase")) {
                    base = QUrl(xml.readElementText().trimmed());
                } else if (deviceDepth == 1 && name == QLatin1String("deviceType")) {
                    rendererDevice = xml.readElementText().trimmed().startsWith(QLatin1String("urn:schemas-upnp-org:device:MediaRenderer:"));
                } else if (deviceDepth == 1 && name == QLatin1String("friendlyName")) {
                    d.name = xml.readElementText().trimmed();
                } else if (deviceDepth == 1 && name == QLatin1String("manufacturer")) {
                    d.manufacturer = xml.readElementText().trimmed();
                } else if (deviceDepth == 1 && name == QLatin1String("modelName")) {
                    d.model = xml.readElementText().trimmed();
                } else if (deviceDepth == 1 && name == QLatin1String("UDN")) {
                    udn = xml.readElementText().trimmed();
                } else if (name == QLatin1String("service")) {
                    serviceType.clear();
                    controlUrl.clear();
                } else if (name == QLatin1String("serviceType")) {
                    serviceType = xml.readElementText().trimmed();
                } else if (name == QLatin1String("controlURL")) {
                    controlUrl = xml.readElementText().trimmed();
                }
            } else if (xml.isEndElement()) {
                if (xml.name() == QLatin1String("device")) {
                    --deviceDepth;
                } else if (xml.name() == QLatin1String("service") && !serviceType.isEmpty() && !controlUrl.isEmpty()) {
                    controls.insert(serviceType.section(QLatin1Char(':'), 0, -2), base.resolved(QUrl(controlUrl)).toString());
                }
            }
        }
        if (xml.hasError()) {
            qCWarning(THROW) << "SSDP: the description of" << usnId << "is not well-formed XML:" << xml.errorString();
            return;
        }
        // the identity the device announces is the one its description gives (kcm-ums's controller checks the same)
        const QString udnId = udn.startsWith(QLatin1String("uuid:")) ? udn.mid(5) : udn;
        if (udnId != usnId) {
            qCWarning(THROW) << "SSDP: ignored a renderer whose USN" << usnId << "is not its description's UDN" << udn;
            return;
        }
        const QString prefix = QStringLiteral("urn:schemas-upnp-org:service:");
        d.avTransport = controls.value(prefix + QLatin1String("AVTransport"));
        d.renderingControl = controls.value(prefix + QLatin1String("RenderingControl"));
        d.connectionManager = controls.value(prefix + QLatin1String("ConnectionManager"));
        if (!rendererDevice || d.avTransport.isEmpty() || d.connectionManager.isEmpty()) {
            qCWarning(THROW) << "SSDP:" << d.name << "is not listed: it has no AVTransport or ConnectionManager service";
            return;
        }
        d.id = udnId;
        if (d.name.isEmpty()) {
            d.name = d.model.isEmpty() ? udnId : d.model;
        }
        // what it plays: ConnectionManager:1 2.4.1, the Sink list (2.2.2), http-get entries only (2.5.2, Table 10)
        Upnp::soap(&m_network, d.connectionManager, QString::fromLatin1(Upnp::ConnectionManager), QStringLiteral("GetProtocolInfo"), {}, this,
                   [this, d, maxAge](const Upnp::Answer &a) mutable {
                       if (a.ok) {
                           for (const QString &entry : a.values.value(QStringLiteral("Sink")).split(QLatin1Char(','), Qt::SkipEmptyParts)) {
                               if (entry.trimmed().startsWith(QLatin1String("http-get:"))) {
                                   d.sink << entry.trimmed();
                               }
                           }
                       } else {
                           d.sinkError = a.errorCode ? QStringLiteral("%1 (UPnP error %2)").arg(a.error).arg(a.errorCode) : a.error;
                       }
                       const bool known = m_devices.contains(d.id);
                       m_devices.insert(d.id, d);
                       m_expires.insert(d.id, QDateTime::currentMSecsSinceEpoch() + qint64(maxAge) * 1000);
                       if (!known) {
                           qCInfo(THROW) << "SSDP: found the renderer" << d.name << "(" << d.manufacturer << d.model << ") at" << d.address.toString()
                                         << "with" << d.sink.size() << "http-get formats" << (d.sinkError.isEmpty() ? QString() : d.sinkError);
                           Q_EMIT deviceAdded(d);
                       }
                   });
    });
}

void Renderers::expire()
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (auto it = m_expires.begin(); it != m_expires.end();) {
        if (it.value() < now) {
            const QString id = it.key();
            it = m_expires.erase(it);
            m_devices.remove(id);
            qCInfo(THROW) << "SSDP: renderer" << id << "was not announced again in time";
            Q_EMIT deviceRemoved(id);
        } else {
            ++it;
        }
    }
}

QList<Device> Renderers::devices() const
{
    return m_devices.values();
}

std::optional<Device> Renderers::device(const QString &id) const
{
    const auto it = m_devices.constFind(id);
    if (it == m_devices.constEnd()) {
        return std::nullopt;
    }
    return *it;
}

} // namespace Throw
