// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "coolingservice.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>

#include <fcntl.h>
#include <unistd.h>

namespace
{
const QString Helper = QStringLiteral("org.sparkylinux.sparkystereo.CoolerControl");
const QString HelperPath = QStringLiteral("/org/sparkylinux/sparkystereo/CoolerControl");
// The helper answers at once for the active local session; a session polkit asks the administrator about is refused
// with Denied by the policy's "auth_admin" only after the agent's answer, so the call may take as long as a person does.
constexpr int ConnectTimeout = 120000;
}

CoolingService::CoolingService(QObject *parent)
    : QObject(parent)
{
}

void CoolingService::setState(State state)
{
    if (m_state != state) {
        m_state = state;
        Q_EMIT stateChanged();
    }
}

void CoolingService::request(const QByteArray &method, const QString &path, const QByteArray &body, Done done)
{
    m_queue.enqueue({method, path, body, std::move(done)});
    if (m_socket && m_socket->state() == QLocalSocket::ConnectedState) {
        sendNext();
    } else {
        open();
    }
}

void CoolingService::reconnect()
{
    if (m_socket) {
        m_socket->disconnect(this);
        m_socket->abort();
        m_socket->deleteLater();
        m_socket.clear();
    }
    m_inFlight = false;
    m_buffer.clear();
    m_response.reset();
    open();
}

void CoolingService::open()
{
    if (m_opening || (m_socket && m_socket->state() == QLocalSocket::ConnectedState)) {
        return;
    }
    m_opening = true;
    setState(Connecting);
    auto message = QDBusMessage::createMethodCall(Helper, HelperPath, Helper, QStringLiteral("Connect"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message, ConnectTimeout), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        m_opening = false;
        const QDBusPendingReply<QDBusUnixFileDescriptor> reply = *call;
        if (reply.isError()) {
            const QString name = reply.error().name();
            if (name == Helper + QLatin1String(".Stopped")) {
                setState(Stopped);
            } else if (name == Helper + QLatin1String(".Denied")) {
                setState(Denied);
            } else if (name == Helper + QLatin1String(".Busy")) {
                setState(Busy);
            } else if (name == QLatin1String("org.freedesktop.DBus.Error.ServiceUnknown") || name.startsWith(QLatin1String("org.freedesktop.DBus.Error.Spawn"))
                       || name == QLatin1String("org.freedesktop.DBus.Error.NameHasNoOwner")) {
                setState(HelperMissing);
            } else {
                setState(Unexpected);
            }
            failAll();
            return;
        }
        if (!reply.value().isValid()) {
            setState(Unexpected);
            failAll();
            return;
        }
        // The reply's copy closes with it; the socket takes one of its own.
        connected(fcntl(reply.value().fileDescriptor(), F_DUPFD_CLOEXEC, 3));
    });
}

void CoolingService::connected(int descriptor)
{
    if (descriptor < 0) {
        setState(Unexpected);
        failAll();
        return;
    }
    auto *socket = new QLocalSocket(this);
    if (!socket->setSocketDescriptor(descriptor, QLocalSocket::ConnectedState, QIODevice::ReadWrite)) {
        ::close(descriptor);
        socket->deleteLater();
        setState(Unexpected);
        failAll();
        return;
    }
    m_socket = socket;
    m_buffer.clear();
    m_response.reset();
    m_inFlight = false;
    connect(socket, &QLocalSocket::readyRead, this, &CoolingService::readAnswer);
    connect(socket, &QLocalSocket::disconnected, this, &CoolingService::lost);
    setState(Ready);
    sendNext();
}

void CoolingService::sendNext()
{
    if (m_inFlight || m_queue.isEmpty() || !m_socket || m_socket->state() != QLocalSocket::ConnectedState) {
        return;
    }
    const Call &call = m_queue.head();
    QByteArray head = call.method + ' ' + call.path.toUtf8() + " HTTP/1.1\r\nHost: coolercontrold\r\nAccept: application/json\r\n";
    if (!call.body.isNull()) {
        head += "Content-Type: application/json\r\n";
    }
    head += "Content-Length: " + QByteArray::number(call.body.size()) + "\r\n\r\n";
    m_inFlight = true;
    m_socket->write(head + call.body);
}

void CoolingService::readAnswer()
{
    m_buffer += m_socket->readAll();
    while (m_inFlight) {
        const HttpResponse::Result result = m_response.feed(m_buffer);
        if (result == HttpResponse::NeedMore) {
            return;
        }
        Call call = m_queue.dequeue();
        m_inFlight = false;
        if (result == HttpResponse::Malformed) {
            m_queue.prepend(call);
            setState(Unexpected);
            reconnect();
            return;
        }
        const int status = m_response.status();
        const QByteArray challenge = m_response.header("x-cc-challenge");
        const QByteArray body = m_response.body();
        m_response.reset();
        // The connection's grant has ended (its time, a logout, a password change): one new connection, then the same request.
        if (status == 401 && challenge == "session" && !call.retried) {
            call.retried = true;
            m_queue.prepend(call);
            reconnect();
            return;
        }
        if (call.done) {
            call.done(status, body);
        }
        sendNext();
    }
}

void CoolingService::lost()
{
    // The service stopped, or closed the connection when its grant ended: what was asked is asked again on a new one, once.
    // With nothing asked the state stays Connecting with no connection (idle()), and the page's next reading asks for one.
    if (m_inFlight && !m_queue.isEmpty()) {
        if (m_queue.head().retried) {
            Call call = m_queue.dequeue();
            if (call.done) {
                call.done(0, {});
            }
        } else {
            m_queue.head().retried = true;
        }
    }
    m_inFlight = false;
    if (m_socket) {
        m_socket->disconnect(this);
        m_socket->deleteLater();
        m_socket.clear();
    }
    if (!m_queue.isEmpty()) {
        open();
    } else {
        setState(Connecting);
    }
}

void CoolingService::failAll()
{
    QQueue<Call> calls;
    calls.swap(m_queue);
    m_inFlight = false;
    for (const Call &call : std::as_const(calls)) {
        if (call.done) {
            call.done(0, {});
        }
    }
}
