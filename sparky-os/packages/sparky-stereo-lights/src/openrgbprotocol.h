// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QStringList>

// The OpenRGB SDK's packets, as OpenRGB 1.0 documents them (Documentation/OpenRGBSDK.md of the release_1.0 tag) and
// writes them (RGBController::GetDeviceDescriptionData). Only what a panel entry needs: the device list, the profiles,
// each device's modes (to tell an effect from black), a custom mode and the colours of every LED. Nothing here opens a
// device: these are bytes for OpenRGB's own server.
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
    UpdateMode = 1101,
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

// RGBControllerInterface.h 99-105 (release_1.0): what a mode's colours are
enum ColorMode : quint32 {
    ColorModeNone = 0, // "Mode has no colors": the device runs the mode's own light (an effect), or a mode named as off
    ColorModePerLed = 1, // "Mode has per LED colors selected"
    ColorModeSpecific = 2, // "Mode specific colors selected"
    ColorModeRandom = 3, // "Mode has random colors selected"
};

// Whether a device shows light, as a person sees it
enum class Light { Dark, Lit, Unknown };

struct Header {
    quint32 deviceId = 0;
    quint32 packetId = 0;
    quint32 size = 0;
};

// One mode as the server describes it (RGBController::GetModeDescription), every field kept so it can be sent back unchanged
// but for its colours: the server takes an UpdateMode only when the rest matches the device's own mode
// (RGBController::SetModeValuesFromMode)
struct Mode {
    QString name;
    quint32 value = 0; // protocol 0 to 5 only
    quint32 flags = 0;
    quint32 speedMin = 0;
    quint32 speedMax = 0;
    quint32 brightnessMin = 0; // protocol 3 and later
    quint32 brightnessMax = 0;
    quint32 colorsMin = 0;
    quint32 colorsMax = 0;
    quint32 speed = 0;
    quint32 brightness = 0;
    quint32 direction = 0;
    quint32 colorMode = ColorModeNone;
    QList<quint32> colors; // the mode's own colours (ColorModeSpecific)
    bool namedOff() const;
};

struct Zone {
    int ledCount = 0;
    int activeMode = -1; // protocol 6: the zone's own mode, -1 for the device's
    QList<Mode> modes; // protocol 6: the zone's own modes
};

struct Controller {
    quint32 id = 0; // the unique id (protocol 6) or the index (protocol 0 to 5)
    QString name;
    QString vendor;
    int ledCount = 0;
    int activeMode = -1;
    QList<Mode> modes;
    QList<Zone> zones;
    QList<quint32> colors; // 0x00BBGGRR, as RGBColor
    bool valid = false;
    // Lit: some part runs a mode that shows light (an effect, a mode colour or an LED that is not black); Dark: every part is
    // black or in a mode named as off; Unknown: not read whole, or a mode index the device does not have
    Light light() const;
    // the mode RGBController::SetCustomMode chooses (RGBController.cpp 1484-1516): the first of Direct, Custom, Static whose
    // colours are per LED or the mode's own; -1 when the device has none
    int customMode() const;
    // a mode named as off with no colours, -1 when the device has none
    int offMode() const;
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
// UpdateMode (NetworkServer::ProcessRequest_RGBController_UpdateSaveMode): data_size, the mode's index, the mode as the
// negotiated protocol describes it (RGBController::SetModeDescription)
QByteArray updateModeBody(int index, const Mode &mode, quint32 protocol);
QByteArray ackBody(quint32 packetId, quint32 status);
}
