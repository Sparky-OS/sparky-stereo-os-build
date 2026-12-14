// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "httpresponse.h"

#include <QTest>

class HttpResponseTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    // The shapes the cooling service answers with: a sized JSON body, a chunked one, an empty 204; fed whole and a byte at a time.
    void answers_data()
    {
        QTest::addColumn<QByteArray>("wire");
        QTest::addColumn<int>("status");
        QTest::addColumn<QByteArray>("body");
        QTest::newRow("sized") << QByteArray("HTTP/1.1 200 OK\r\ncontent-type: application/json\r\ncontent-length: 13\r\n\r\n{\"modes\":[]}\n") << 200
                               << QByteArray("{\"modes\":[]}\n");
        QTest::newRow("chunked") << QByteArray("HTTP/1.1 403 Forbidden\r\nTransfer-Encoding: chunked\r\nx-cc-challenge: admin\r\n\r\n5\r\nhello\r\n6;x=y\r\n world\r\n0\r\n\r\n")
                                 << 403 << QByteArray("hello world");
        QTest::newRow("empty") << QByteArray("HTTP/1.1 204 No Content\r\ndate: x\r\n\r\n") << 204 << QByteArray();
        QTest::newRow("no length") << QByteArray("HTTP/1.1 200 OK\r\n\r\n") << 200 << QByteArray();
    }
    void answers()
    {
        QFETCH(QByteArray, wire);
        QFETCH(int, status);
        QFETCH(QByteArray, body);
        for (int step : {int(wire.size()), 1}) {
            HttpResponse response;
            QByteArray buffer;
            HttpResponse::Result result = HttpResponse::NeedMore;
            for (qsizetype i = 0; i < wire.size(); i += step) {
                buffer += wire.mid(i, step);
                result = response.feed(buffer);
                if (i + step < wire.size()) {
                    QCOMPARE(result, HttpResponse::NeedMore);
                }
            }
            QCOMPARE(result, HttpResponse::Complete);
            QCOMPARE(response.status(), status);
            QCOMPARE(response.body(), body);
            QVERIFY(buffer.isEmpty());
        }
    }

    // Two answers in one read: the first is taken, the second stays for the next request.
    void keepsTheRest()
    {
        HttpResponse response;
        QByteArray buffer("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nokHTTP/1.1 401 Unauthorized\r\nx-cc-challenge: session\r\ncontent-length: 0\r\n\r\n");
        QCOMPARE(response.feed(buffer), HttpResponse::Complete);
        QCOMPARE(response.body(), QByteArray("ok"));
        response.reset();
        QCOMPARE(response.feed(buffer), HttpResponse::Complete);
        QCOMPARE(response.status(), 401);
        QCOMPARE(response.header("x-cc-challenge"), QByteArray("session"));
    }

    void malformed_data()
    {
        QTest::addColumn<QByteArray>("wire");
        QTest::newRow("not http") << QByteArray("SSH-2.0-x\r\n\r\n");
        QTest::newRow("no status") << QByteArray("HTTP/1.1 abc\r\n\r\n");
        QTest::newRow("bad header") << QByteArray("HTTP/1.1 200 OK\r\nno colon here\r\n\r\n");
        QTest::newRow("bad length") << QByteArray("HTTP/1.1 200 OK\r\nContent-Length: -4\r\n\r\n");
        QTest::newRow("bad chunk") << QByteArray("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n");
        QTest::newRow("chunk end") << QByteArray("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nabXY");
    }
    void malformed()
    {
        QFETCH(QByteArray, wire);
        HttpResponse response;
        QCOMPARE(response.feed(wire), HttpResponse::Malformed);
    }

    void headTooLong()
    {
        HttpResponse response;
        QByteArray buffer("HTTP/1.1 200 OK\r\n" + QByteArray(70000, 'a'));
        QCOMPARE(response.feed(buffer), HttpResponse::Malformed);
    }
};

QTEST_GUILESS_MAIN(HttpResponseTest)
#include "httpresponsetest.moc"
