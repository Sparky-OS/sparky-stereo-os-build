// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QStringList>

// The OpenRGB SDK's packets, as OpenRGB 1.0 documents them (Documentation/OpenRGBSDK.md of the release_1.0 tag) and
// writes them (RGBController::GetDeviceDescriptionData). Only what a panel entry needs: the device list, the profiles,
// a custom mode and the colours of every LED. Nothing here opens a device: these are bytes for OpenRGB's own server.
namespace OpenRgb
{
constexpr quint32 ClientProtocolVersion = 6;
constexpr int HeaderSize = 16;

enum PacketId : quint32 {
    RequestControllerCount = 0,
    RequestControllerData = 1,
    Ack = 10,
    RequestProtocolVersion = 40,
    SetClientName = 50,
    SetServerName = 51,
    SetClientFlags = 52,
    SetServerFlags = 53,
    DeviceListUpdated = 100,
    DetectionStarted = 101,
    DetectionProgressChanged = 102,
    DetectionComplete = 103,
    ProfileList = 150,
    LoadProfile = 152,
    GetActiveProfile = 156,
    ActiveProfileChanged = 157,
    ProfileLoaded = 158,
    ProfileAboutToLoad = 159,
    ProfileListUpdated = 160,
    ClearActiveProfile = 161,
    GetSettings = 250,
    ModifySettings = 252,
    SaveSettings = 254,
    UpdateLeds = 1050,
    SetCustomMode = 1100,
    SignalUpdate = 1150, // the server's notice that a controller changed (protocol 6)
};

enum ClientFlag : quint32 {
    SupportsRgbController = 1u << 0,
    SupportsProfileManager = 1u << 2,
    SupportsSettingsManager = 1u << 4,
    RequestLocalClient = 1u << 16,
};

enum ServerFlag : quint32 {
    LocalClientGranted = 1u << 16,
};

// RGBController.h's update reasons, the second field of a SignalUpdate notice
enum UpdateReason : quint32 {
    UpdateReasonLeds = 0, // UpdateLEDs(): the notice carries the colours only
};

struct Header {
    quint32 deviceId = 0;
    quint32 packetId = 0;
    quint32 size = 0;
};

struct Controller {
    quint32 id = 0; // the unique id (protocol 6) or the index (protocol 0 to 5)
    QString name;
    QString vendor;
    int ledCount = 0;
    QList<quint32> colors; // 0x00BBGGRR, as RGBColor
    bool valid = false;
    bool allBlack() const;
};

QByteArray packet(quint32 deviceId, quint32 packetId, const QByteArray &body = {});
QByteArray u32(quint32 value);
QByteArray cString(const QString &text);
bool readHeader(const QByteArray &buffer, Header *header); // false when the magic is wrong
QList<quint32> parseControllerIds(const QByteArray &body, quint32 protocol, quint32 *count);
Controller parseController(const QByteArray &body, quint32 protocol);
// A SignalUpdate notice (protocol 6): its reason, and the colours (UpdateLEDs) or the whole controller (any other reason),
// read from the notice itself (RGBController::GetColorDescriptionData, GetDeviceDescriptionData), so a client is told
// what changed without asking the server again. False when the notice does not read as that layout.
bool parseSignalUpdate(const QByteArray &body, quint32 protocol, quint32 *reason, QList<quint32> *colors, Controller *controller);
QStringList parseProfileList(const QByteArray &body);
QString parseCString(const QByteArray &body);
QByteArray updateLedsBody(int colorCount, quint32 color);
QByteArray ackBody(quint32 packetId, quint32 status);
}
