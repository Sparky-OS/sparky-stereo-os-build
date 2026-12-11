// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "pipewirecameras.h"

#include <KLocalizedString>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QHash>
#include <QProcess>
#include <QSet>

using namespace Sparky::Camera;

namespace
{
// pw-dump and pw-metadata come with PipeWire (package pipewire-bin); arguments go as a list, never through a shell
bool run(const QString &program, const QStringList &arguments, QByteArray *out, QString *error)
{
    QProcess p;
    p.start(program, arguments);
    if (!p.waitForStarted(3000)) {
        *error = i18n("%1 could not be started. Is PipeWire installed?", program);
        return false;
    }
    if (!p.waitForFinished(8000)) {
        p.kill();
        p.waitForFinished(1000);
        *error = i18n("%1 did not answer. PipeWire may not be running in this session.", program);
        return false;
    }
    if (p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) {
        *error = i18n("%1 failed: %2", program, QString::fromLocal8Bit(p.readAllStandardError()).trimmed());
        return false;
    }
    *out = p.readAllStandardOutput();
    return true;
}

// A value of pw-dump's EnumFormat: a plain value, or a choice printed as {"default": V, "alt1": V, ...}
QStringList choiceValues(const QJsonValue &v)
{
    QStringList out;
    if (v.isObject()) {
        for (const QJsonValue &x : v.toObject()) {
            if (x.isString() && !out.contains(x.toString())) {
                out << x.toString();
            }
        }
    } else if (v.isString()) {
        out << v.toString();
    }
    return out;
}

QString valueName(const QJsonValue &v)
{
    // the metadata value is {"name": "node.name"}
    return v.toObject().value(QStringLiteral("name")).toString();
}
}

