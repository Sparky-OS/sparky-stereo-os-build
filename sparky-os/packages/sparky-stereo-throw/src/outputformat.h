// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// The 3D format and eye swap of a Throw's network screen, as Stereo KWin's output says them (row 888): the current
// mode's flags of kde_output_device_v2 (the edition's plasma-wayland-protocols: side by side half and full, top and
// bottom, rows, columns, checkerboard, anaglyph) and its stereo_swap_eyes event. The format and the swap are the
// output's, chosen in Display Settings; the daemon only reads them so the encoder can write the matching frame packing
// SEI (H.264 D.2.26). Anaglyph and 2D give no packing.
#pragma once

#include <KPipeWire/PipeWireBaseEncodedStream>

#include <QHash>
#include <QObject>
#include <QString>

struct wl_proxy;

namespace Throw
{

class OutputFormat : public QObject
{
    Q_OBJECT
public:
    // outputName: the device's identity, which KWin's name of the network screen carries
    explicit OutputFormat(const QString &deviceId, QObject *parent = nullptr);
    ~OutputFormat() override;
    void start();

    PipeWireBaseEncodedStream::FramePacking packing() const
    {
        return m_packing;
    }
    bool rightFirst() const
    {
        return m_rightFirst;
    }
    QString words() const; // for the log: "side by side, left eye first"

    // called from the protocol's dispatchers
    struct Output {
        wl_proxy *proxy = nullptr;
        QString name;
        wl_proxy *currentMode = nullptr;
        bool swapEyes = false;
    };
    QHash<wl_proxy *, Output> m_outputs;
    QHash<wl_proxy *, quint32> m_modeFlags;
    void adopt(wl_proxy *output);
    void outputDone(wl_proxy *output);

Q_SIGNALS:
    void changed(PipeWireBaseEncodedStream::FramePacking packing, bool rightFirst);

private:
    void bind(quint32 name, quint32 version);
    wl_proxy *m_registry = nullptr;

    QString m_deviceId;
    PipeWireBaseEncodedStream::FramePacking m_packing = PipeWireBaseEncodedStream::FramePacking::None;
    bool m_rightFirst = false;
    bool m_seen = false;
};

} // namespace Throw
