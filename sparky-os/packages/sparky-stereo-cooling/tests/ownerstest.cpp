// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "owners.h"

#include <QTest>

class OwnersTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void rule_data()
    {
        QTest::addColumn<QString>("type");
        QTest::addColumn<QString>("name");
        QTest::addColumn<bool>("openLinkHub");
        QTest::addColumn<bool>("lact");
        QTest::addColumn<QString>("owner");
        QTest::newRow("corsair hub, OpenLinkHub there") << "Hwmon" << "corsaircpro" << true << false << "OpenLinkHub";
        QTest::newRow("corsair psu, OpenLinkHub there") << "Hwmon" << "corsairpsu" << true << true << "OpenLinkHub";
        QTest::newRow("corsair cooler through liquidctl") << "Liquidctl" << "Corsair H150i Elite" << true << false << "OpenLinkHub";
        QTest::newRow("corsair hub, no OpenLinkHub") << "Hwmon" << "corsaircpro" << false << true << "";
        QTest::newRow("nzxt cooler") << "Liquidctl" << "NZXT Kraken X" << true << true << "";
        QTest::newRow("amd card, LACT there") << "GPU" << "amdgpu" << true << true << "LACT";
        QTest::newRow("amd card, no LACT") << "GPU" << "amdgpu" << true << false << "";
        QTest::newRow("amdgpu name on a board chip") << "Hwmon" << "amdgpu" << false << true << "";
        QTest::newRow("board chip") << "Hwmon" << "nct6798" << true << true << "";
    }
    void rule()
    {
        QFETCH(QString, type);
        QFETCH(QString, name);
        QFETCH(bool, openLinkHub);
        QFETCH(bool, lact);
        QFETCH(QString, owner);
        Owners::Tools tools;
        tools.openLinkHub = openLinkHub;
        tools.lact = lact;
        QCOMPARE(Owners::drivenBy(type, name, tools), owner);
    }
};

QTEST_GUILESS_MAIN(OwnersTest)
#include "ownerstest.moc"
