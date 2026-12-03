// Row 1016, continuation 7: plasma-nm's hotspot password as two of its instances see it (the network applet in
// plasmashell, the Connections page's dialog in System Settings), through the real libplasmanm_editor. Prints only
// short SHA-256 prefixes, never a password.
//   probe applet SECONDS   reads the password as the button's start does, runs SECONDS (its configuration watcher
//                          live), then reads it again as a next start would; leaves without saving anything more
//   probe look             the dialog opened and closed without OK, System Settings still open
//   probe dialog [NEW]     reads the password the dialog shows, then OK: name, password (NEW or the one shown), channel
//                          as saveConfiguration() sets them; System Settings stays open (leaves without saving more)
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QTimer>
#include <cstdio>
#include <unistd.h>

class Configuration
{
public:
    static Configuration &self();
    QString hotspotName() const;
    void setHotspotName(const QString &name);
    QString hotspotPassword() const;
    void setHotspotPassword(const QString &password);
};

static QByteArray hash(const QString &s)
{
    return QCryptographicHash::hash(s.toUtf8(), QCryptographicHash::Sha256).toHex().left(12);
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QString mode = argc > 1 ? QString::fromLatin1(argv[1]) : QString();
    if (mode == QLatin1String("applet")) {
        const int seconds = argc > 2 ? atoi(argv[2]) : 10;
        printf("applet start %s\n", hash(Configuration::self().hotspotPassword()).constData());
        fflush(stdout);
        QTimer::singleShot(seconds * 1000, &app, [] {
            printf("applet next-start %s\n", hash(Configuration::self().hotspotPassword()).constData());
            fflush(stdout);
            _exit(0);
        });
        return app.exec();
    }
    if (mode == QLatin1String("look")) {
        // the dialog opened and left without OK (Cancel), System Settings still open
        printf("dialog shows %s\n", hash(Configuration::self().hotspotPassword()).constData());
        fflush(stdout);
        QTimer::singleShot(2000, &app, [] { _exit(0); });
        return app.exec();
    }
    if (mode == QLatin1String("dialog")) {
        const QString shown = Configuration::self().hotspotPassword();
        printf("dialog shows %s\n", hash(shown).constData());
        const QString password = argc > 2 ? QString::fromLatin1(argv[2]) : shown;
        Configuration::self().setHotspotName(Configuration::self().hotspotName());
        Configuration::self().setHotspotPassword(password);
        printf("dialog ok %s\n", hash(password).constData());
        fflush(stdout);
        QTimer::singleShot(2000, &app, [] { _exit(0); });
        return app.exec();
    }
    fprintf(stderr, "usage: probe applet SECONDS | dialog [NEW]\n");
    return 2;
}
