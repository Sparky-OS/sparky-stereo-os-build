// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <QList>
#include <QString>

// The cameras of the session as PipeWire sees them (Video/Source nodes), and the session's default video source,
// which WirePlumber keeps (metadata "default": default.configured.video.source is the person's choice and is saved
// by WirePlumber across restarts, default.video.source is the node every program that asks PipeWire gets).
namespace Sparky::Camera
{
// A program linked to a camera node: its client node's input port, and what that port accepts
struct NodeUser {
    QString program; // application.name, else the binary, else the node's name
    qint64 pid = 0; // application.process.id, 0 when PipeWire does not know it
    QStringList takes; // the formats the program's port lists: "mjpg", "h264", "raw:YUY2", "raw" (any uncompressed format)
    bool formatsKnown = false; // the port listed its formats (EnumFormat)
    QString negotiated; // the media subtype its port negotiated (Format): "raw", "mjpg"...; empty when not known
};

struct CameraNode {
    int id = 0;
    qint64 serial = 0; // object.serial: unique for the session's life, so a camera plugged in again is a new node even with a reused id
    QString name; // node.name: the stable name WirePlumber stores
    QString description;
    QString v4l2Path; // /dev/videoN when the node is a V4L2 device
    QString api; // v4l2, libcamera or other
    QString state;
    bool isDefault = false; // WirePlumber's current default.video.source
    bool isConfigured = false; // the person's choice (default.configured.video.source)
    QList<NodeUser> users; // the programs linked to this node now
    QString converter; // sparky.camera.converter: the converter PipeWire's video adapter has for this camera (row 682)
    QString converterError; // sparky.camera.converter.error: why the camera was made without it
    QString frameDropped; // sparky.video.frame-dropped: PipeWire's converter left out a frame larger than its buffer (row 682)
};

struct NodeList {
    QList<CameraNode> cameras;
    QString error; // empty when PipeWire answered
};

NodeList listCameraNodes();
// Sets default.configured.video.source; WirePlumber saves it and moves default.video.source. Empty string on success.
QString setDefaultCamera(const QString &nodeName);
}
