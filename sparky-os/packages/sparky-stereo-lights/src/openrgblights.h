// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include "openrgbprotocol.h"

#include <QObject>
#include <QQmlEngine>
#include <QTcpSocket>
#include <QTimer>

// The lights as OpenRGB has them, read and set through OpenRGB's own SDK server on this computer (127.0.0.1). This object
// never opens a device: OpenRGB owns them, and only OpenRGB's server is spoken to. The state says plainly when OpenRGB is
// not installed, not running, or running without its server, so the panel never shows an empty list as if all were well.
class OpenRgbLights : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool installed READ installed NOTIFY changed)
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(int deviceCount READ deviceCount NOTIFY changed)
    Q_PROPERTY(QStringList deviceNames READ deviceNames NOTIFY changed)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY changed)
    Q_PROPERTY(QString activeProfile READ activeProfile NOTIFY changed)
    Q_PROPERTY(QString lastProfile READ lastProfile NOTIFY changed)
    Q_PROPERTY(bool lightsOn READ lightsOn NOTIFY changed)
    Q_PROPERTY(bool canTurnOn READ canTurnOn NOTIFY changed)
    Q_PROPERTY(bool starting READ starting NOTIFY changed)
    Q_PROPERTY(QString problem READ problem NOTIFY changed)
    Q_PROPERTY(int port READ port NOTIFY changed)

public:
    explicit OpenRgbLights(QObject *parent = nullptr);
    ~OpenRgbLights() override;

    bool installed() const;
    QString state() const;
    int deviceCount() const;
    QStringList deviceNames() const;
    QStringList profiles() const;
    QString activeProfile() const;
    QString lastProfile() const;
    bool lightsOn() const;
    bool canTurnOn() const;
    bool starting() const;
    QString problem() const;
    int port() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void loadProfile(const QString &name);
    Q_INVOKABLE void setLightsOn(bool on);
    Q_INVOKABLE void startOpenRgb();
    Q_INVOKABLE void openOpenRgb();

Q_SIGNALS:
    void changed();

private:
    void tick();
    bool openRgbRunning() const;
    int readPort() const;
    void send(quint32 deviceId, quint32 packetId, const QByteArray &body = {});
    void onReadyRead();
    void handle(const OpenRgb::Header &header, const QByteArray &body);
    void requestControllers();
    void requestNextController();
    void requestProfiles();
    void dropConnection();
    void rememberProfile(const QString &name);
    void setProblem(const QString &text);

    QTcpSocket m_socket;
    QTimer m_tick;
    QTimer m_versionWait;
    QByteArray m_buffer;
    QString m_executable;
    bool m_running = false;
    bool m_handshakeDone = false;
    bool m_refused = false; // running, and the connection to its server was refused or failed
    qint64 m_startRequested = 0;
    quint32 m_protocol = 0;
    int m_port = 6742;
    QList<quint32> m_pendingIds;
    QList<OpenRgb::Controller> m_controllers;
    QList<OpenRgb::Controller> m_incoming;
    bool m_fetching = false;
    bool m_refetch = false; // asked while a read was running: read again when it ends
    QStringList m_profiles;
    QString m_activeProfile;
    QString m_lastProfile;
    QString m_problem;
};
