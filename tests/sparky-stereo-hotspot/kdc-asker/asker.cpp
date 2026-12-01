// Row 1016's two-daemon proof: a second real KDE Connect daemon (kdeconnectcore's Daemon with its LAN link provider,
// the same core kdeconnectd runs) that plays the phone's part on a real link. A person pairs it (it asks; the person on
// the computer accepts), then it asks for a link with kdeconnect.hotspot.request as the phone's app does, and its test
// plugin (askerplugin.cpp) keeps the computer's answers. Built inside a copy of KDE Connect's tree, never installed.
//   hotspot-asker --pc NAME --mode pair|start|stop|start-unpaired [--name NAME] [--address IP] [--channels "36 ... 165"]
//                 [--timeout S] [--quiet S]
// Exit: 0 done, 1 refused or not answered as the mode expects, 2 the computer was not found in time.
// The answers go to $ASKER_ANSWERS (the password masked); the plugins are read from $ASKER_PLUGINS only.

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QTextStream>
#include <QTimer>

#include <KJobTrackerInterface>

#include "core/daemon.h"
#include "core/device.h"
#include "core/networkpacket.h"

namespace
{
QTextStream out(stdout);

class AskerDaemon : public Daemon
{
public:
    AskerDaemon()
        : Daemon(nullptr, false)
    {
    }
    void askPairingConfirmation(Device *device) override
    {
        // the phone's person did not ask for this: never accepted here
        out << "pairing asked by " << device->name() << ": not accepted on this side" << Qt::endl;
    }
    void reportError(const QString &title, const QString &description) override
    {
        out << "error: " << title << ": " << description << Qt::endl;
    }
    void quit() override
    {
        QCoreApplication::quit();
    }
    KJobTrackerInterface *jobTracker() override
    {
        if (!m_jobTracker) {
            m_jobTracker = new KJobTrackerInterface(this);
        }
        return m_jobTracker;
    }
    void sendSimpleNotification(const QString &, const QString &title, const QString &text, const QString &) override
    {
        out << "notification: " << title << ": " << text << Qt::endl;
    }

private:
    KJobTrackerInterface *m_jobTracker = nullptr;
};

int answers()
{
    QFile f(qEnvironmentVariable("ASKER_ANSWERS"));
    if (!f.open(QIODevice::ReadOnly)) {
        return 0;
    }
    return f.readAll().count('\n');
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("kdeconnect"));
    // only this test's plugin: the asker must not load the computer's own plugins from the system
    QCoreApplication::setLibraryPaths({qEnvironmentVariable("ASKER_PLUGINS")});
    QCommandLineParser p;
    p.addOptions({{QStringLiteral("pc"), QStringLiteral("the computer's name"), QStringLiteral("name")},
                  {QStringLiteral("name"), QStringLiteral("this daemon's name"), QStringLiteral("name")},
                  {QStringLiteral("address"), QStringLiteral("the computer's address, named as a custom device"), QStringLiteral("ip")},
                  {QStringLiteral("mode"), QStringLiteral("pair, start, stop or start-unpaired"), QStringLiteral("mode")},
                  {QStringLiteral("channels"), QStringLiteral("the channels this side names"), QStringLiteral("list")},
                  {QStringLiteral("timeout"), QStringLiteral("seconds"), QStringLiteral("s"), QStringLiteral("120")},
                  {QStringLiteral("quiet"), QStringLiteral("seconds an unpaired request waits for nothing"), QStringLiteral("s"), QStringLiteral("20")}});
    p.process(app);
    const QString pc = p.value(QStringLiteral("pc"));
    const QString mode = p.value(QStringLiteral("mode"));

    AskerDaemon daemon;
    if (p.isSet(QStringLiteral("name"))) {
        daemon.setAnnouncedName(p.value(QStringLiteral("name")));
    }
    if (p.isSet(QStringLiteral("address"))) {
        // as the phone app's "Add device by IP": the identity goes to that address as well as to the broadcast
        daemon.setCustomDevices({p.value(QStringLiteral("address"))});
    }
    QVariantList channels;
    for (const QString &c : p.value(QStringLiteral("channels")).split(QLatin1Char(' '), Qt::SkipEmptyParts)) {
        channels << c.toInt();
    }
    // a phone on the network both are on, its Wi-Fi link there limited (54 Mbit/s): the computer's automatic path is
    // its hotspot (the Flat Headset app's own boundary, HeadsetLinkPolicy)
    const QVariantMap link{{QStringLiteral("sharedNetwork"), true},
                           {QStringLiteral("wifi"), QVariantMap{{QStringLiteral("rxMbps"), 54}, {QStringLiteral("rssi"), -60}}}};

