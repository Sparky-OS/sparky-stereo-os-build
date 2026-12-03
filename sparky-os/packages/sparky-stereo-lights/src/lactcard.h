// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#pragma once

#include <QLocalSocket>
#include <QObject>
#include <QQmlEngine>
#include <QTimer>
#include <QVariantList>

class QProcess;

// The graphics cards as LACT has them, read through LACT's own daemon socket (/run/lactd.sock, one JSON request per line,
// LACT's docs/API.md). This object never opens a device or a sysfs file: LACT owns the cards. It reads once when the panel
// starts, once when the pointer rests on the entry, and every two seconds only while its pop-up is open; otherwise it waits.
class LactCard : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY changed)
    Q_PROPERTY(bool popupOpen READ popupOpen WRITE setPopupOpen NOTIFY changed)
    Q_PROPERTY(bool installed READ installed NOTIFY changed)
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString socketGroup READ socketGroup NOTIFY changed)
    Q_PROPERTY(QVariantList cards READ cards NOTIFY changed)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY changed)
    Q_PROPERTY(QString currentProfile READ currentProfile NOTIFY changed)
    Q_PROPERTY(bool autoSwitch READ autoSwitch NOTIFY changed)
    Q_PROPERTY(QString problem READ problem NOTIFY changed)

public:
    explicit LactCard(QObject *parent = nullptr);
    ~LactCard() override;

    bool active() const;
    void setActive(bool active);
    bool popupOpen() const;
    void setPopupOpen(bool open);
    bool installed() const;
    QString state() const;
    QString socketGroup() const;
    QVariantList cards() const;
    QStringList profiles() const;
    QString currentProfile() const;
    bool autoSwitch() const;
    QString problem() const;

    Q_INVOKABLE void setProfile(const QString &name);
    Q_INVOKABLE void startService();
    Q_INVOKABLE void openLact();

public Q_SLOTS:
    void poke();

Q_SIGNALS:
    void changed();

private:
    enum class Request { Devices, Stats, Profiles, SetProfile };
    void attempt();
    void readAll();
    void readStats();
    void request(Request kind, const QByteArray &json, const QString &card = {});
    void onReadyRead();
    void handle(Request kind, const QString &card, const QJsonObject &reply, const QByteArray &raw);
    void setState(const QString &state);
    void setProblem(const QString &text);
    static QString serviceDidNotStart();

    bool m_active = false;
    bool m_popupOpen = false;
    QString m_executable;
    QString m_socketPath;
    QLocalSocket m_socket;
    QTimer m_refresh;
    QTimer m_serviceWait;
    int m_serviceTries = 0;
    QProcess *m_serviceStart = nullptr; // systemctl, while it runs
    bool m_startFailed = false; // said until the next start or an answer
    QByteArray m_buffer;
    QList<QPair<Request, QString>> m_pending;
    QString m_state = QStringLiteral("connecting");
    QString m_socketGroup;
    QStringList m_cardIds;
    QHash<QString, QVariantMap> m_cards;
    QStringList m_profiles;
    QString m_currentProfile;
    bool m_autoSwitch = false;
    QString m_problem;
};
