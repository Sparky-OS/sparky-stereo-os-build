// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// GLib's headers come first: Qt's keywords are macros that GLib's own headers would meet as words
#include <libgssdp/gssdp.h>
#include <libgupnp/gupnp.h>
#include <libsoup/soup.h>
#include <libxml/parser.h>
#include <libxml/tree.h>

#include "logging.h"
#include <KLocalizedString>
#include "upnp.h"

#include <QDateTime>
#include <QHostAddress>
#include <QPointer>
#include <QSet>
#include <QUrl>

#include <vector>

namespace Throw
{

namespace
{
QString text(const char *s)
{
    return s ? QString::fromUtf8(s) : QString();
}

QByteArray header(SoupMessageHeaders *headers, const char *name)
{
    return QByteArray(soup_message_headers_get_one(headers, name)).trimmed();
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
    // UDA 1.0 1.1.2: max-age in seconds; kept to a day at most
    return ok && seconds > 0 ? qMin(seconds, 86400) : 1800;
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

bool sameHost(QString host, const QHostAddress &address)
{
    if (host.startsWith(QLatin1Char('[')) && host.endsWith(QLatin1Char(']'))) {
        host = host.mid(1, host.size() - 2);
    }
    const QHostAddress a(host);
    return !a.isNull() && a.isEqual(address, QHostAddress::ConvertV4MappedToIPv4);
}

// an http URL on the address that answered (anything else is refused: the daemon never goes to a third address)
bool onAddress(const QUrl &url, const QHostAddress &address)
{
    return url.isValid() && url.scheme() == QLatin1String("http") && sameHost(url.host(), address);
}

const char *serviceType(Renderers::Service service)
{
    switch (service) {
    case Renderers::Service::AVTransport:
        return Upnp::AVTransport;
    case Renderers::Service::RenderingControl:
        return Upnp::RenderingControl;
    case Renderers::Service::ConnectionManager:
        return Upnp::ConnectionManager;
    }
    return "";
}

QString serviceWord(Renderers::Service service)
{
    return QString::fromLatin1(serviceType(service)).section(QLatin1Char(':'), 3, 3);
}

xmlNode *child(xmlNode *parent, const char *name)
{
    for (xmlNode *n = parent ? parent->children : nullptr; n; n = n->next) {
        if (n->type == XML_ELEMENT_NODE && !xmlStrcmp(n->name, reinterpret_cast<const xmlChar *>(name))) {
            return n;
        }
    }
    return nullptr;
}

QString content(xmlNode *node)
{
    if (!node) {
        return QString();
    }
    xmlChar *c = xmlNodeGetContent(node);
    const QString s = QString::fromUtf8(reinterpret_cast<const char *>(c)).trimmed();
    xmlFree(c);
    return s;
}
} // namespace

namespace Upnp
{
QString escape(const QString &text)
{
    return text.toHtmlEscaped();
}
} // namespace Upnp

struct Renderers::Private {
    Renderers *q = nullptr;
    GUPnPContextManager *manager = nullptr;
    gulong availableId = 0;
    gulong unavailableId = 0;

    // one network interface GUPnP follows
    struct Context {
        Private *d = nullptr;
        GUPnPContext *context = nullptr;
        GSSDPResourceBrowser *browser = nullptr;
        gulong message = 0;
        gulong queued = 0;
        QString iface;
        QString host;
        QHostAddress from; // the source of the message being handled
        QSet<QByteArray> usns; // distinct USNs since GSSDP's cache was last emptied
    };
    std::vector<std::unique_ptr<Context>> contexts;

    struct Set {
        Device device;
        Context *context = nullptr;
        GUPnPDeviceProxy *proxy = nullptr;
        GUPnPServiceProxy *services[3] = {nullptr, nullptr, nullptr};
        qint64 expires = 0;
        bool held = false;
        bool heldNoted = false;
        QHash<QString, int> goodbyeLines;
        ~Set()
        {
            for (auto *s : services) {
                if (s) {
                    g_object_unref(s);
                }
            }
            if (proxy) {
                g_object_unref(proxy);
            }
        }
    };
    QHash<QString, std::shared_ptr<Set>> sets; // listed, by UDN without "uuid:"
    QHash<QString, std::shared_ptr<Set>> completing; // description read, Sink being asked

    // a description being read
    struct Fetch {
        Private *d = nullptr;
        bool dead = false;
        QString id;
        QHostAddress from;
        QString location;
        Context *context = nullptr;
        GUPnPContext *contextRef = nullptr;
        int maxAge = 1800;
        GCancellable *cancel = nullptr;
        SoupMessage *msg = nullptr;
        GInputStream *in = nullptr;
        QByteArray body;
        QTimer timer;
        Upnp::Failure why = Upnp::Failure::None;
    };
    QHash<QString, Fetch *> fetches;
    QHash<SoupMessage *, Fetch *> fetchOf;

    // a SOAP call
    struct Call {
        Private *d = nullptr;
        bool dead = false;
        std::shared_ptr<Set> set;
        QPointer<QObject> context;
        Upnp::Reply reply;
        QStringList outs;
        QString action;
        QHostAddress host;
        GCancellable *cancel = nullptr;
        QTimer timer;
        bool clockStarted = false;
        QList<SoupMessage *> msgs;
        qint64 bytes = 0;
        Upnp::Failure why = Upnp::Failure::None;
        QString whyText;
    };
    QSet<Call *> calls;
    Call *armed = nullptr;
    QHash<SoupMessage *, Call *> callOf;

    QTimer searchTimer;
    QTimer expiry;
    QSet<QString> noted; // refusals said once each (bounded per kind)
    qint64 moreUntil = 0; // more televisions were announced than MaxSets until then (wall clock, ms)
    bool moreSaid = false;
    void roomAgain(); // the list has room: "more were announced" ends
    QHash<QString, int> notedPerKind;

