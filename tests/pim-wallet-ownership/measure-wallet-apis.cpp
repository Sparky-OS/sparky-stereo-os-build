#include <QCoreApplication>
#include <QCryptographicHash>
#include <QRandomGenerator>
#include <QTextStream>
#include <QTimer>
#include <SignOn/Identity>
#include <qt6keychain/keychain.h>

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    const QString fixture = QString::number(QRandomGenerator::system()->generate64(), 16);
    using namespace QKeychain;
    WritePasswordJob write(QStringLiteral("PIM66 QtKeychain"), &app);
    ReadPasswordJob read(QStringLiteral("PIM66 QtKeychain"), &app);
    for (auto *job : {static_cast<Job *>(&write), static_cast<Job *>(&read)}) {
        job->setKey(QStringLiteral("first-login"));
        job->setInsecureFallback(false);
        job->setAutoDelete(false);
    }
    write.setTextData(fixture);
    QObject::connect(&write, &Job::finished, &app, [&](Job *) {
        if (write.error() != NoError) {
            QTextStream(stderr) << "QtKeychain write error=" << write.error() << '\n';
            app.exit(1);
            return;
        }
        read.start();
    });
    QObject::connect(&read, &Job::finished, &app, [&](Job *) {
        if (read.error() != NoError || read.textData() != fixture) {
            QTextStream(stderr) << "QtKeychain read-back error=" << read.error() << '\n';
            app.exit(2);
            return;
        }
        QTextStream(stdout) << "QtKeychain write and read-back matched\n";
        SignOn::IdentityInfo info;
        info.setCaption(QStringLiteral("PIM66 SignOn fixture"));
        info.setUserName(QStringLiteral("pim66-test"));
        info.setSecret(fixture, true);
        auto *identity = SignOn::Identity::newIdentity(info, &app);
        QObject::connect(identity, &SignOn::Identity::error, &app, [&](const SignOn::Error &error) {
            QTextStream(stderr) << "SignOn error=" << error.type() << '\n';
            app.exit(3);
        });
        QObject::connect(identity, &SignOn::Identity::credentialsStored, &app, [&](quint32 id) {
            const QByteArray digest = QCryptographicHash::hash(fixture.toUtf8(), QCryptographicHash::Sha256).toHex();
            QTextStream(stdout) << "SignOn stored identity=" << id << '\n';
            QTextStream(stdout) << "Synthetic Secret Service test value digest=" << digest << '\n';
            app.exit(id ? 0 : 4);
        });
        identity->storeCredentials();
    });
    QTimer::singleShot(18000, &app, [&] { app.exit(5); });
    QTimer::singleShot(0, &write, &WritePasswordJob::start);
    return app.exec();
}
