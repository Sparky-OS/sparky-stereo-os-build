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
        // the debug devices have Direct only: per-LED colours, red, lit; Direct is the custom mode; no off mode
        QCOMPARE(c.activeMode, 0);
        QCOMPARE(c.modes.at(0).name, QStringLiteral("Direct"));
        QCOMPARE(c.modes.at(0).colorMode, quint32(ColorModePerLed));
        QCOMPARE(c.light(), Light::Lit);
        QCOMPARE(c.customMode(), 0);
        QCOMPARE(c.offMode(), -1);
    }
    // OpenRGB 1.0's own replies for made-up devices that run effects (effect-device.py of skill stereo-proof-rig, joined as
    // OpenRGB's client and served again by it: openrgb-sdk.py record), as they start (each in Rainbow, every per-LED colour
    // black), then with the strip and the RAM in their "Off" mode and the fan in Static with its own colour black; the logo
    // has neither a colour nor an off mode and stays in Rainbow
    void effects_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<quint32>("protocol");
        QTest::addColumn<QString>("name");
        QTest::addColumn<QString>("mode");
        QTest::addColumn<int>("light");
        QTest::addColumn<int>("custom");
        QTest::addColumn<int>("off");
        const int lit = int(Light::Lit);
        const int dark = int(Light::Dark);
        for (quint32 protocol : {6u, 4u}) {
            const QString p = QStringLiteral("-p%1.bin").arg(protocol);
            QTest::addRow("strip, Rainbow, protocol %u", protocol) << QStringLiteral("effect-start-strip") + p << protocol << QStringLiteral("Effect Strip") << QStringLiteral("Rainbow") << lit << 0 << 3;
            QTest::addRow("fan, Rainbow, protocol %u", protocol) << QStringLiteral("effect-start-fan") + p << protocol << QStringLiteral("Effect Fan") << QStringLiteral("Rainbow") << lit << 0 << 2;
            QTest::addRow("ram, Rainbow, protocol %u", protocol) << QStringLiteral("effect-start-ram") + p << protocol << QStringLiteral("Effect RAM") << QStringLiteral("Rainbow") << lit << -1 << 1;
            QTest::addRow("logo, Rainbow, protocol %u", protocol) << QStringLiteral("effect-start-logo") + p << protocol << QStringLiteral("Effect Logo") << QStringLiteral("Rainbow") << lit << -1 << -1;
            QTest::addRow("strip, Off, protocol %u", protocol) << QStringLiteral("effect-off-strip") + p << protocol << QStringLiteral("Effect Strip") << QStringLiteral("Off") << dark << 0 << 3;
            QTest::addRow("fan, Static black, protocol %u", protocol) << QStringLiteral("effect-off-fan") + p << protocol << QStringLiteral("Effect Fan") << QStringLiteral("Static") << dark << 0 << 2;
            QTest::addRow("ram, Off, protocol %u", protocol) << QStringLiteral("effect-off-ram") + p << protocol << QStringLiteral("Effect RAM") << QStringLiteral("Off") << dark << -1 << 1;
            QTest::addRow("logo, still Rainbow, protocol %u", protocol) << QStringLiteral("effect-off-logo") + p << protocol << QStringLiteral("Effect Logo") << QStringLiteral("Rainbow") << lit << -1 << -1;
        }
    }
    void effects()
    {
        QFETCH(QString, file);
        QFETCH(quint32, protocol);
        QFETCH(QString, name);
        QFETCH(QString, mode);
        QFETCH(int, light);
        QFETCH(int, custom);
        QFETCH(int, off);
        const QByteArray raw = fixture(file);
        const Controller c = parseController(raw, protocol);
        QVERIFY(c.valid);
        QCOMPARE(c.name, name);
        QVERIFY(c.activeMode >= 0 && c.activeMode < c.modes.size());
        QCOMPARE(c.modes.at(c.activeMode).name, mode);
        QCOMPARE(int(c.light()), light);
        QCOMPARE(c.customMode(), custom);
        QCOMPARE(c.offMode(), off);
        // every per-LED colour is black: only the modes tell the Rainbow devices from the dark ones
        for (quint32 color : c.colors) {
            QCOMPARE(color & 0x00FFFFFFu, 0u);
        }
        // an UpdateMode carries the mode exactly as OpenRGB describes it, so the server takes it
        // (RGBController::SetModeValuesFromMode compares every field but the colours, speed, brightness and direction)
        for (int i = 0; i < c.modes.size(); ++i) {
            const QByteArray body = updateModeBody(i, c.modes.at(i), protocol);
            QCOMPARE(qFromLittleEndian<quint32>(body.constData()), quint32(body.size()));
            QCOMPARE(qFromLittleEndian<qint32>(body.constData() + 4), qint32(i));
            QVERIFY2(raw.contains(body.mid(8)), qPrintable(c.modes.at(i).name));
        }
    }
    // RGBControllerInterface.h 99-105, each colour mode as a person sees it
    void colourModes()
    {
        Controller c;
        c.valid = true;
        c.activeMode = 0;
        c.colors = {0, 0xFF000000u}; // the byte above blue is no colour
        Mode m;
        m.name = QStringLiteral("Direct");
        m.colorMode = ColorModePerLed;
        c.modes = {m};
        QCOMPARE(c.light(), Light::Dark);
        c.colors[0] = 0x00000100u;
        QCOMPARE(c.light(), Light::Lit);
        c.colors[0] = 0;
        m.name = QStringLiteral("Breathing");
        m.colorMode = ColorModeSpecific;
        m.colors = {0};
        c.modes = {m};
        QCOMPARE(c.light(), Light::Dark);
        m.colors = {0, 0x00FF0000u};
        c.modes = {m};
        QCOMPARE(c.light(), Light::Lit);
        m.colors.clear(); // an effect that names no colour of its own
        c.modes = {m};
        QCOMPARE(c.light(), Light::Lit);
        m.colorMode = ColorModeRandom;
        c.modes = {m};
        QCOMPARE(c.light(), Light::Lit);
        m.colorMode = ColorModeNone;
        for (const char *effect : {"Rainbow", "Spectrum Cycle", "Static"}) {
            m.name = QString::fromLatin1(effect);
            c.modes = {m};
            QCOMPARE(c.light(), Light::Lit);
        }
        for (const char *dark : {"Off", "Turn Off", "Disabled", "Dark"}) {
            m.name = QString::fromLatin1(dark);
            c.modes = {m};
            QCOMPARE(c.light(), Light::Dark);
            QCOMPARE(c.offMode(), 0);
        }
        m.name = QStringLiteral("Off");
        m.colorMode = ColorModeSpecific; // a mode named Off that has colours is not an off mode
        m.colors = {0x000000FFu};
        c.modes = {m};
        QCOMPARE(c.light(), Light::Lit);
        QCOMPARE(c.offMode(), -1);
        m.colorMode = 7; // a colour mode OpenRGB 1.0 does not have
        c.modes = {m};
        QCOMPARE(c.light(), Light::Unknown);
        c.modes.clear(); // an active mode the device does not have
        QCOMPARE(c.light(), Light::Unknown);
        QCOMPARE(Controller().light(), Light::Unknown); // not read
    }
    // protocol 6: a zone with a mode of its own shows it over its own LEDs (RGBController's zones share the LEDs in order)
    void zoneModes()
    {
        Mode direct;
        direct.name = QStringLiteral("Direct");
        direct.colorMode = ColorModePerLed;
        Mode rainbow;
        rainbow.name = QStringLiteral("Rainbow");
        Mode off;
        off.name = QStringLiteral("Off");
        Controller c;
        c.valid = true;
        c.activeMode = 0;
        c.modes = {direct};
        c.colors = {0, 0, 0, 0, 0};
        Zone a;
        a.ledCount = 2;
        Zone b;
        b.ledCount = 3;
        b.activeMode = 0;
        b.modes = {rainbow};
        c.zones = {a, b};
        QCOMPARE(c.light(), Light::Lit);
        c.zones[1].modes = {off};
        QCOMPARE(c.light(), Light::Dark);
        c.colors[1] = 0x10; // an LED of the zone that shows the device's Direct
        QCOMPARE(c.light(), Light::Lit);
        c.colors[1] = 0;
        c.colors[3] = 0x10; // an LED of the zone in its own Off mode
        QCOMPARE(c.light(), Light::Dark);
        c.zones[1].activeMode = 5;
        QCOMPARE(c.light(), Light::Unknown);
        c.zones[1].activeMode = 0;
        c.zones[1].ledCount = 4; // the zones do not add up to the device's LEDs
        QCOMPARE(c.light(), Light::Unknown);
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
        // UpdateMode: data_size (itself included), the mode's index, the mode; protocol 6 has no value field, 3 and later
        // have brightness
        Mode m;
        m.name = QStringLiteral("Static");
        m.colorMode = ColorModeSpecific;
        m.colors = {0};
        QCOMPARE(updateModeBody(2, m, 6).size(), 4 + 4 + 2 + 7 + 11 * 4 + 2 + 4);
        QCOMPARE(updateModeBody(2, m, 4).size(), 4 + 4 + 2 + 7 + 12 * 4 + 2 + 4);
        QCOMPARE(updateModeBody(2, m, 2).size(), 4 + 4 + 2 + 7 + 9 * 4 + 2 + 4);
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
