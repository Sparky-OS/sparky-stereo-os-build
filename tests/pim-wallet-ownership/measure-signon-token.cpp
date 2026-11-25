#include <QCoreApplication>
#include <QPluginLoader>
#include <QRandomGenerator>
#include <QTextStream>
#include <SignOn/AbstractSecretsStorage>
#include <SignOn/ExtensionInterface>

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    if (argc != 3) {
        return 1;
    }
    bool validId = false;
    const uint id = QString::fromLocal8Bit(argv[2]).toUInt(&validId);
    if (!validId || id == 0) {
        return 1;
    }
    QPluginLoader loader(QString::fromLocal8Bit(argv[1]));
    auto *extension = qobject_cast<SignOn::ExtensionInterface3 *>(loader.instance());
    if (!extension) {
        QTextStream(stderr) << "SignOn Wallet extension could not load\n";
        return 2;
    }
    auto *storage = extension->secretsStorage(&app);
    if (!storage || !storage->initialize({})) {
        QTextStream(stderr) << "SignOn Wallet extension could not open storage\n";
        return 3;
    }
    constexpr uint method = 6677;
    const auto fixture = QString::number(QRandomGenerator::system()->generate64(), 16);
    const QVariantMap expected{{QStringLiteral("AccessToken"), fixture}};
    if (!storage->storeData(id, method, expected) || storage->loadData(id, method) != expected) {
        QTextStream(stderr) << "SignOn Wallet extension method data read-back failed\n";
        return 4;
    }
    QTextStream(stdout) << "SignOn synthetic token read back correctly from accounts/" << id << '/' << method << '\n';
    return 0;
}
