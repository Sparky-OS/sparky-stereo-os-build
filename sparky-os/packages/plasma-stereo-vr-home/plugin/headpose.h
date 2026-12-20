/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <core/output.h>

#include <QObject>
#include <QQmlEngine>
#include <QQuaternion>
#include <QQuickItem>
#include <QSocketNotifier>
#include <QTimer>

#include <memory>


/**
 * The head's orientation from the paired phone's pose stream: the record the OpenXR runtime's phone pose provider
 * reads (160 bytes, "SDVR", ABI 1, little endian), on the same socket ($XDG_RUNTIME_DIR/stereodroidvr/pose, one
 * peer, the same user), with the provider's rules for a usable pose. Orientation only, as the stream carries; no
 * prediction. When no usable pose arrives for 100 ms the head holds its last orientation and the state says why.
 */
class HeadPose : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString socketPath READ socketPath CONSTANT)
    Q_PROPERTY(QQuaternion orientation READ orientation NOTIFY orientationChanged)
    Q_PROPERTY(bool tracking READ tracking NOTIFY stateChanged)
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    Q_PROPERTY(quint64 origin READ origin NOTIFY originChanged)
    /// A phone is registered on the socket (from its register record to its unregister record or its leaving).
    Q_PROPERTY(bool registered READ registered NOTIFY registeredChanged)
    /// The register record's output id (32 hexadecimal digits), empty while none is registered.
    Q_PROPERTY(QString outputId READ outputId NOTIFY registeredChanged)
    /// The output the problem says the pose stopped on (its name, set by the home).
    Q_PROPERTY(QString outputName MEMBER m_outputName NOTIFY outputNameChanged)
    /// How long a registered phone may send no usable pose before the person is told, milliseconds.
    Q_PROPERTY(int stopAfter MEMBER m_stopAfterMs NOTIFY stopAfterChanged)
    /// Whether the problem "the pose stopped" is kept now.
    Q_PROPERTY(bool stopKept READ stopKept NOTIFY stopKeptChanged)

public:
    explicit HeadPose(QObject *parent = nullptr);
    ~HeadPose() override;

    bool active() const;
    void setActive(bool active);
    QString socketPath() const;
    QQuaternion orientation() const;
    bool tracking() const;
    QString state() const;
    quint64 origin() const;
    bool registered() const;
    QString outputId() const;
    bool stopKept() const;

    /// Marks the poses a frame of @a item's window was drawn with, for the pose-to-picture times.
    Q_INVOKABLE void watchRendering(QQuickItem *item);
    /// Logs pose-to-picture times when @a output presents a frame drawn with a new pose.
    Q_INVOKABLE void watchOutput(KWin::LogicalOutput *output);

Q_SIGNALS:
    void activeChanged();
    void orientationChanged();
    void stateChanged();
    void originChanged();
    void registeredChanged();
    void outputNameChanged();
    void stopAfterChanged();
    void stopKeptChanged();

private:
    void listen();
    void stop();
    void accept();
    void readPeer();
    void dropPeer(const QString &why);
    void setState(bool tracking, const QString &state);
    void checkStale();
    void setRegistered(bool registered, const QString &outputId);
    bool keepRecord(bool notify);
    void keepStop();
    void tellStop(quint64 since);
    void posesReturned(quint64 now);
    void endHold();
    void clearStop();

    bool m_active = false;
    QString m_socketPath;
    int m_listenFd = -1;
    int m_peerFd = -1;
    std::unique_ptr<QSocketNotifier> m_listenNotifier;
    std::unique_ptr<QSocketNotifier> m_peerNotifier;
    bool m_registered = false;
    QQuaternion m_orientation;
    bool m_tracking = false;
    QString m_state = QStringLiteral("waiting for the phone");
    quint64 m_origin = 0;
    quint64 m_lastCapture = 0;
    quint64 m_lastArrival = 0;
    quint64 m_renderedCapture = 0;
    quint64 m_renderedArrival = 0;
    quint64 m_renderedAt = 0;
    bool m_presentPending = false;
    quint64 m_lastValidArrival = 0;
    QTimer m_staleTimer;
    QString m_outputId;
    QString m_outputName;
    int m_stopAfterMs = 0; // StopAfterMs (headpose.cpp), set by the constructor
    quint64 m_registeredAt = 0;
    bool m_phoneNotTracking = false;
    bool m_stopKept = false; // "the pose stopped" is kept, listed or to be shown (row 1308)
    bool m_inStop = false; // no usable pose for more than StopAfterMs, since the last one or the registration
    bool m_stopJudged = false; // the running stop reached StopAfterMs + ToldAfterMs and was told or kept listed
    bool m_stopToldInSession = false; // a stop of this phone session was told: its message is not free
    quint64 m_posesReturnedAt = 0; // when poses last returned after a stop, in this phone session
    quint64 m_stopToldAt = 0; // when the record was kept again to be shown; 0 while it is listed
    quint64 m_holdUntil = 0; // poses returned: the record shown stands until then (ShownForMs after it was told)
};
