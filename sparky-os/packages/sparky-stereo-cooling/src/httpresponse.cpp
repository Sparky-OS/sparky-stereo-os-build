// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "httpresponse.h"

#include <QList>

namespace
{
// Far above anything the service answers; a head this long is not an answer of the service.
constexpr qsizetype MaxHead = 64 * 1024;
constexpr qint64 MaxBody = 64 * 1024 * 1024;
}

void HttpResponse::reset()
{
    *this = HttpResponse();
}

HttpResponse::Result HttpResponse::feed(QByteArray &buffer)
{
    for (;;) {
        switch (m_stage) {
        case Head: {
            const qsizetype end = buffer.indexOf("\r\n\r\n");
            if (end < 0) {
                return buffer.size() > MaxHead ? Malformed : NeedMore;
            }
            const QList<QByteArray> lines = buffer.left(end).split('\n');
            buffer.remove(0, end + 4);
            const QList<QByteArray> statusLine = lines.first().trimmed().split(' ');
            bool ok = false;
            m_status = statusLine.size() >= 2 && statusLine.first().startsWith("HTTP/1.") ? statusLine.at(1).toInt(&ok) : 0;
            if (!ok || m_status < 100 || m_status > 599) {
                return Malformed;
            }
            for (qsizetype i = 1; i < lines.size(); ++i) {
                const qsizetype colon = lines.at(i).indexOf(':');
                if (colon <= 0) {
                    return Malformed;
                }
                m_headers.insert(lines.at(i).left(colon).trimmed().toLower(), lines.at(i).mid(colon + 1).trimmed());
            }
            if (m_status == 204 || m_status == 304 || m_status < 200) {
                m_stage = Done;
            } else if (m_headers.value("transfer-encoding").toLower() == "chunked") {
                m_stage = ChunkSize;
            } else if (m_headers.contains("content-length")) {
                m_remaining = m_headers.value("content-length").toLongLong(&ok);
                if (!ok || m_remaining < 0 || m_remaining > MaxBody) {
                    return Malformed;
                }
                m_stage = Sized;
            } else {
                m_stage = Done;
            }
            break;
        }
        case Sized: {
            const qint64 take = qMin<qint64>(m_remaining, buffer.size());
            m_body += buffer.left(take);
            buffer.remove(0, take);
            m_remaining -= take;
            if (m_remaining > 0) {
                return NeedMore;
            }
            m_stage = Done;
            break;
        }
        case ChunkSize: {
            const qsizetype end = buffer.indexOf("\r\n");
            if (end < 0) {
                return buffer.size() > 1024 ? Malformed : NeedMore;
            }
            bool ok = false;
            m_remaining = buffer.left(end).split(';').first().trimmed().toLongLong(&ok, 16);
            buffer.remove(0, end + 2);
            if (!ok || m_remaining < 0 || m_body.size() + m_remaining > MaxBody) {
                return Malformed;
            }
            m_stage = m_remaining == 0 ? Trailer : ChunkData;
            break;
        }
        case ChunkData: {
            if (buffer.size() < m_remaining + 2) {
                return NeedMore;
            }
            if (buffer.mid(m_remaining, 2) != "\r\n") {
                return Malformed;
            }
            m_body += buffer.left(m_remaining);
            buffer.remove(0, m_remaining + 2);
            m_stage = ChunkSize;
            break;
        }
        case Trailer: {
            const qsizetype end = buffer.indexOf("\r\n");
            if (end < 0) {
                return NeedMore;
            }
            buffer.remove(0, end + 2);
            if (end == 0) {
                m_stage = Done;
            }
            break;
        }
        case Done:
            return Complete;
        }
    }
}
