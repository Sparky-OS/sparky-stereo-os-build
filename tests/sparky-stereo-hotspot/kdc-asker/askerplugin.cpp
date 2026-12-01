// Row 1016's two-daemon proof: the asker's own plugin, standing in for the phone app's hotspot plugin. It declares what
// the phone's plugin declares (it sends kdeconnect.hotspot.request, it takes kdeconnect.hotspot), so the computer loads
// its hotspot plugin for this device, and it keeps every answer: one JSON line each in $ASKER_ANSWERS with the password
// masked, and the network's name and password in $ASKER_SECRET (a root-only file of the guest's /run), for the join.

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

#include <KPluginFactory>

#include "core/kdeconnectplugin.h"

class AskerPlugin : public KdeConnectPlugin
{
    Q_OBJECT
public:
    using KdeConnectPlugin::KdeConnectPlugin;

    void receivePacket(const NetworkPacket &np) override
    {
        QVariantMap body = np.body();
        if (body.contains(QStringLiteral("password"))) {
            QFile secret(qEnvironmentVariable("ASKER_SECRET"));
            if (secret.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                secret.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
                secret.write(body.value(QStringLiteral("ssid")).toString().toUtf8() + '\n' + body.value(QStringLiteral("password")).toString().toUtf8() + '\n');
            }
            body.insert(QStringLiteral("password"), body.value(QStringLiteral("password")).toString().isEmpty() ? QString() : QStringLiteral("(set)"));
        }
        QFile f(qEnvironmentVariable("ASKER_ANSWERS"));
        if (f.open(QIODevice::Append)) {
            f.write(QJsonDocument(QJsonObject::fromVariantMap(body)).toJson(QJsonDocument::Compact) + '\n');
        }
    }
};

K_PLUGIN_CLASS_WITH_JSON(AskerPlugin, "kdeconnect_hotspotasker.json")

#include "askerplugin.moc"