    const int before = answers();
    bool sent = false;
    bool pairingAsked = false;
    // the computer in the list for ten seconds before any request, as a person sees it and then taps: a packet sent soon
    // after the link comes up can reach the computer before its daemon attaches the link to the device (measured: four
    // seconds after the TLS handshake in a guest), and is lost without a word
    QElapsedTimer seen;
    // a request whose 30 s ran out unanswered (KDE Connect's own pairing window) is made again, as a person taps Pair again
    QElapsedTimer asked;
    QElapsedTimer clock;
    clock.start();
    qint64 sentAt = 0;
    QTimer tick;
    QObject::connect(&tick, &QTimer::timeout, &app, [&]() {
        Device *device = nullptr;
        const QStringList ids = daemon.devices(true, false);
        for (const QString &id : ids) {
            Device *d = daemon.getDevice(id);
            if (d && d->name() == pc) {
                device = d;
            }
        }
        if (!device) {
            if (clock.elapsed() > p.value(QStringLiteral("timeout")).toInt() * 1000) {
                out << "the computer " << pc << " was not reachable in time" << Qt::endl;
                QCoreApplication::exit(2);
            }
            return;
        }
        if (!seen.isValid()) {
            seen.start();
        }
        if (mode == QLatin1String("pair")) {
            if (device->isPaired()) {
                out << "paired with " << pc << Qt::endl;
                QCoreApplication::exit(0);
            } else if (pairingAsked && device->pairStateAsInt() == 0 && asked.elapsed() > 31000) {
                out << "the request ran out unanswered: asking again" << Qt::endl;
                pairingAsked = false;
                seen.restart();
            } else if (!pairingAsked && seen.elapsed() >= 10000) {
                out << "pairing requested from " << pc << " (the person there accepts or not)" << Qt::endl;
                device->requestPairing();
                pairingAsked = true;
                asked.start();
            } else if (clock.elapsed() > p.value(QStringLiteral("timeout")).toInt() * 1000) {
                out << "not paired: the person did not accept in time" << Qt::endl;
                QCoreApplication::exit(1);
            }
            return;
        }
        if (!sent) {
            if (mode != QLatin1String("start-unpaired") && !device->loadedPlugins().contains(QStringLiteral("kdeconnect_hotspotasker"))) {
                return; // paired, and the plugin that takes the answers is loaded
            }
            if (seen.elapsed() < 10000) {
                return; // as a person taps start: a packet sent the instant the link is up can reach the computer before
                        // its daemon has attached the link to the device, and is dropped without a word
            }
            QVariantMap body{{QStringLiteral("action"), mode == QLatin1String("stop") ? QStringLiteral("stop") : QStringLiteral("start")}};
            if (mode != QLatin1String("stop")) {
                body.insert(QStringLiteral("channels"), channels);
                body.insert(QStringLiteral("link"), link);
            }
            NetworkPacket np(QStringLiteral("kdeconnect.hotspot.request"), body);
            const bool ok = device->sendPacket(np);
            out << "request " << body.value(QStringLiteral("action")).toString() << " sent to " << pc << (device->isPaired() ? " (paired)" : " (not paired)")
                << (ok ? "" : ": the link refused it") << Qt::endl;
            sent = true;
            sentAt = clock.elapsed();
            if (!ok) {
                QCoreApplication::exit(1);
            }
            return;
        }
        if (mode == QLatin1String("start-unpaired")) {
            if (answers() > before) {
                out << "an answer came to a device that is not paired" << Qt::endl;
                QCoreApplication::exit(1);
            } else if (clock.elapsed() - sentAt > p.value(QStringLiteral("quiet")).toInt() * 1000) {
                out << "no answer in " << p.value(QStringLiteral("quiet")) << " s" << Qt::endl;
                QCoreApplication::exit(0);
            }
            return;
        }
        if (answers() > before) {
            out << "answered" << Qt::endl;
            QCoreApplication::exit(0);
        } else if (clock.elapsed() - sentAt > p.value(QStringLiteral("timeout")).toInt() * 1000) {
            out << "no answer in time" << Qt::endl;
            QCoreApplication::exit(1);
        }
    });
    tick.start(500);
    return app.exec();
}
