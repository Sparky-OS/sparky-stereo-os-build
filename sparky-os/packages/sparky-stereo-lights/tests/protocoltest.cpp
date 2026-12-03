// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "openrgbprotocol.h"

#include <QFile>
#include <QTest>
#include <QtEndian>

using namespace OpenRgb;

// The fixtures are OpenRGB 1.0's own replies, recorded from its server with two debug devices (openrgb-sdk.py record and notices), while the
// profile "Red" was loaded: every LED is 0x000000FF (RGBColor is 0x00BBGGRR).
class ProtocolTest : public QObject
{
    Q_OBJECT

    static QByteArray fixture(const QString &name)
    {
        QFile f(QStringLiteral(FIXTURES "/") + name);
        if (!f.open(QIODevice::ReadOnly)) {
            qFatal("missing fixture %s", qPrintable(name));
        }
        return f.readAll();
    }

private Q_SLOTS:
    void controllers_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<quint32>("protocol");
        QTest::addColumn<QString>("name");
        QTest::newRow("keyboard, protocol 6") << QStringLiteral("controller-0-p6.bin") << 6u << QStringLiteral("Debug Keyboard");
        QTest::newRow("motherboard, protocol 6") << QStringLiteral("controller-1-p6.bin") << 6u << QStringLiteral("Debug Motherboard");
        QTest::newRow("keyboard, protocol 4") << QStringLiteral("controller-0-p4.bin") << 4u << QStringLiteral("Debug Keyboard");
        QTest::newRow("motherboard, protocol 4") << QStringLiteral("controller-1-p4.bin") << 4u << QStringLiteral("Debug Motherboard");
    }
    void controllers()
    {
        QFETCH(QString, file);
        QFETCH(quint32, protocol);
        QFETCH(QString, name);
        const Controller c = parseController(fixture(file), protocol);
        QVERIFY(c.valid);
        QCOMPARE(c.name, name);
        QCOMPARE(c.ledCount, 11);
        QCOMPARE(c.colors.size(), 11);
        for (quint32 color : c.colors) {
            QCOMPARE(color, 0x000000FFu);
        }
        QVERIFY(!c.allBlack());
    }
    void wrongLayoutIsRefused()
    {
        // read with the other version's layout, cut short, or with a byte too many: never taken as a device
        QVERIFY(!parseController(fixture(QStringLiteral("controller-0-p6.bin")), 4).valid);
        QVERIFY(!parseController(fixture(QStringLiteral("controller-0-p4.bin")), 6).valid);
        QVERIFY(!parseController(fixture(QStringLiteral("controller-0-p6.bin")).chopped(1), 6).valid);
        QVERIFY(!parseController(fixture(QStringLiteral("controller-0-p6.bin")) + QByteArray(1, '\0'), 6).valid);
        QVERIFY(!parseController(QByteArray(), 6).valid);
    }
    // OpenRGB 1.0's own notices, recorded (openrgb-sdk.py notices) after a custom mode and the colour 0x00336699 on the keyboard
    void signalUpdateColours()
    {
        quint32 reason = 99;
        QList<quint32> colors;
        Controller c;
        QVERIFY(parseSignalUpdate(fixture(QStringLiteral("notice-reason0-p6.bin")), 6, &reason, &colors, &c));
        QCOMPARE(reason, 0u);
        const Controller keyboard = parseController(fixture(QStringLiteral("controller-0-p6.bin")), 6);
        QCOMPARE(colors.size(), keyboard.colors.size());
        for (quint32 color : colors) {
            QCOMPARE(color, 0x00336699u);
        }
    }
    void signalUpdateDevice()
    {
        quint32 reason = 99;
        QList<quint32> colors;
        Controller c;
        QVERIFY(parseSignalUpdate(fixture(QStringLiteral("notice-reason1-p6.bin")), 6, &reason, &colors, &c));
        QCOMPARE(reason, 1u);
        QVERIFY(c.valid);
        QCOMPARE(c.name, QStringLiteral("Debug Keyboard"));
        QCOMPARE(c.colors.size(), parseController(fixture(QStringLiteral("controller-0-p6.bin")), 6).colors.size());
    }
    void signalUpdateRefused()
    {
        quint32 reason = 0;
        QList<quint32> colors;
        Controller c;
        const QByteArray leds = fixture(QStringLiteral("notice-reason0-p6.bin"));
        QVERIFY(!parseSignalUpdate(leds.chopped(1), 6, &reason, &colors, &c));
        QVERIFY(!parseSignalUpdate(leds + QByteArray(1, '\0'), 6, &reason, &colors, &c));
        QVERIFY(!parseSignalUpdate(fixture(QStringLiteral("notice-reason1-p6.bin")).chopped(1), 6, &reason, &colors, &c));
        QVERIFY(!parseSignalUpdate(QByteArray(4, '\0'), 6, &reason, &colors, &c));
    }
    void profiles()
    {
        QCOMPARE(parseProfileList(fixture(QStringLiteral("profiles.bin"))), (QStringList{QStringLiteral("Blue"), QStringLiteral("Red")}));
        QCOMPARE(parseProfileList(QByteArray()), QStringList());
    }
    void packets()
    {
        // NetPacketHeader: "ORGB", device id, packet id, size, all little-endian (OpenRGBSDK.md)
        const QByteArray p = packet(7, LoadProfile, cString(QStringLiteral("Red")));
        QCOMPARE(p.size(), HeaderSize + 4);
        QVERIFY(p.startsWith("ORGB"));
        Header h;
        QVERIFY(readHeader(p, &h));
        QCOMPARE(h.deviceId, 7u);
        QCOMPARE(h.packetId, quint32(LoadProfile));
        QCOMPARE(h.size, 4u);
        QCOMPARE(p.mid(HeaderSize), QByteArray("Red\0", 4));
        QVERIFY(!readHeader(QByteArray("XRGB").append(QByteArray(12, '\0')), &h));
        // UpdateLEDs: data_size (itself included), the number of colours, the colours
        const QByteArray leds = updateLedsBody(11, 0);
        QCOMPARE(leds.size(), 4 + 2 + 44);
        QCOMPARE(qFromLittleEndian<quint32>(leds.constData()), 50u);
        QCOMPARE(qFromLittleEndian<quint16>(leds.constData() + 4), quint16(11));
        QCOMPARE(ackBody(ProfileAboutToLoad, 0), QByteArray::fromHex("9f00000000000000"));
    }
    void controllerIds()
    {
        QByteArray body = u32(2) + u32(17) + u32(23);
        quint32 count = 0;
        QCOMPARE(parseControllerIds(body, 6, &count), (QList<quint32>{17, 23}));
        QCOMPARE(count, 2u);
        QCOMPARE(parseControllerIds(u32(3), 5, &count), (QList<quint32>{0, 1, 2}));
    }
};

QTEST_GUILESS_MAIN(ProtocolTest)
#include "protocoltest.moc"
