// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include "openrgbprotocol.h"

#include <QObject>
#include <QQmlEngine>
#include <QTcpSocket>
#include <QTimer>

class QSocketNotifier;

class OpenRgbSettingsWriter;

// The lights as OpenRGB has them, read and set through OpenRGB's own SDK server on this computer (127.0.0.1). This object
// never opens a device: OpenRGB owns them, and only OpenRGB's server is spoken to. The state says plainly when OpenRGB is
// not installed, not running, or running without its server, so the panel never shows an empty list as if all were well.
//
// It does no work while nothing changes: while connected it waits on the socket (OpenRGB's notices and the socket's own
// disconnect tell it everything); while OpenRGB is out of reach it tries one connection per interval, slower while its
// pop-up is closed, also at once when a tray item registers on the session bus (OpenRGB's own icon at its start). It reads
// /proc only after a refused connection that a person or an event caused (the pointer on the entry, the pop-up, a tray item
// registering, OpenRGB closing the connection), to tell "not running" from "running without its server"; a refusal of the
// timer's own attempt keeps what is known, and an OpenRGB once found is watched through a pidfd, which wakes the entry only
// when that process ends.
class OpenRgbLights : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY changed)
    Q_PROPERTY(bool popupOpen READ popupOpen WRITE setPopupOpen NOTIFY changed)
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

    bool active() const;
    void setActive(bool active);
    bool popupOpen() const;
    void setPopupOpen(bool open);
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

    Q_INVOKABLE void loadProfile(const QString &name);
    Q_INVOKABLE void setLightsOn(bool on);
    Q_INVOKABLE void startOpenRgb();
    Q_INVOKABLE void openOpenRgb();
    Q_INVOKABLE void switchServerOn();

public Q_SLOTS:
    // the pointer on the entry, its pop-up opened, a tray item registered on the session bus: if OpenRGB is out of reach,
    // one attempt now
    void poke();

Q_SIGNALS:
    void changed();

private:
    void attempt(bool looked = true);
    void scheduleRetry();
    void refused();
    bool openRgbRunning();
    void watchPid();
    bool startWatched(const QStringList &arguments);
    void unwatchPid();
    int readPort() const;
    void send(quint32 deviceId, quint32 packetId, const QByteArray &body = {});
    void onReadyRead();
    void handle(const OpenRgb::Header &header, const QByteArray &body);
    void signalUpdate(quint32 deviceId, const QByteArray &body);
    void requestControllers();
    void requestNextController();
    void requestProfiles();
    void dropConnection();
    void rememberProfile(const QString &name);
    void setProblem(const QString &text);
    void clearProblem();
    void setSettingsProblem(const QString &text);
    void shown();
    void observe();
    bool allDark() const;
    bool lightsOffState() const;
    void recordAct(bool on, const QString &profile, const char *what);
    void followAct(bool on, const QString &profile);
    void firstRun();
    void firstRunRead(bool enabled, const QString &name);
    void followPendingAct();
    void turnOff();
    void checkOff();
    void restoreAtLogin();
    QString openRgbInstance();
    QStringList serverArguments(bool minimized) const;

    bool m_active = false;
    bool m_popupOpen = false;
    QTcpSocket m_socket;
    QTimer m_retry;
    QTimer m_versionWait;
    QTimer m_restoreWait;
    QByteArray m_buffer;
    QString m_executable;
    bool m_running = false;
    bool m_handshakeDone = false;
    bool m_refused = false; // the last connection attempt failed
    bool m_tried = false; // at least one attempt has ended
    qint64 m_pid = 0; // OpenRGB's process, once /proc showed it
    qint64 m_pidSeen = 0;
    bool m_startEnded = false; // the OpenRGB the entry started ended before it answered: said until the next start or answer
    int m_pidFd = -1; // a pidfd of m_pid: readable when that process ends
    QSocketNotifier *m_pidNotifier = nullptr;
    bool m_attemptLooked = true; // the attempt under way was caused by a person or an event, not by the interval alone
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
    QString m_settingsProblem; // OpenRGB's Load Profile on Open could not be read or set: said until a later read or write succeeds
    bool m_shownLightsOn = false;
    QStringList m_shownNames;
    bool m_restorePending = false; // a new connection: the lights at login are still to be put back
    bool m_detecting = false;
    bool m_profileLoading = false; // between OpenRGB's ProfileAboutToLoad and the active profile it then announces
    QTimer m_profileLoadingEnd;
    qint64 m_ownChangeUntil = 0; // the entry's own change of the lights settles until then: its notices are not someone's act
    // the lights as last seen on this connection, so a change seen in OpenRGB's notices can be told from a first reading
    bool m_baseValid = false;
    QList<quint32> m_baseIds;
    bool m_baseOff = false;
    bool m_baseDark = false;
    QTimer m_offCheck; // a moment after the lights were turned off: read them back and say any that stayed lit
    bool m_offCheckPending = false;
    OpenRgbSettingsWriter *m_writer = nullptr;
    bool m_firstRead = false; // OpenRGB's Load Profile on Open is being read for the entry's first run
    bool m_writeAfterRead = false; // an act of this session came while OpenRGB's own setting was not known yet
};
