// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// The 3D format of a Throw's network screen, as Stereo KWin's output says it (row 888): the current mode's flags of
// kde_output_device_v2 (the edition's plasma-wayland-protocols: side by side half and full, top and bottom, rows, columns,
// checkerboard, anaglyph). The format is the output's, chosen in Display Settings; the daemon only reads it so the encoder
// can write the matching frame packing SEI (H.264 D.2.26). Anaglyph and 2D give no packing.
// The output's eye swap is read for the log only: KWin already draws the right eye's picture in frame 0 when the output
// swaps (s66-0003), so the mark keeps the mode's own order and the exchanged pictures do the correcting (row 888,
// continuation 2: "under the output's eye swap the mark stays left eye first").
#pragma once

#include <KPipeWire/PipeWireBaseEncodedStream>

#include <QHash>
#include <QObject>
#include <QSet>
#include <QString>
#include <QTimer>

struct wl_proxy;

namespace Throw
{

class OutputFormat : public QObject
{
    Q_OBJECT
public:
    using FramePacking = PipeWireBaseEncodedStream::FramePacking;
    enum class Reading {
        Waiting, // the network screen is not listed yet
        Read, // packing() is the screen's
        Unreadable, // reason() says why; the screen's format is not known
    };

    // deviceId: the device's identity, which KWin's name of the network screen carries
    explicit OutputFormat(const QString &deviceId, QObject *parent = nullptr);
    ~OutputFormat() override;
    void start();
    // the network screen exists now: it is listed within ListWaitMs, or the format is unreadable
    void expectScreen();

    Reading reading() const
    {
        return m_reading;
    }
    QString reason() const
    {
        return m_reason;
    }
    FramePacking packing() const
    {
        return m_packing;
    }
    bool swapEyes() const
    {
        return m_swapEyes;
    }
    static QString words(const FramePacking &packing); // for sentences and the log: "side by side, left eye first"
    QString words() const
    {
        return words(m_packing);
    }

    // called from the protocol's dispatchers
    struct Output {
        wl_proxy *proxy = nullptr;
        QString name;
        wl_proxy *currentMode = nullptr;
        bool swapEyes = false;
    };
    QHash<wl_proxy *, Output> m_outputs;
    QHash<wl_proxy *, quint32> m_modeFlags;
    QSet<wl_proxy *> m_modes;
    void adopt(wl_proxy *output);
    void outputDone(wl_proxy *output);
    void modeRemoved(wl_proxy *mode);

Q_SIGNALS:
    void changed(const PipeWireBaseEncodedStream::FramePacking &packing);
    void unreadable(const QString &reason);

private:
    void bind(quint32 name, quint32 version);
    void setUnreadable(const QString &reason);
    wl_proxy *m_registry = nullptr;
    quint32 m_registryVersion = 0;

    QString m_deviceId;
    Reading m_reading = Reading::Waiting;
    QString m_reason;
    FramePacking m_packing;
    bool m_swapEyes = false;
    QTimer m_listWait;
};

} // namespace Throw
