// SPDX-License-Identifier: GPL-3.0-or-later
#include <KPluginFactory>
#include <KQuickConfigModule>

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>

namespace
{
const QString helper = QStringLiteral("/usr/libexec/sparky-stereo-boot-analysis/observe.py");

QJsonObject messages(const QString &lang)
{
    QFile file(QStringLiteral("/usr/share/sparky-stereo-boot-analysis/messages/") + lang + QStringLiteral(".json"));
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QJsonDocument::fromJson(file.readAll()).object();
}

QJsonObject localMessages()
{
    QStringList candidates = QString::fromLocal8Bit(qgetenv("LANGUAGE")).split(QLatin1Char(':'), Qt::SkipEmptyParts);
    candidates.append(QLocale().name());
    for (QString candidate : candidates) {
        candidate.replace(QLatin1Char('-'), QLatin1Char('_'));
        if (!QRegularExpression(QStringLiteral("^[a-z]{2}(_[A-Z]{2})?$")).match(candidate).hasMatch()) {
            continue;
        }
        if (candidate == QStringLiteral("pt")) {
            candidate = QStringLiteral("pt_BR");
        }
        QJsonObject result = messages(candidate);
        if (result.isEmpty()) {
            result = messages(candidate.section(QLatin1Char('_'), 0, 0));
        }
        if (!result.isEmpty()) {
            return result;
        }
    }
    return messages(QStringLiteral("en"));
}
}

class BootKcm final : public KQuickConfigModule
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY dataChanged)
    Q_PROPERTY(QString error READ error NOTIFY dataChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    BootKcm(QObject *parent, const KPluginMetaData &meta)
        : KQuickConfigModule(parent, meta)
        , m_messages(localMessages())
    {
        setButtons({});
        auto timer = new QTimer(this);
        timer->setInterval(2000);
        connect(timer, &QTimer::timeout, this, &BootKcm::refresh);
        timer->start();
        refresh();
    }

    QVariantMap data() const { return m_data; }
    QString error() const { return m_error; }
    bool busy() const { return m_busy; }

    Q_INVOKABLE QString label(const QString &key) const
    {
        return m_messages.value(key).toString();
    }

    Q_INVOKABLE QString seconds(double microseconds) const
    {
        return label(QStringLiteral("seconds")).arg(QLocale().toString(microseconds / 1000000, 'f', 2));
    }

    Q_INVOKABLE void plot()
    {
        if (!m_plotDir.isValid()) {
            showError(label(QStringLiteral("plot-failed")));
            return;
        }
        const QString file = m_plotDir.filePath(QStringLiteral("boot-%1.svg").arg(++m_plotSequence));
        auto process = new QProcess(this);
        process->setStandardOutputFile(file);
        connect(process, &QProcess::finished, this, [this, process, file](int status, QProcess::ExitStatus exit) {
            if (status || exit != QProcess::NormalExit) {
                showError(label(QStringLiteral("plot-failed")) + QLatin1Char('\n') + QString::fromUtf8(process->readAllStandardError()).trimmed());
            } else {
                Q_EMIT plotReady(QUrl::fromLocalFile(file));
            }
            process->deleteLater();
        });
        connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) {
                showError(label(QStringLiteral("plot-failed")));
                process->deleteLater();
            }
        });
        process->start(QStringLiteral("/usr/bin/systemd-analyze"), {QStringLiteral("plot")});
    }

    Q_INVOKABLE void repair(int line, const QString &digest)
    {
        if (m_busy) {
            return;
        }
        m_busy = true;
        Q_EMIT busyChanged();
        auto process = new QProcess(this);
        connect(process, &QProcess::finished, this, [this, process](int status, QProcess::ExitStatus exit) {
            m_busy = false;
            Q_EMIT busyChanged();
            const QString detail = QString::fromUtf8(process->readAllStandardError()).trimmed();
            if (status || exit != QProcess::NormalExit) {
                showError(label(QStringLiteral("repair-failed")) + QLatin1Char('\n') + detail);
            } else {
                m_repaired = true;
                showError(label(QStringLiteral("repair-done")));
            }
            refresh();
            process->deleteLater();
        });
        connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) {
                m_busy = false;
                Q_EMIT busyChanged();
                showError(label(QStringLiteral("repair-failed")));
                process->deleteLater();
            }
        });
        process->start(QStringLiteral("/usr/bin/pkexec"), {helper, QStringLiteral("repair"), QString::number(line), digest});
    }

    Q_INVOKABLE bool repaired() const { return m_repaired; }

Q_SIGNALS:
    void dataChanged();
    void busyChanged();
    void plotReady(const QUrl &url);

private:
    void showError(const QString &error)
    {
        m_error = error;
        Q_EMIT dataChanged();
    }

    void refresh()
    {
        if (m_reading) {
            return;
        }
        m_reading = true;
        auto process = new QProcess(this);
        connect(process, &QProcess::finished, this, [this, process](int status, QProcess::ExitStatus exit) {
            m_reading = false;
            const auto result = QJsonDocument::fromJson(process->readAllStandardOutput());
            if (status || exit != QProcess::NormalExit || !result.isObject()) {
                m_data.clear();
                showError(label(QStringLiteral("read-failed")) + QLatin1Char('\n') + QString::fromUtf8(process->readAllStandardError()).trimmed());
            } else if (const auto update = result.object().toVariantMap(); update != m_data) {
                m_data = update;
                Q_EMIT dataChanged();
            }
            process->deleteLater();
        });
        connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) {
                m_reading = false;
                m_data.clear();
                showError(label(QStringLiteral("read-failed")));
                process->deleteLater();
            }
        });
        process->start(helper, {QStringLiteral("read")});
    }

    const QJsonObject m_messages;
    QVariantMap m_data;
    QString m_error;
    QTemporaryDir m_plotDir;
    int m_plotSequence = 0;
    bool m_reading = false;
    bool m_busy = false;
    bool m_repaired = false;
};

K_PLUGIN_CLASS_WITH_JSON(BootKcm, "kcm_sparkystereo_boot.json")

#include "bootkcm.moc"
