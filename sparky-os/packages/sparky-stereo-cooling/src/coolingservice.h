// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include "httpresponse.h"

#include <QLocalSocket>
#include <QObject>
#include <QPointer>
#include <QQueue>

#include <functional>

// The page's way to the cooling service: the bus helper (org.sparkylinux.sparkystereo.CoolerControl, method Connect) asks
// polkit about this program and hands it a connection the service has bound to the active session's cooling grant; the
// service's API is spoken on that connection, HTTP/1.1, one request at a time. No address, port, certificate or password.
// Nothing here waits: the bus call and the socket are asynchronous, and every answer comes back through a callback.
class CoolingService : public QObject
{
    Q_OBJECT

public:
    enum State {
        Connecting,
        Ready,
        Stopped, // the service is not running: nothing listens on its root socket
        Denied, // this session is not the active local one (polkit said no)
        Busy, // the service or the helper is serving too many programs at once
        HelperMissing, // the bus helper is not installed or could not start
        Unexpected, // an answer of a form this page does not read
    };
    Q_ENUM(State)

    using Done = std::function<void(int status, const QByteArray &body)>;

    explicit CoolingService(QObject *parent = nullptr);

    State state() const
    {
        return m_state;
    }

    // Queues a request; opens the connection first when there is none. `status` is 0 when no answer could be had (the state says why).
    void request(const QByteArray &method, const QString &path, const QByteArray &body, Done done);
    // Asks for a new connection now (after the service was started, or the person pressed Try Again).
    void reconnect();
    // No connection and none being asked for: the service closed an idle one (its grant ended, or it stopped).
    bool idle() const
    {
        return !m_opening && !(m_socket && m_socket->state() == QLocalSocket::ConnectedState);
    }

Q_SIGNALS:
    void stateChanged();

private:
    struct Call {
        QByteArray method;
        QString path;
        QByteArray body;
        Done done;
        bool retried = false;
    };

    void open();
    void connected(int descriptor);
    void setState(State state);
    void sendNext();
    void readAnswer();
    void lost();
    void failAll();

    State m_state = Connecting;
    bool m_opening = false;
    QPointer<QLocalSocket> m_socket;
    QQueue<Call> m_queue;
    bool m_inFlight = false;
    QByteArray m_buffer;
    HttpResponse m_response;
};
