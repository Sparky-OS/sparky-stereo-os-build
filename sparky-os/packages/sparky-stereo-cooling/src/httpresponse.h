// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <QByteArray>
#include <QMap>

// One HTTP/1.1 response read from a stream (RFC 9112): the status line, the header fields, and a body
// framed by Content-Length or by chunked transfer coding. The cooling service answers its API with these two;
// a response that has neither carries no body here (the page never asks for one that streams).
class HttpResponse
{
public:
    enum Result { NeedMore, Complete, Malformed };

    // Takes bytes from the front of `buffer` as they are used; what remains belongs to the next response.
    Result feed(QByteArray &buffer);
    void reset();

    int status() const
    {
        return m_status;
    }
    QByteArray header(const QByteArray &lowerCaseName) const
    {
        return m_headers.value(lowerCaseName);
    }
    QByteArray body() const
    {
        return m_body;
    }

private:
    enum Stage { Head, Sized, ChunkSize, ChunkData, Trailer, Done };
    Stage m_stage = Head;
    int m_status = 0;
    qint64 m_remaining = 0;
    QMap<QByteArray, QByteArray> m_headers;
    QByteArray m_body;
};