    ~Private();
    void note(const QString &key, const QString &line);
    void contextAvailable(GUPnPContext *context);
    void contextUnavailable(GUPnPContext *context);
    void message(Context *c, int type, SoupMessageHeaders *headers);
    void fetch(Context *c, const QString &id, const QHostAddress &from, const QUrl &location, int maxAge);
    void fetchEnded(Fetch *f, Upnp::Failure why, const QString &what);
    void described(Fetch *f);
    void list(const std::shared_ptr<Set> &set, int maxAge);
    void removeSet(const QString &id, const QString &code, const QString &why);
    void callSet(const std::shared_ptr<Set> &set, Service service, const QString &action, const QList<QPair<QString, QString>> &arguments,
                 const QStringList &outs, QObject *context, Upnp::Reply reply);
    void queued(SoupMessage *msg);
    void onWire(SoupMessage *msg);
    void callEnded(Call *c, GUPnPServiceProxyAction *action, GError *error);
    void expire();
};

namespace
{
void onContextAvailable(GUPnPContextManager *, GUPnPContext *context, gpointer data)
{
    static_cast<Renderers::Private *>(data)->contextAvailable(context);
}

void onContextUnavailable(GUPnPContextManager *, GUPnPContext *context, gpointer data)
{
    static_cast<Renderers::Private *>(data)->contextUnavailable(context);
}

// GSSDP's "message-received" is the only place a message's source is known (gssdp-client.c, marked internal there): this
// handler is connected before GSSDP's resource browser, so it runs first for every SSDP message the interface hears
void onMessage(GSSDPClient *, const char *fromIp, guint, gint type, SoupMessageHeaders *headers, gpointer data)
{
    auto *c = static_cast<Renderers::Private::Context *>(data);
    c->from = QHostAddress(QString::fromLatin1(fromIp));
    c->d->message(c, type, headers);
}

void onRequestQueued(SoupSession *, SoupMessage *msg, gpointer data)
{
    static_cast<Renderers::Private *>(data)->queued(msg);
}

// The total time of a request counts from the moment it has a connection: libsoup re-emits a new connection's events on the
// message from resolving on ("network-event", soup-message.c:628 and :1805; the connection is the message's before it
// connects, soup-connection-manager.c:542 and soup-session.c:1795), and emits "starting" just before the request goes out
// on a new or reused one (soup-session.c:1482). The wait for one of the session's connections (two per host and port,
// ten in all: soup-session.c:110-111) is not counted, so a set's request does not run out of time behind another
// request's slow answer; that wait is bounded by the requests ahead of it, each of which holds its connection for at
// most the total time. (Found in the rig: every set waiting behind two sets that answered a byte a second was given up.)
void onStarting(SoupMessage *msg, gpointer data)
{
    static_cast<Renderers::Private *>(data)->onWire(msg);
}

void onNetworkEvent(SoupMessage *msg, GSocketClientEvent, GIOStream *, gpointer data)
{
    static_cast<Renderers::Private *>(data)->onWire(msg);
}

void onBodyData(SoupMessage *msg, guint size, gpointer data)
{
    auto *d = static_cast<Renderers::Private *>(data);
    Renderers::Private::Call *c = d->callOf.value(msg);
    if (!c) {
        return;
    }
    c->bytes += size;
    if (c->bytes > Upnp::AnswerCap && c->why == Upnp::Failure::None) {
        c->why = Upnp::Failure::TooLarge;
        c->whyText = i18nc("@info after a colon: why this computer and a television could not talk; %1 a size in KiB", "the reply exceeded this computer’s limit of %1 KiB", Upnp::AnswerCap / 1024);
        g_cancellable_cancel(c->cancel);
    }
}

void cleanupFetch(Renderers::Private::Fetch *f)
{
    if (f->in) {
        g_object_unref(f->in);
    }
    if (f->msg) {
        g_object_unref(f->msg);
    }
    g_object_unref(f->cancel);
    g_object_unref(f->contextRef);
    delete f;
}

void onFetchRead(GObject *source, GAsyncResult *res, gpointer data);

void readMore(Renderers::Private::Fetch *f)
{
    g_input_stream_read_bytes_async(f->in, 16384, G_PRIORITY_DEFAULT, f->cancel, onFetchRead, f);
}

void onFetchRead(GObject *source, GAsyncResult *res, gpointer data)
{
    auto *f = static_cast<Renderers::Private::Fetch *>(data);
    GError *error = nullptr;
    GBytes *bytes = g_input_stream_read_bytes_finish(G_INPUT_STREAM(source), res, &error);
    if (f->dead) {
        g_clear_error(&error);
        if (bytes) {
            g_bytes_unref(bytes);
        }
        cleanupFetch(f);
        return;
    }
    if (!bytes) {
        const QString what = text(error ? error->message : nullptr);
        g_clear_error(&error);
        f->d->fetchEnded(f, f->why != Upnp::Failure::None ? f->why : Upnp::Failure::Unreachable, what);
        return;
    }
    gsize size = 0;
    const void *p = g_bytes_get_data(bytes, &size);
    if (size == 0) {
        g_bytes_unref(bytes);
        f->d->described(f);
        return;
    }
    f->body.append(static_cast<const char *>(p), qsizetype(size));
    g_bytes_unref(bytes);
    if (f->body.size() > Upnp::DescriptionCap) {
        f->d->fetchEnded(f, Upnp::Failure::TooLarge, QStringLiteral("the description passed %1 KiB and was not read further").arg(Upnp::DescriptionCap / 1024));
        return;
    }
    readMore(f);
}

void onFetchSent(GObject *source, GAsyncResult *res, gpointer data)
{
    auto *f = static_cast<Renderers::Private::Fetch *>(data);
    GError *error = nullptr;
    GInputStream *in = soup_session_send_finish(SOUP_SESSION(source), res, &error);
    if (f->dead) {
        g_clear_error(&error);
        if (in) {
            g_object_unref(in);
        }
        cleanupFetch(f);
        return;
    }
    if (!in) {
        const QString what = text(error ? error->message : nullptr);
        g_clear_error(&error);
        f->d->fetchEnded(f, f->why != Upnp::Failure::None ? f->why : Upnp::Failure::Unreachable, what);
        return;
    }
    f->in = in;
    const guint status = soup_message_get_status(f->msg);
    if (SOUP_STATUS_IS_REDIRECTION(status)) {
        const QString to = text(soup_message_headers_get_one(soup_message_get_response_headers(f->msg), "Location"));
        f->d->fetchEnded(f, Upnp::Failure::Redirect, QStringLiteral("it answered HTTP %1 with a redirect to %2, which is not followed").arg(status).arg(to));
        return;
    }
    if (status != SOUP_STATUS_OK) {
        f->d->fetchEnded(f, Upnp::Failure::Http, QStringLiteral("it answered HTTP %1 %2").arg(status).arg(text(soup_message_get_reason_phrase(f->msg))));
        return;
    }
    readMore(f);
}

void onActionDone(GObject *source, GAsyncResult *res, gpointer data)
{
    auto *c = static_cast<Renderers::Private::Call *>(data);
    GError *error = nullptr;
    GUPnPServiceProxyAction *action = gupnp_service_proxy_call_action_finish(GUPNP_SERVICE_PROXY(source), res, &error);
    if (c->dead) {
        g_clear_error(&error);
        g_object_unref(c->cancel);
        delete c;
        return;
    }
    c->d->callEnded(c, action, error);
    g_clear_error(&error);
}
} // namespace

Renderers::Private::~Private()
{
    for (Call *c : std::as_const(calls)) {
        c->dead = true;
        c->timer.stop();
        g_cancellable_cancel(c->cancel);
        for (SoupMessage *m : std::as_const(c->msgs)) {
            g_signal_handlers_disconnect_by_data(m, this);
        }
    }
    for (Fetch *f : std::as_const(fetches)) {
        f->dead = true;
        f->timer.stop();
        g_cancellable_cancel(f->cancel);
    }
    for (auto &c : contexts) {
        g_signal_handler_disconnect(c->context, c->message);
        g_signal_handler_disconnect(gupnp_context_get_session(c->context), c->queued);
        gssdp_resource_browser_set_active(c->browser, FALSE);
        g_object_unref(c->browser);
        g_object_unref(c->context);
    }
    if (manager) {
        g_signal_handler_disconnect(manager, availableId);
        g_signal_handler_disconnect(manager, unavailableId);
        g_object_unref(manager);
    }
}

void Renderers::Private::note(const QString &key, const QString &line)
{
    // a refusal is said once, and each kind of refusal (the key's word before ':') has its own 256 lines, so a flood of
    // one kind (a thousand forged announcements) cannot silence another (a goodbye forged during a Throw). Found in
    // the rig: after row X1's flood, row B1's ignored goodbye was not logged.
    if (noted.contains(key)) {
        return;
    }
    const QString kind = key.section(QLatin1Char(':'), 0, 0);
    int &count = notedPerKind[kind];
    if (count == 256) {
        ++count;
        qCWarning(THROW) << "SSDP: further refusals of this kind are not logged:" << kind;
        return;
    }
    if (count > 256) {
        return;
    }
    ++count;
    noted.insert(key);
    qCWarning(THROW).noquote() << line;
}

void Renderers::Private::contextAvailable(GUPnPContext *context)
{
    GSSDPClient *client = GSSDP_CLIENT(context);
    const QString iface = text(gssdp_client_get_interface(client));
    const QString host = text(gssdp_client_get_host_ip(client));
    if (QHostAddress(host).isLoopback()) {
        // GUPnP's Linux context manager offers the loopback interface too (gupnp-linux-context-manager.c, INTERFACE_IS_VALID)
        qCDebug(THROW) << "SSDP: not searching on" << iface << host;
        return;
    }
    auto c = std::make_unique<Context>();
    c->d = this;
    c->context = GUPNP_CONTEXT(g_object_ref(context));
    c->iface = iface;
    c->host = host;
    // before the browser, so it runs first (GSSDP's browser connects its own handler when it is made)
    c->message = g_signal_connect(client, "message-received", G_CALLBACK(onMessage), c.get());
    c->queued = g_signal_connect(gupnp_context_get_session(context), "request-queued", G_CALLBACK(onRequestQueued), this);
    c->browser = gssdp_resource_browser_new(client, Upnp::MediaRenderer);
    gssdp_resource_browser_set_active(c->browser, TRUE);
    qCInfo(THROW) << "SSDP: searching for media renderers on" << iface << "(" << host << ")";
    contexts.push_back(std::move(c));
    if (contexts.size() == 1) {
        Q_EMIT q->networkChanged(true);
    }
}

void Renderers::Private::contextUnavailable(GUPnPContext *context)
{
    auto it = std::find_if(contexts.begin(), contexts.end(), [context](const auto &c) {
        return c->context == context;
    });
    if (it == contexts.end()) {
        return;
    }
    Context *c = it->get();
    qCInfo(THROW) << "SSDP: the interface" << c->iface << "(" << c->host << ") went down";
    // what was found on it is reached through it only
    const QStringList ids = sets.keys();
    for (const QString &id : ids) {
        if (sets.value(id)->context == c) {
            removeSet(id, QStringLiteral("network-down"), QStringLiteral("the network it was found on went down"));
        }
    }
    for (auto ci = completing.begin(); ci != completing.end();) {
        if ((*ci)->context == c) {
            (*ci)->context = nullptr;
        }
        ++ci;
    }
    for (Call *call : std::as_const(calls)) {
        if (call->set && call->set->context == c && call->why == Upnp::Failure::None) {
            call->why = Upnp::Failure::Unreachable;
            call->whyText = i18nc("@info after a colon: why this computer and a television could not talk", "the network went down");
            g_cancellable_cancel(call->cancel);
        }
    }
    for (Fetch *f : std::as_const(fetches)) {
        if (f->context == c && f->why == Upnp::Failure::None) {
            f->why = Upnp::Failure::Unreachable;
            g_cancellable_cancel(f->cancel);
        }
    }
    g_signal_handler_disconnect(c->context, c->message);
    gssdp_resource_browser_set_active(c->browser, FALSE);
    g_object_unref(c->browser);
    // the session's bounds stay connected while a cancelled call of it ends; they go with the context's last reference
    g_signal_handler_disconnect(gupnp_context_get_session(c->context), c->queued);
    g_object_unref(c->context);
    contexts.erase(it);
    if (contexts.empty()) {
        qCWarning(THROW) << "SSDP: no network interface is up; searching starts when one comes up";
        Q_EMIT q->networkChanged(false);
    }
}

void Renderers::Private::message(Context *c, int type, SoupMessageHeaders *headers)
{
    // type: GSSDP's _GSSDPMessageType (gssdp-client-private.h): 0 a search, 1 an answer to a search, 2 an announcement
    if (type != 1 && type != 2) {
        return;
    }
    const QByteArray target = header(headers, type == 1 ? "ST" : "NT");
    if (!target.startsWith("urn:schemas-upnp-org:device:MediaRenderer:")) {
        return;
    }
    const QByteArray usn = header(headers, "USN");
    const QString id = usnIdentity(usn);
    if (id.isEmpty()) {
        return;
    }
    // GSSDP's browser keeps every announcement it hears, without a bound (gssdp-resource-browser.c, resource_available): past
    // MaxUsnsBeforeClearing distinct ones on an interface, its cache is emptied and its search starts again
    c->usns.insert(usn);
    if (c->usns.size() > Upnp::MaxUsnsBeforeClearing) {
        c->usns.clear();
        qCWarning(THROW) << "SSDP: more than" << Upnp::MaxUsnsBeforeClearing << "renderers were announced on" << c->iface
                         << "; GSSDP's list of them is emptied";
        GSSDPResourceBrowser *browser = c->browser;
        g_object_ref(browser);
        QTimer::singleShot(0, q, [browser] {
            gssdp_resource_browser_set_active(browser, FALSE);
            gssdp_resource_browser_set_active(browser, TRUE);
            g_object_unref(browser);
        });
    }
    const QHostAddress from = c->from;
    const QByteArray nts = header(headers, "NTS");
    const auto known = sets.constFind(id);
    if (type == 2 && nts == "ssdp:byebye") {
        if (known != sets.constEnd()) {
            if (from.isEqual((*known)->device.address, QHostAddress::ConvertV4MappedToIPv4)) {
                if ((*known)->held) {
                    // a set in a Throw: any host on the network can send a goodbye from the set's address, so the Throw asks
                    // the set (one question at a time) and ends only when it does not answer; a flood of them is logged
                    // under the per-kind budget
                    q->log(id, QStringLiteral("heldbye"),
                         QStringLiteral("SSDP: a goodbye for %1 while a Throw to it runs: it is asked whether it is there").arg((*known)->device.name));
                    Q_EMIT q->goodbyeHeard(id);
                } else {
                    removeSet(id, QStringLiteral("byebye"), QStringLiteral("it said goodbye on the network"));
                }
            } else {
                note(QStringLiteral("bye:") + id + from.toString(),
                     QStringLiteral("SSDP: ignored a goodbye for %1 sent from %2, not its address %3")
                         .arg((*known)->device.name, from.toString(), (*known)->device.address.toString()));
            }
        }
        return;
    }
    if (type == 2 && nts != "ssdp:alive" && nts != "ssdp:update") {
        return;
    }
    const int maxAge = maxAgeOf(header(headers, "CACHE-CONTROL"));
    if (known != sets.constEnd()) {
        // a set's announcement keeps it listed only when it comes from the set's own address
        if (from.isEqual((*known)->device.address, QHostAddress::ConvertV4MappedToIPv4)) {
            (*known)->expires = QDateTime::currentMSecsSinceEpoch() + qint64(maxAge) * 1000;
        } else {
            note(QStringLiteral("alive:") + id + from.toString(),
                 QStringLiteral("SSDP: ignored an announcement of %1 sent from %2, not its address %3")
                     .arg((*known)->device.name, from.toString(), (*known)->device.address.toString()));
        }
        return;
    }
    if (fetches.contains(id) || completing.contains(id)) {
        return;
    }
    if (sets.size() + fetches.size() + completing.size() >= Upnp::MaxSets) {
        note(QStringLiteral("full:") + id, QStringLiteral("SSDP: %1 at %2 is not read: %3 televisions are listed or being read").arg(id, from.toString(), QString::number(Upnp::MaxSets)));
        // the page says that more televisions were announced than are listed, for as long as the max-age this one announced
        // (continuation 3, settled 4)
        moreUntil = std::max(moreUntil, QDateTime::currentMSecsSinceEpoch() + qint64(maxAge) * 1000);
        if (!moreSaid) {
            moreSaid = true;
            Q_EMIT q->moreThanListedChanged(true);
        }
        return;
    }
    const QString locationText = QString::fromUtf8(header(headers, "LOCATION"));
    const QUrl location(locationText);
    // an answer cannot send the daemon to another computer: the description is read only from the address that answered
    if (!onAddress(location, from)) {
        note(QStringLiteral("location:") + id + from.toString(),
             QStringLiteral("SSDP: ignored the renderer %1: its description %2 is not on the address that answered, %3").arg(id, locationText, from.toString()));
        return;
    }
    fetch(c, id, from, location, maxAge);
}

void Renderers::Private::fetch(Context *c, const QString &id, const QHostAddress &from, const QUrl &location, int maxAge)
{
    SoupMessage *msg = soup_message_new("GET", location.toEncoded().constData());
    if (!msg) {
        note(QStringLiteral("nourl:") + id + from.toString(),
             QStringLiteral("SSDP: the description of %1 at %2 cannot be asked for: libsoup does not take its address %3").arg(id, from.toString(), location.toString()));
        return;
    }
    // no redirect is followed: a description comes from the address that answered, or not at all
    soup_message_add_flags(msg, SOUP_MESSAGE_NO_REDIRECT);
    auto *f = new Fetch;
    f->d = this;
    f->id = id;
    f->from = from;
    f->location = location.toString();
    f->context = c;
    f->contextRef = GUPNP_CONTEXT(g_object_ref(c->context));
    f->maxAge = maxAge;
    f->cancel = g_cancellable_new();
    f->msg = msg;
    f->timer.setSingleShot(true);
    // the whole description within the total time, not only the gaps between its bytes
    QObject::connect(&f->timer, &QTimer::timeout, [f] {
        if (f->why == Upnp::Failure::None) {
            f->why = Upnp::Failure::NoAnswer;
        }
        g_cancellable_cancel(f->cancel);
    });
    fetches.insert(id, f);
    fetchOf.insert(msg, f);
    // the total time starts when the request has a connection (onWire)
    g_signal_connect(msg, "network-event", G_CALLBACK(onNetworkEvent), this);
    g_signal_connect(msg, "starting", G_CALLBACK(onStarting), this);
    soup_session_send_async(gupnp_context_get_session(c->context), msg, G_PRIORITY_DEFAULT, f->cancel, onFetchSent, f);
}

void Renderers::Private::fetchEnded(Fetch *f, Upnp::Failure why, const QString &what)
{
    f->timer.stop();
    QString words = what;
    if (why == Upnp::Failure::NoAnswer) {
        words = QStringLiteral("it was not read whole within %1 seconds").arg(Upnp::TotalTimeMs / 1000);
    }
    if (why != Upnp::Failure::None) {
        note(QStringLiteral("fetch:") + f->id + f->from.toString() + words,
             QStringLiteral("SSDP: the description of %1 at %2 was not read: %3").arg(f->id, f->from.toString(), words));
    }
    fetches.remove(f->id);
    fetchOf.remove(f->msg);
    cleanupFetch(f);
    roomAgain();
}

void Renderers::Private::described(Fetch *f)
{
    f->timer.stop();
    const QString id = f->id;
    const QHostAddress from = f->from;
    auto refuse = [this, f](const QString &why) {
        fetchEnded(f, Upnp::Failure::Malformed, why);
    };
    // no external entity or DTD is fetched (XML_PARSE_NONET, no DTDLOAD), and no recovery: a description that is not
    // well-formed is not listed
    xmlDoc *doc = xmlReadMemory(f->body.constData(), int(f->body.size()), f->location.toUtf8().constData(), nullptr,
                                XML_PARSE_NONET | XML_PARSE_NOERROR | XML_PARSE_NOWARNING);
    if (!doc) {
        refuse(QStringLiteral("it is not well-formed XML"));
        return;
    }
    xmlNode *root = xmlDocGetRootElement(doc);
    xmlNode *deviceNode = child(root, "device");
    if (!deviceNode) {
        xmlFreeDoc(doc);
        refuse(QStringLiteral("it has no device element"));
        return;
    }
    const QString urlBaseText = content(child(root, "URLBase"));
    const QUrl base = urlBaseText.isEmpty() ? QUrl(f->location) : QUrl(urlBaseText);
    if (!urlBaseText.isEmpty() && !onAddress(base, from)) {
        // said with the set's name, as the control URLs' refusal is (continuation 3, finding 17)
        const QString named = content(child(deviceNode, "friendlyName"));
        xmlFreeDoc(doc);
        refuse(QStringLiteral("%1 (%2): its URLBase %3 is not on the address that answered").arg(named.isEmpty() ? id : named, id, urlBaseText));
        return;
    }
    const QString deviceType = content(child(deviceNode, "deviceType"));
    const QString udn = content(child(deviceNode, "UDN"));
    const QString udnId = udn.startsWith(QLatin1String("uuid:")) ? udn.mid(5) : udn;
    // the identity the device announces is the one its description gives (kcm-ums's controller checks the same)
    if (udnId != id) {
        xmlFreeDoc(doc);
        refuse(QStringLiteral("its UDN %1 is not the USN it announced").arg(udn));
        return;
    }
    if (!deviceType.startsWith(QLatin1String("urn:schemas-upnp-org:device:MediaRenderer:"))) {
        xmlFreeDoc(doc);
        refuse(QStringLiteral("it is a %1, not a media renderer").arg(deviceType));
        return;
    }
    Device d;
    d.dlna = true;
    d.id = id;
    d.address = from;
    d.location = f->location;
    d.port = quint16(QUrl(f->location).port(80));
    d.host = QUrl(f->location).host();
    d.name = content(child(deviceNode, "friendlyName"));
    d.manufacturer = content(child(deviceNode, "manufacturer"));
    d.model = content(child(deviceNode, "modelName"));
    if (d.name.isEmpty()) {
        d.name = d.model.isEmpty() ? id : d.model;
    }

    GUri *uri = g_uri_parse(base.toEncoded().constData(), G_URI_FLAGS_NONE, nullptr);
    GUPnPXMLDoc *xml = gupnp_xml_doc_new(doc); // takes the document
    auto set = std::make_shared<Set>();
    set->context = f->context;
    // GUPnP's own device proxy over the description read here (the public construct properties its resource factory sets)
    set->proxy = GUPNP_DEVICE_PROXY(g_object_new(GUPNP_TYPE_DEVICE_PROXY, "resource-factory", gupnp_resource_factory_get_default(), "context",
                                                 f->contextRef, "location", f->location.toUtf8().constData(), "udn", udn.toUtf8().constData(),
                                                 "url-base", uri, "document", xml, "element", deviceNode, nullptr));
    g_object_unref(xml);
    if (uri) {
        g_uri_unref(uri);
    }
    for (int s = 0; s < 3; ++s) {
        const auto service = Service(s);
        GUPnPServiceInfo *info = gupnp_device_info_get_service(GUPNP_DEVICE_INFO(set->proxy), serviceType(service));
        if (!info) {
            continue;
        }
        char *control = gupnp_service_info_get_control_url(info);
        const QUrl url(text(control));
        g_free(control);
        // every control URL on the address that answered: a set cannot send this computer's requests to another one
        if (!onAddress(url, from)) {
            g_object_unref(info);
            refuse(QStringLiteral("%1 (%2): its %3 control URL %4 is not on the address that answered").arg(d.name, id, serviceWord(service), url.toString()));
            return;
        }
        set->services[s] = GUPNP_SERVICE_PROXY(info);
        (service == Service::AVTransport ? d.avTransport : service == Service::RenderingControl ? d.renderingControl : d.connectionManager) = url.toString();
    }
    if (!set->services[int(Service::AVTransport)] || !set->services[int(Service::ConnectionManager)]) {
        refuse(QStringLiteral("%1 has no AVTransport or ConnectionManager service").arg(d.name));
        return;
    }
    set->device = d;
    const int maxAge = f->maxAge;
    fetches.remove(id);
    fetchOf.remove(f->msg);
    cleanupFetch(f);
    completing.insert(id, set);
    list(set, maxAge);
}

void Renderers::Private::list(const std::shared_ptr<Set> &set, int maxAge)
{
    // what it plays: ConnectionManager:1 2.4.1, the Sink list (2.2.2); http-get entries and "*" (2.5.2), every one of them
    // (the answer's own size is bounded: AnswerCap)
    callSet(set, Service::ConnectionManager, QStringLiteral("GetProtocolInfo"), {}, {QStringLiteral("Source"), QStringLiteral("Sink")}, q,
            [this, set, maxAge](const Upnp::Answer &a) {
        Device &d = set->device;
        if (a.ok) {
            const QStringList entries = a.values.value(QStringLiteral("Sink")).split(QLatin1Char(','), Qt::SkipEmptyParts);
            for (const QString &raw : entries) {
                const QString entry = raw.trimmed();
                const QString protocol = entry.section(QLatin1Char(':'), 0, 0);
                if (protocol == QLatin1String("http-get") || protocol == QLatin1String("*")) {
                    d.sink << entry;
                }
            }
            qCInfo(THROW) << "SSDP:" << d.name << "lists" << entries.size() << "formats";
        } else {
            d.sinkError = a.failure == Upnp::Failure::Fault ? i18nc("@info after a colon: why this computer and a television could not talk; %1 the television's own words, %2 its error number", "%1 (error %2)", a.error, a.errorCode) : a.error;
            d.sinkCompressed = a.failure == Upnp::Failure::Compressed;
        }
        completing.remove(d.id);
        if (!set->context) {
            roomAgain();
            return; // its network went down meanwhile
        }
        set->expires = QDateTime::currentMSecsSinceEpoch() + qint64(maxAge) * 1000;
        sets.insert(d.id, set);
        qCInfo(THROW) << "SSDP: found the renderer" << d.name << "(" << d.manufacturer << d.model << ") at" << d.address.toString() << "with"
                      << d.sink.size() << "http-get formats" << (d.sinkError.isEmpty() ? QString() : d.sinkError);
        Q_EMIT q->deviceAdded(d);
    });
}

void Renderers::Private::removeSet(const QString &id, const QString &code, const QString &why)
{
    const auto set = sets.take(id);
    if (!set) {
        return;
    }
    qCInfo(THROW) << "SSDP: renderer" << set->device.name << "(" << id << ") is no longer listed:" << why;
    Q_EMIT q->deviceRemoved(id, code);
    roomAgain();
}

void Renderers::Private::roomAgain()
{
    // a television announced while the list was full is read at its next announcement now that there is room, so the
    // page no longer says that more were announced than are listed
    if (moreSaid && sets.size() + fetches.size() + completing.size() < Upnp::MaxSets) {
        moreSaid = false;
        moreUntil = 0;
        qCInfo(THROW) << "SSDP: the list of televisions has room again";
        Q_EMIT q->moreThanListedChanged(false);
    }
}

void Renderers::Private::expire()
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (moreSaid && now >= moreUntil) {
        moreSaid = false;
        Q_EMIT q->moreThanListedChanged(false);
    }
    roomAgain();
    const QStringList ids = sets.keys();
    for (const QString &id : ids) {
        const auto set = sets.value(id);
        if (set->expires >= now) {
            continue;
        }
        if (set->held) {
            // a set in a Throw stays: the Throw's polls tell whether it answers
            if (!set->heldNoted) {
                set->heldNoted = true;
                qCInfo(THROW) << "SSDP:" << set->device.name << "was not announced again in time; kept while it is thrown to";
            }
            continue;
        }
        removeSet(id, QStringLiteral("expired"), QStringLiteral("it was not announced again in time"));
    }
}

void Renderers::Private::callSet(const std::shared_ptr<Set> &set, Service service, const QString &action,
                                 const QList<QPair<QString, QString>> &arguments, const QStringList &outs, QObject *context, Upnp::Reply reply)
{
    GUPnPServiceProxy *proxy = set->services[int(service)];
    if (!proxy) {
        Upnp::Answer a;
        a.failure = Upnp::Failure::NoService;
        qCWarning(THROW) << set->device.name << "missing service" << serviceWord(service);
        a.error = service == Service::AVTransport ? i18nc("@info after a colon: why this computer and a television could not talk", "the television does not offer remote playback control")
                                                : i18nc("@info after a colon: why this computer and a television could not talk", "the television does not offer the requested feature");
        QTimer::singleShot(0, context, [reply, a] {
            reply(a);
        });
        return;
    }
    auto *c = new Call;
    c->d = this;
    c->set = set;
    c->context = context;
    c->reply = std::move(reply);
    c->outs = outs;
    c->action = action;
    c->host = set->device.address;
    c->cancel = g_cancellable_new();
    c->timer.setSingleShot(true);
    QObject::connect(&c->timer, &QTimer::timeout, [c] {
        if (c->why == Upnp::Failure::None) {
            c->why = Upnp::Failure::NoAnswer;
            c->whyText = i18nc("@info after a colon: why this computer and a television could not talk; %1 a number of seconds", "the complete reply did not arrive within %1 seconds", Upnp::TotalTimeMs / 1000);
        }
        g_cancellable_cancel(c->cancel);
    });
    GList *names = nullptr;
    GList *values = nullptr;
    for (const auto &[name, value] : arguments) {
        names = g_list_append(names, g_strdup(name.toUtf8().constData()));
        auto *v = g_new0(GValue, 1);
        g_value_init(v, G_TYPE_STRING);
        g_value_set_string(v, value.toUtf8().constData());
        values = g_list_append(values, v);
    }
    GUPnPServiceProxyAction *a = gupnp_service_proxy_action_new_from_list(action.toUtf8().constData(), names, values);
    g_list_free_full(names, g_free);
    for (GList *l = values; l; l = l->next) {
        g_value_unset(static_cast<GValue *>(l->data));
        g_free(l->data);
    }
    g_list_free(values);
    calls.insert(c);
    // the total time starts when GUPnP's request has a connection (queued(), onWire)
    // the message GUPnP queues inside this call is this call's (queued())
    armed = c;
    gupnp_service_proxy_call_action_async(proxy, a, c->cancel, onActionDone, c);
    armed = nullptr;
    gupnp_service_proxy_action_unref(a);
}

void Renderers::Private::onWire(SoupMessage *msg)
{
    // started once: a call's retry with M-POST keeps the clock of its first request
    if (Fetch *f = fetchOf.value(msg); f && !f->dead && !f->timer.isActive() && f->why == Upnp::Failure::None) {
        f->timer.start(Upnp::TotalTimeMs);
    }
    if (Call *c = callOf.value(msg); c && !c->dead && !c->timer.isActive() && c->why == Upnp::Failure::None && !c->clockStarted) {
        c->clockStarted = true;
        c->timer.start(Upnp::TotalTimeMs);
    }
}

void Renderers::Private::queued(SoupMessage *msg)
{
    // every request of a GUPnP context's session: no redirect is followed (libsoup's session follows them by default)
    soup_message_add_flags(msg, SOUP_MESSAGE_NO_REDIRECT);
    if (fetchOf.contains(msg)) {
        return; // a description is read through libsoup's content decoder and counted as decoded (onFetchRead)
    }
    // a SOAP answer is read whole by GUPnP (soup_session_send_and_read): its decoded bytes cannot be counted as they come,
    // so no content coding is asked for. GUPnP asks for gzip itself (gupnp-service-proxy.c:450, "Accept-Encoding: gzip"):
    // the header is replaced by "identity", and libsoup's decoder is disabled for the message (soup-session.c:2395 skips
    // a disabled content processor), so the bytes onBodyData counts are the answer's own. Removing the header would have
    // asked for anything: RFC 9110 12.5.3, "If no Accept-Encoding header field is in the request, any content coding is
    // considered acceptable by the user agent"; with it, "An "identity" token is used as a synonym for "no encoding" in
    // order to communicate when no encoding is preferred", and "If a non-empty Accept-Encoding header field is present in
    // a request and none of the available representations for the response have a content coding that is listed as
    // acceptable, the origin server SHOULD send a response without any content coding unless the identity coding is
    // indicated as unacceptable". A set that compresses all the same is told so (callEnded)
    soup_message_headers_replace(soup_message_get_request_headers(msg), "Accept-Encoding", "identity");
    soup_message_disable_feature(msg, SOUP_TYPE_CONTENT_DECODER);
    Call *c = armed;
    if (!c) {
        // GUPnP's own retry with M-POST after a 405 (gupnp-service-proxy.c, action_task_got_response): the same call
        GUri *uri = soup_message_get_uri(msg);
        for (Call *call : std::as_const(calls)) {
            SoupMessage *last = call->msgs.isEmpty() ? nullptr : call->msgs.constLast();
            if (last && soup_message_get_status(last) == SOUP_STATUS_METHOD_NOT_ALLOWED && soup_uri_equal(soup_message_get_uri(last), uri)) {
                c = call;
                callOf.remove(last);
                break;
            }
        }
    }
    if (!c) {
        qCWarning(THROW) << "UPnP: a request this daemon did not make was queued:" << soup_message_get_method(msg);
        return;
    }
    c->msgs.append(msg);
    callOf.insert(msg, c);
    g_signal_connect(msg, "got-body-data", G_CALLBACK(onBodyData), this);
    g_signal_connect(msg, "network-event", G_CALLBACK(onNetworkEvent), this);
    g_signal_connect(msg, "starting", G_CALLBACK(onStarting), this);
    // the control URL was checked when the set was read; a request that would leave the set's address is not sent
    const QString host = text(g_uri_get_host(soup_message_get_uri(msg)));
    if (!sameHost(host, c->host) && c->why == Upnp::Failure::None) {
        c->why = Upnp::Failure::Foreign;
        c->whyText = i18nc("@info after a colon: why this computer and a television could not talk; %1 and %2 network addresses", "the request would go to %1, not to the television's address %2", host, c->host.toString());
        g_cancellable_cancel(c->cancel);
    }
}

void Renderers::Private::callEnded(Call *c, GUPnPServiceProxyAction *action, GError *error)
{
    c->timer.stop();
    Upnp::Answer a;
    SoupMessage *last = c->msgs.isEmpty() ? nullptr : c->msgs.constLast();
    const char *coding = last ? soup_message_headers_get_one(soup_message_get_response_headers(last), "Content-Encoding") : nullptr;
    if (error) {
        qCWarning(THROW) << "UPnP" << error->code << text(error->message);
    }
    if (c->why != Upnp::Failure::None) {
        a.failure = c->why;
        a.error = c->whyText;
    } else if (coding && qstricmp(coding, "identity") != 0) {
        // no content coding was asked for (queued): an answer in one is not decoded, so it is not read
        a.failure = Upnp::Failure::Compressed;
        qCWarning(THROW) << "Content-Encoding" << text(coding);
        a.error = i18nc("@info after a colon: why this computer and a television could not talk", "the reply was compressed in a form this computer did not request and cannot read");
    } else if (error && error->domain == GUPNP_CONTROL_ERROR) {
        // the set's own fault: UPnP errorCode and errorDescription (gupnp-service-proxy-action.c, check_response)
        a.failure = Upnp::Failure::Fault;
        a.errorCode = error->code;
        a.error = text(error->message);
    } else if (error && error->domain == GUPNP_SERVER_ERROR) {
        const guint status = last ? soup_message_get_status(last) : 0;
        a.errorCode = int(status);
        if (SOUP_STATUS_IS_REDIRECTION(status)) {
            a.failure = Upnp::Failure::Redirect;
            qCWarning(THROW) << status << text(soup_message_headers_get_one(soup_message_get_response_headers(last), "Location"));
            a.error = i18nc("@info after a colon: why this computer and a television could not talk", "the television referred this computer to another address");
        } else if (status != SOUP_STATUS_OK && status != SOUP_STATUS_INTERNAL_SERVER_ERROR) {
            a.failure = Upnp::Failure::Http;
            a.error = i18nc("@info after a colon: why this computer and a television could not talk; %1 an HTTP error number", "the television reported error %1", status);
        } else {
            a.failure = Upnp::Failure::Malformed;
            a.error = i18nc("@info after a colon: why this computer and a television could not talk", "the reply was not in the expected format");
        }
    } else if (error) {
        a.failure = Upnp::Failure::Unreachable;
        a.error = text(error->message);
    } else if (action) {
        GList *names = nullptr;
        GList *types = nullptr;
        for (const QString &out : std::as_const(c->outs)) {
            names = g_list_append(names, g_strdup(out.toUtf8().constData()));
            types = g_list_append(types, GSIZE_TO_POINTER(G_TYPE_STRING));
        }
        GList *values = nullptr;
        GError *resultError = nullptr;
        if (gupnp_service_proxy_action_get_result_list(action, names, types, &values, &resultError)) {
            a.ok = true;
            int i = 0;
            for (GList *l = values; l; l = l->next, ++i) {
                auto *v = static_cast<GValue *>(l->data);
                a.values.insert(c->outs.value(i), text(g_value_get_string(v)));
                g_value_unset(v);
                g_free(v);
            }
            g_list_free(values);
        } else {
            a.failure = Upnp::Failure::Malformed;
            qCWarning(THROW) << text(resultError ? resultError->message : nullptr);
            a.error = i18nc("@info after a colon: why this computer and a television could not talk", "the reply did not contain the requested information");
            g_clear_error(&resultError);
        }
        g_list_free_full(names, g_free);
        g_list_free(types);
    }
    for (SoupMessage *m : std::as_const(c->msgs)) {
        callOf.remove(m);
    }
    if (last) {
        g_signal_handlers_disconnect_by_data(last, this);
    }
    calls.remove(c);
    QPointer<QObject> context = c->context;
    Upnp::Reply reply = std::move(c->reply);
    g_object_unref(c->cancel);
    delete c;
    if (context) {
        reply(a);
    }
}

Renderers::Renderers(QObject *parent)
    : QObject(parent)
    , d(std::make_unique<Private>())
{
    d->q = this;
    d->searchTimer.setInterval(Upnp::SearchEveryMs);
    connect(&d->searchTimer, &QTimer::timeout, this, [this] {
        // a repeat search every 120 s (row 888, continuation 2): GSSDP sends it when no search of its own runs
        for (const auto &c : d->contexts) {
            gssdp_resource_browser_rescan(c->browser);
        }
    });
    d->expiry.setInterval(10000);
    connect(&d->expiry, &QTimer::timeout, this, [this] {
        d->expire();
    });
}

Renderers::~Renderers() = default;

bool Renderers::start()
{
    // an announcement's sender is known only from GSSDP's "message-received" signal, which gssdp-client.c:797-806 marks
    // "Stability: Private"; neither GSSDP 1.6 nor GUPnP 1.6 has a public way to it (continuation 3, finding 11). The package
    // bounds libgssdp to the 1.6 series it was read in (debian/control), and discovery does not run, and says why, when the
    // signal is not the one read: four arguments, the sender's address, its port, the message type and its headers
    // g_signal_lookup finds a type's signals only once its class exists (GLib's documentation of g_signal_lookup)
    gpointer clientClass = g_type_class_ref(GSSDP_TYPE_CLIENT);
    const guint signalId = g_signal_lookup("message-received", GSSDP_TYPE_CLIENT);
    GSignalQuery query{};
    if (signalId) {
        g_signal_query(signalId, &query);
    }
    g_type_class_unref(clientClass);
    const auto param = [&query](guint i) {
        return query.param_types[i] & ~G_SIGNAL_TYPE_STATIC_SCOPE;
    };
    if (!signalId || query.n_params != 4 || param(0) != G_TYPE_STRING || param(1) != G_TYPE_UINT || param(2) != G_TYPE_INT
        || param(3) != soup_message_headers_get_type()) {
        qCWarning(THROW) << "GSSDP message-received parameters do not match";
        m_error = i18nc("@info whole sentences after 'This computer cannot search for televisions.'", "Install system updates, log out and log in again, then try again. If the problem continues, report it to Sparky Stereo OS.");
        return false;
    }
    // UDA 1.0 and IPv4, as the edition's control points use (kcm-ums); port 0: a control point serves nothing
    d->manager = gupnp_context_manager_create_full(GSSDP_UDA_VERSION_1_0, G_SOCKET_FAMILY_IPV4, 0);
    if (!d->manager) {
        qCWarning(THROW) << "GUPnP cannot watch the network interfaces";
        m_error = i18nc("@info a whole sentence after 'This computer cannot search for televisions.'", "The television discovery service could not start.");
        return false;
    }
    d->availableId = g_signal_connect(d->manager, "context-available", G_CALLBACK(onContextAvailable), d.get());
    d->unavailableId = g_signal_connect(d->manager, "context-unavailable", G_CALLBACK(onContextUnavailable), d.get());
    d->searchTimer.start();
    d->expiry.start();
    return true;
}

bool Renderers::networkUp() const
{
    return !d->contexts.empty();
}

QList<Device> Renderers::devices() const
{
    QList<Device> list;
    for (const auto &set : std::as_const(d->sets)) {
        list.append(set->device);
    }
    return list;
}

std::optional<Device> Renderers::device(const QString &id) const
{
    const auto set = d->sets.value(id);
    if (!set) {
        return std::nullopt;
    }
    return set->device;
}

void Renderers::forget(const QString &id, const QString &code, const QString &why)
{
    d->removeSet(id, code, why);
}

void Renderers::log(const QString &id, const QString &kind, const QString &line)
{
    const auto set = d->sets.value(id);
    if (!set || !set->held) {
        return;
    }
    int &count = set->goodbyeLines[kind];
    if (count < 256) {
        ++count;
        qCWarning(THROW).noquote() << line;
    } else if (count == 256) {
        ++count;
        qCWarning(THROW) << "SSDP: further refusals of this kind are not logged:" << kind << id;
    }
}

bool Renderers::moreThanListed() const
{
    return d->moreSaid;
}

void Renderers::hold(const QString &id, bool held)
{
    if (const auto set = d->sets.value(id)) {
        set->goodbyeLines.clear();
        set->held = held;
        set->heldNoted = false;
    }
}

void Renderers::call(const QString &deviceId, Service service, const QString &action, const QList<QPair<QString, QString>> &arguments,
                     const QStringList &outs, QObject *context, Upnp::Reply reply)
{
    const auto set = d->sets.value(deviceId);
    if (!set) {
        Upnp::Answer a;
        a.failure = Upnp::Failure::NoService;
        a.error = i18nc("@info after a colon: why this computer and a television could not talk", "the television is no longer listed on the network");
        QTimer::singleShot(0, context, [reply, a] {
            reply(a);
        });
        return;
    }
    d->callSet(set, service, action, arguments, outs, context, std::move(reply));
}

} // namespace Throw