NodeList Sparky::Camera::listCameraNodes()
{
    NodeList result;
    QByteArray json;
    if (!run(QStringLiteral("pw-dump"), {}, &json, &result.error)) {
        return result;
    }
    QJsonParseError parse;
    const QJsonDocument doc = QJsonDocument::fromJson(json, &parse);
    if (!doc.isArray()) {
        result.error = i18n("PipeWire's answer could not be read.");
        return result;
    }
    QString current;
    QString configured;
    for (const QJsonValue &v : doc.array()) {
        const QJsonObject o = v.toObject();
        if (o.value(QStringLiteral("type")).toString() == QLatin1String("PipeWire:Interface:Metadata")
            && o.value(QStringLiteral("props")).toObject().value(QStringLiteral("metadata.name")).toString() == QLatin1String("default")) {
            for (const QJsonValue &m : o.value(QStringLiteral("metadata")).toArray()) {
                const QJsonObject e = m.toObject();
                if (e.value(QStringLiteral("key")).toString() == QLatin1String("default.video.source")) {
                    current = valueName(e.value(QStringLiteral("value")));
                } else if (e.value(QStringLiteral("key")).toString() == QLatin1String("default.configured.video.source")) {
                    configured = valueName(e.value(QStringLiteral("value")));
                }
            }
        }
    }
    // Who is linked to which camera: the links' input nodes, their clients and their input ports' formats
    QHash<int, QJsonObject> nodeProps;
    QHash<int, QJsonObject> clientProps;
    QHash<int, QJsonArray> portFormats;
    QHash<int, QJsonArray> portFormat;
    QList<QJsonObject> links;
    for (const QJsonValue &v : doc.array()) {
        const QJsonObject o = v.toObject();
        const QString type = o.value(QStringLiteral("type")).toString();
        const QJsonObject info = o.value(QStringLiteral("info")).toObject();
        const int id = o.value(QStringLiteral("id")).toInt();
        if (type == QLatin1String("PipeWire:Interface:Node")) {
            nodeProps.insert(id, info.value(QStringLiteral("props")).toObject());
        } else if (type == QLatin1String("PipeWire:Interface:Client")) {
            clientProps.insert(id, info.value(QStringLiteral("props")).toObject());
        } else if (type == QLatin1String("PipeWire:Interface:Port")) {
            portFormats.insert(id, info.value(QStringLiteral("params")).toObject().value(QStringLiteral("EnumFormat")).toArray());
            portFormat.insert(id, info.value(QStringLiteral("params")).toObject().value(QStringLiteral("Format")).toArray());
        } else if (type == QLatin1String("PipeWire:Interface:Link")) {
            links.append(info);
        }
    }
    const auto usersOf = [&](int cameraId) {
        QList<NodeUser> users;
        QSet<int> done;
        for (const QJsonObject &l : std::as_const(links)) {
            const int input = l.value(QStringLiteral("input-node-id")).toInt();
            if (l.value(QStringLiteral("output-node-id")).toInt() != cameraId || done.contains(input)) {
                continue;
            }
            done.insert(input);
            const QJsonObject node = nodeProps.value(input);
            const QJsonObject client = clientProps.value(node.value(QStringLiteral("client.id")).toVariant().toInt());
            NodeUser u;
            for (const QJsonObject &props : {node, client}) {
                for (const char *key : {"application.name", "application.process.binary"}) {
                    if (u.program.isEmpty()) {
                        u.program = props.value(QLatin1String(key)).toString();
                    }
                }
                if (!u.pid) {
                    u.pid = props.value(QStringLiteral("application.process.id")).toVariant().toLongLong();
                }
            }
            if (u.program.isEmpty()) {
                u.program = node.value(QStringLiteral("node.name")).toString();
            }
            const QJsonArray formats = portFormats.value(l.value(QStringLiteral("input-port-id")).toInt());
            u.formatsKnown = !formats.isEmpty();
            for (const QJsonValue &f : formats) {
                const QJsonObject e = f.toObject();
                for (const QString &subtype : choiceValues(e.value(QStringLiteral("mediaSubtype")))) {
                    if (subtype != QLatin1String("raw")) {
                        u.takes << subtype;
                        continue;
                    }
                    const QStringList raw = choiceValues(e.value(QStringLiteral("format")));
                    if (raw.isEmpty()) {
                        u.takes << QStringLiteral("raw");
                    }
                    for (const QString &r : raw) {
                        u.takes << QStringLiteral("raw:") + r;
                    }
                }
            }
            u.takes.removeDuplicates();
            const QJsonArray format = portFormat.value(l.value(QStringLiteral("input-port-id")).toInt());
            if (!format.isEmpty()) {
                const QStringList subtype = choiceValues(format.first().toObject().value(QStringLiteral("mediaSubtype")));
                u.negotiated = subtype.isEmpty() ? QString() : subtype.first();
            }
            users.append(u);
        }
        return users;
    };
    for (const QJsonValue &v : doc.array()) {
        const QJsonObject o = v.toObject();
        if (o.value(QStringLiteral("type")).toString() != QLatin1String("PipeWire:Interface:Node")) {
            continue;
        }
        const QJsonObject info = o.value(QStringLiteral("info")).toObject();
        const QJsonObject props = info.value(QStringLiteral("props")).toObject();
        if (!props.value(QStringLiteral("media.class")).toString().startsWith(QLatin1String("Video/Source"))) {
            continue;
        }
        CameraNode n;
        n.id = o.value(QStringLiteral("id")).toInt();
        // object.serial (PipeWire's PW_KEY_OBJECT_SERIAL) is never given again; a freed id is
        n.serial = props.value(QStringLiteral("object.serial")).toVariant().toLongLong();
        n.name = props.value(QStringLiteral("node.name")).toString();
        n.description = props.value(QStringLiteral("node.description")).toString();
        if (n.description.isEmpty()) {
            n.description = props.value(QStringLiteral("node.nick")).toString();
        }
        if (n.description.isEmpty()) {
            n.description = n.name;
        }
        n.state = info.value(QStringLiteral("state")).toString();
        n.v4l2Path = props.value(QStringLiteral("api.v4l2.path")).toString();
        if (n.v4l2Path.isEmpty() && props.value(QStringLiteral("object.path")).toString().startsWith(QLatin1String("v4l2:"))) {
            n.v4l2Path = props.value(QStringLiteral("object.path")).toString().mid(5);
        }
        n.api = !n.v4l2Path.isEmpty() ? QStringLiteral("v4l2")
            : (props.value(QStringLiteral("device.api")).toString() == QLatin1String("libcamera") || props.contains(QStringLiteral("api.libcamera.path")))
            ? QStringLiteral("libcamera")
            : QStringLiteral("other");
        n.isDefault = !n.name.isEmpty() && n.name == current;
        n.isConfigured = !n.name.isEmpty() && n.name == configured;
        n.users = usersOf(n.id);
        n.converter = props.value(QStringLiteral("sparky.camera.converter")).toString();
        n.converterError = props.value(QStringLiteral("sparky.camera.converter.error")).toString();
        n.frameDropped = props.value(QStringLiteral("sparky.video.frame-dropped")).toString();
        result.cameras.append(n);
    }
    return result;
}

QString Sparky::Camera::setDefaultCamera(const QString &nodeName)
{
    // The node name goes into JSON by the JSON writer, so no character of it can end the string
    const QByteArray value = QJsonDocument(QJsonObject{{QStringLiteral("name"), nodeName}}).toJson(QJsonDocument::Compact);
    QByteArray out;
    QString error;
    run(QStringLiteral("pw-metadata"), {QStringLiteral("-n"), QStringLiteral("default"), QStringLiteral("0"), QStringLiteral("default.configured.video.source"), QString::fromUtf8(value), QStringLiteral("Spa:String:JSON")}, &out, &error);
    return error;
}
