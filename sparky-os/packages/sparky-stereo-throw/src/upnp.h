// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// DLNA televisions on the network, as UPnP media renderers announce themselves (row 888), through Debian's GSSDP and
// GUPnP (LGPL-2.1-or-later; Jens Georg and the GNOME project): GUPnP's context manager follows the network interfaces
// (one GSSDP client each, interfaces that come up later included), GSSDP's resource browser searches for
// urn:schemas-upnp-org:device:MediaRenderer:1 and hears NOTIFY, GUPnP's device and service proxies read the description
// and make the SOAP calls of ConnectionManager, AVTransport and RenderingControl.
// What the libraries do not hold, this class holds on top (row 888, continuation 2), each bound in Upnp:: below: the
// description and every control URL on the address that answered, no redirect followed, a cap and a total time on every
// body a set sends, a cap on sets and on Sink entries, and goodbyes and refreshes counted only from a set's own address.
#pragma once

#include "discovery.h"

#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <functional>
#include <memory>
#include <optional>

namespace Throw
{

namespace Upnp
{
constexpr auto AVTransport = "urn:schemas-upnp-org:service:AVTransport:1";
constexpr auto RenderingControl = "urn:schemas-upnp-org:service:RenderingControl:1";
constexpr auto ConnectionManager = "urn:schemas-upnp-org:service:ConnectionManager:1";
constexpr auto MediaRenderer = "urn:schemas-upnp-org:device:MediaRenderer:1";

// the bounds on what a set sends (row 888: the numbers are the main session's). No bound on the number of formats a set
// lists (continuation 3, settled 1: a real renderer lists 337): its Sink is bounded by the bytes of the answer it comes in.
// A description is read through libsoup's content decoder and counted as decoded; a SOAP answer is asked for without a
// content coding (Accept-Encoding: identity) and read without the decoder (Renderers::Private::queued), so its bytes on
// the wire are its bytes
constexpr qsizetype DescriptionCap = 256 * 1024;
constexpr qsizetype AnswerCap = 256 * 1024;
constexpr int TotalTimeMs = 10000; // a whole answer, not only the gap between its bytes
constexpr int MaxSets = 64; // known and being read
constexpr int MaxUsnsBeforeClearing = 256; // GSSDP's own cache of announcements has no bound: cleared past this
constexpr int SearchEveryMs = 120000;

// how a call ended
enum class Failure {
    None,
    Unreachable, // no connection: refused, no route, reset before an answer
    NoAnswer, // nothing complete within TotalTimeMs
    TooLarge, // the answer passed AnswerCap; it was not read further
    Redirect, // the set answered with a redirect; not followed
    Http, // the set answered with another HTTP status
    Fault, // a UPnP fault: errorCode and errorDescription
    Malformed, // the body is not a SOAP answer
    Foreign, // the request would have gone to an address other than the set's; not sent
    NotSent, // the request could not be made at all (libsoup refused its URL); not sent
    Compressed, // the set answered in a content coding it was not asked for (Accept-Encoding: identity); not read
    NoService, // the set has no such service
};

struct Answer {
    bool ok = false;
    QHash<QString, QString> values;
    Failure failure = Failure::None;
    int errorCode = 0; // the UPnP errorCode of a fault, or the HTTP status
    QString error; // the set's errorDescription, or what failed
    // the set answered something (a fault, an HTTP status, a body): it is there
    bool answered() const
    {
        return ok || failure == Failure::Fault || failure == Failure::Http || failure == Failure::Redirect || failure == Failure::Malformed
            || failure == Failure::TooLarge || failure == Failure::Compressed;
    }
};
using Reply = std::function<void(const Answer &)>;
QString escape(const QString &text);
}

class Renderers : public QObject
{
    Q_OBJECT
public:
    enum class Service {
        AVTransport,
        RenderingControl,
        ConnectionManager,
    };

    explicit Renderers(QObject *parent = nullptr);
    ~Renderers() override;
    // false when GUPnP cannot watch the network interfaces: error() says why
    bool start();
    QString error() const
    {
        return m_error;
    }
    // at least one network interface is up and searched
    bool networkUp() const;
    QList<Device> devices() const;
    std::optional<Device> device(const QString &id) const;
    // a set in a Throw: kept when its announcements run out (the Throw's own polls decide whether it is there)
    void hold(const QString &id, bool held);
    // a set in a Throw that said goodbye and did not answer the poll sent at once: no longer listed
    void forget(const QString &id, const QString &code, const QString &why);
    // more televisions were announced, within the max-age they announced, than the MaxSets listed or being read, and the
    // list has no room yet
    bool moreThanListed() const;
    // a line of the log under the per-kind budget of the refusals (each kind its own 256 lines), for what a flood can repeat
    void log(const QString &id, const QString &kind, const QString &line);
    // one action of a set's service; the reply comes on the event loop (never when `context` is gone), outs are the out
    // arguments read as text
    void call(const QString &deviceId, Service service, const QString &action, const QList<QPair<QString, QString>> &arguments,
              const QStringList &outs, QObject *context, Upnp::Reply reply);

    struct Private;

Q_SIGNALS:
    void deviceAdded(const Throw::Device &device);
    // why: "byebye" (it said goodbye from its own address), "expired" (not announced again in time), "network-down"
    void deviceRemoved(const QString &id, const QString &why);
    void networkChanged(bool up);
    // a goodbye for a set in a Throw, from its address: the Throw confirms it with a poll before it ends (continuation 3,
    // settled 3: SSDP's sender address can be forged by any host on the same network)
    void goodbyeHeard(const QString &id);
    void moreThanListedChanged(bool more);

private:
    std::unique_ptr<Private> d;
    QString m_error;
};

} // namespace Throw
