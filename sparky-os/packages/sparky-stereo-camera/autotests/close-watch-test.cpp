// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
// The close watch of the unit (row 682): a close of a watched node is reported, and a node made again at the same path (a
// camera unplugged and plugged in again) is watched again. Regular files stand in for the device nodes: inotify reports their
// closes and the end of their watch (IN_IGNORED) the same way.
#include "closewatch.h"
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

using namespace Sparky::Camera;

namespace
{
// a program opens the node and closes it again
void openAndClose(const QString &path)
{
    QFile f(path);
    QVERIFY(f.open(QIODevice::ReadOnly));
    f.close();
}

// the camera unplugged and plugged in again: the old node removed, a new one made at the same path
void makeAgain(const QString &path)
{
    QVERIFY(QFile::remove(path));
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.close();
}
}

class CloseWatchTest : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir{QDir::currentPath() + QStringLiteral("/close-watch-XXXXXX")};
    QString node(const QString &name)
    {
        const QString path = m_dir.filePath(name);
        if (!QFile::exists(path)) {
            QFile f(path);
            if (!f.open(QIODevice::WriteOnly)) {
                qFatal("cannot make %s", qPrintable(path));
            }
        }
        return path;
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_dir.isValid());
        CloseWatch w;
        QVERIFY2(w.fd() >= 0, qPrintable(qt_error_string(w.error())));
    }

    void closeIsReported()
    {
        CloseWatch w;
        const QString video0 = node(QStringLiteral("first-video0"));
        QVERIFY(w.follow(video0));
        QVERIFY(w.drain(true).isEmpty());
        openAndClose(video0);
        QCOMPARE(w.drain(true), QSet<QString>{video0});
        QVERIFY(w.drain(true).isEmpty());
    }

    void ownClosesAreDropped()
    {
        CloseWatch w;
        const QString video0 = node(QStringLiteral("own-video0"));
        QVERIFY(w.follow(video0));
        openAndClose(video0);
        QVERIFY(w.drain(false).isEmpty());
        QVERIFY(w.drain(true).isEmpty());
        QVERIFY(w.follows(video0));
    }

    // the fault of 0.1.4: after a replug the path kept its old watch, so the new node's closes were never seen
    void replugged_data()
    {
        QTest::addColumn<int>("replugs");
        QTest::addColumn<bool>("keepWhileDraining");
        QTest::newRow("replugged once") << 1 << true;
        QTest::newRow("replugged twice") << 2 << true;
        QTest::newRow("replugged during the unit's own work") << 1 << false;
    }
    void replugged()
    {
        QFETCH(int, replugs);
        QFETCH(bool, keepWhileDraining);
        CloseWatch w;
        const QString video0 = node(QStringLiteral("replug-%1-%2-video0").arg(replugs).arg(keepWhileDraining));
        QVERIFY(w.follow(video0));
        for (int i = 0; i < replugs; ++i) {
            makeAgain(video0);
            // the watch on the old node ended: it is forgotten, whoever reads the events
            QVERIFY(w.drain(keepWhileDraining).isEmpty());
            QVERIFY2(!w.follows(video0), "the path still counts as watched after its node was removed");
            // the unit's next pass watches the node the path names now
            QVERIFY(w.follow(video0));
            openAndClose(video0);
            QCOMPARE(w.drain(true), QSet<QString>{video0});
        }
    }

    void twoCamerasOneReplugged()
    {
        CloseWatch w;
        const QString video0 = node(QStringLiteral("two-video0"));
        const QString video2 = node(QStringLiteral("two-video2"));
        QVERIFY(w.follow(video0));
        QVERIFY(w.follow(video2));
        makeAgain(video0);
        QVERIFY(w.drain(true).isEmpty());
        QVERIFY(!w.follows(video0));
        QVERIFY(w.follows(video2));
        QVERIFY(w.follow(video0));
        QVERIFY(w.follow(video2));
        openAndClose(video2);
        QCOMPARE(w.drain(true), QSet<QString>{video2});
        openAndClose(video0);
        QCOMPARE(w.drain(true), QSet<QString>{video0});
        openAndClose(video0);
        openAndClose(video2);
        QCOMPARE(w.drain(true), (QSet<QString>{video0, video2}));
    }

    void noNodeNoWatch()
    {
        CloseWatch w;
        QVERIFY(!w.follow(m_dir.filePath(QStringLiteral("absent-video9"))));
        QVERIFY(!w.follows(m_dir.filePath(QStringLiteral("absent-video9"))));
    }
};

QTEST_GUILESS_MAIN(CloseWatchTest)
#include "close-watch-test.moc"
