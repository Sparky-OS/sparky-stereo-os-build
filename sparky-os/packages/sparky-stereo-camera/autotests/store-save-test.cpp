// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
// The camera store (row 682, continuation 9): a choice is written and read back; a configuration folder the person cannot
// write is said with the file's name, never taken as saved (the Camera page 0.1.7 answered 0 and kept nothing when a
// ~/.config made by root stood in the way).
#include "camerastore.h"
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QtTest>
#include <unistd.h>

using namespace Sparky::Camera;

class StoreSaveTest : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir{QDir::currentPath() + QStringLiteral("/store-save-XXXXXX")};

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_dir.isValid());
        qputenv("XDG_CONFIG_HOME", m_dir.filePath(QStringLiteral("config")).toUtf8());
        QVERIFY(QDir().mkpath(m_dir.filePath(QStringLiteral("config"))));
    }

    void writtenAndReadBack()
    {
        CameraChoice c;
        c.hasMode = true;
        c.mode = {QStringLiteral("YUYV"), {1280, 720}, 10};
        QCOMPARE(saveChoice(QStringLiteral("usb-test|Camera"), c), QString());
        const CameraChoice back = loadChoice(QStringLiteral("usb-test|Camera"));
        QVERIFY(back.hasMode);
        QCOMPARE(back.mode.fourcc, QStringLiteral("YUYV"));
        QCOMPARE(back.mode.size.width, 1280);
    }

    void unwritableFolderIsSaid()
    {
        if (geteuid() == 0) {
            QSKIP("root writes into a folder whatever its mode");
        }
        const QString folder = m_dir.filePath(QStringLiteral("config/sparky-stereo-camera"));
        QFile::remove(folder + QStringLiteral("/cameras.ini"));
        QVERIFY(QFile::setPermissions(folder, QFileDevice::ReadOwner | QFileDevice::ExeOwner));
        CameraChoice c;
        c.hasMode = true;
        c.mode = {QStringLiteral("MJPG"), {1280, 720}, 30};
        const QString said = saveChoice(QStringLiteral("usb-test|Camera"), c);
        QVERIFY(QFile::setPermissions(folder, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        QVERIFY2(!said.isEmpty(), "a store that cannot be written must be said");
        QVERIFY2(said.contains(QStringLiteral("cameras.ini")), qPrintable(said));
    }
};

QTEST_GUILESS_MAIN(StoreSaveTest)
#include "store-save-test.moc"
