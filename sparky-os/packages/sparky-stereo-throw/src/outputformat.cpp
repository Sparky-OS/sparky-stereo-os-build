// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "outputformat.h"
#include "logging.h"
#include "networkscreen.h"

#include "kde-output-device-v2-client-protocol.h"

#include <cstring>
#include <wayland-client.h>

namespace Throw
{

namespace
{
// the mode flags of the edition's kde_output_device_mode_v2 (plasma-wayland-protocols +stereo3d16, stereo3d.patch)
constexpr quint32 SideBySideHalf = 0x4;
constexpr quint32 TopAndBottom = 0x8;
constexpr quint32 SideBySideFull = 0x20;
constexpr quint32 RowsLeftFirst = 0x100;
constexpr quint32 RowsRightFirst = 0x200;
constexpr quint32 ColumnsLeftFirst = 0x400;
constexpr quint32 ColumnsRightFirst = 0x800;
constexpr quint32 CheckerboardLeftFirst = 0x1000;
constexpr quint32 CheckerboardRightFirst = 0x2000;

// one dispatcher per interface: only the events this daemon reads, by name, whatever version KWin sends
int modeDispatcher(const void *, void *target, uint32_t, const wl_message *message, wl_argument *args)
{
    auto *self = static_cast<OutputFormat *>(wl_proxy_get_user_data(static_cast<wl_proxy *>(target)));
    if (!std::strcmp(message->name, "flags")) {
        self->m_modeFlags.insert(static_cast<wl_proxy *>(target), args[0].u);
    }
    return 0;
}

int outputDispatcher(const void *, void *target, uint32_t, const wl_message *message, wl_argument *args);

int registryDispatcher(const void *, void *target, uint32_t, const wl_message *message, wl_argument *args)
{
    auto *self = static_cast<OutputFormat *>(wl_proxy_get_user_data(static_cast<wl_proxy *>(target)));
    if (!std::strcmp(message->name, "output") && args[0].o) {
        self->adopt(reinterpret_cast<wl_proxy *>(args[0].o));
    }
    return 0;
}

int outputDispatcher(const void *, void *target, uint32_t, const wl_message *message, wl_argument *args)
{
    auto *proxy = static_cast<wl_proxy *>(target);
    auto *self = static_cast<OutputFormat *>(wl_proxy_get_user_data(proxy));
    OutputFormat::Output &output = self->m_outputs[proxy];
    output.proxy = proxy;
    if (!std::strcmp(message->name, "name")) {
        output.name = QString::fromUtf8(args[0].s);
        qCDebug(THROW) << "output device" << output.name;
    } else if (!std::strcmp(message->name, "mode")) {
        auto *mode = reinterpret_cast<wl_proxy *>(args[0].o);
        if (mode) {
            wl_proxy_set_user_data(mode, self);
            wl_proxy_add_dispatcher(mode, modeDispatcher, nullptr, self);
        }
    } else if (!std::strcmp(message->name, "current_mode")) {
        output.currentMode = reinterpret_cast<wl_proxy *>(args[0].o);
    } else if (!std::strcmp(message->name, "stereo_swap_eyes")) {
        output.swapEyes = args[0].u != 0;
    } else if (!std::strcmp(message->name, "done")) {
        qCDebug(THROW) << "output device" << output.name << "done, current mode flags" << self->m_modeFlags.value(output.currentMode) << "swap" << output.swapEyes;
        self->outputDone(proxy);
    }
    return 0;
}
} // namespace

OutputFormat::OutputFormat(const QString &deviceId, QObject *parent)
    : QObject(parent)
    , m_deviceId(deviceId)
{
}

OutputFormat::~OutputFormat()
{
    for (auto it = m_outputs.begin(); it != m_outputs.end(); ++it) {
        if (it->proxy) {
            kde_output_device_v2_release(reinterpret_cast<kde_output_device_v2 *>(it->proxy));
        }
    }
    if (m_registry) {
        kde_output_device_registry_v2_stop(reinterpret_cast<kde_output_device_registry_v2 *>(m_registry));
        wl_proxy_destroy(m_registry);
    }
    WaylandConnection::instance()->flush();
}

void OutputFormat::start()
{
    auto *connection = WaylandConnection::instance();
    connect(connection, &WaylandConnection::outputRegistryAnnounced, this, &OutputFormat::bind);
    for (const auto &[name, version] : std::as_const(connection->m_outputRegistries)) {
        bind(name, version);
    }
    connection->flush();
}

void OutputFormat::bind(quint32 name, quint32 version)
{
    auto *registry = WaylandConnection::instance()->registry();
    const quint32 v = qMin<quint32>(version, quint32(kde_output_device_registry_v2_interface.version));
    if (!registry || m_registry || v < 21) {
        // below version 21 binding the registry is a protocol error (unsupported_version)
        return;
    }
    m_registry = static_cast<wl_proxy *>(wl_registry_bind(registry, name, &kde_output_device_registry_v2_interface, v));
    wl_proxy_add_dispatcher(m_registry, registryDispatcher, nullptr, this);
    qCDebug(THROW) << "reading the 3D format of" << (QStringLiteral("Virtual-") + m_deviceId) << "from KWin's output devices (registry version" << v << ")";
    WaylandConnection::instance()->flush();
}

void OutputFormat::adopt(wl_proxy *output)
{
    wl_proxy_add_dispatcher(output, outputDispatcher, nullptr, this);
    m_outputs.insert(output, Output{output, QString(), nullptr, false});
}

void OutputFormat::outputDone(wl_proxy *proxy)
{
    const Output output = m_outputs.value(proxy);
    // KWin names a network screen "Virtual-" and the name the daemon gave it, the device's identity (KWin 6.7.4
    // drm_virtual_output.cpp:33, virtual_backend.cpp:125)
    if (output.name != QLatin1String("Virtual-") + m_deviceId) {
        return;
    }
    const quint32 flags = m_modeFlags.value(output.currentMode);
    using FP = PipeWireBaseEncodedStream::FramePacking;
    FP packing = FP::None;
    bool rightFirst = false;
    if (flags & (SideBySideHalf | SideBySideFull)) {
        packing = FP::SideBySide;
    } else if (flags & TopAndBottom) {
        packing = FP::TopBottom;
    } else if (flags & (RowsLeftFirst | RowsRightFirst)) {
        packing = FP::Rows;
        rightFirst = flags & RowsRightFirst;
    } else if (flags & (ColumnsLeftFirst | ColumnsRightFirst)) {
        packing = FP::Columns;
        rightFirst = flags & ColumnsRightFirst;
    } else if (flags & (CheckerboardLeftFirst | CheckerboardRightFirst)) {
        packing = FP::Checkerboard;
        rightFirst = flags & CheckerboardRightFirst;
    }
    // the output's eye swap gives the other order (KWin draws the right eye in the first place when it swaps); it has no
    // effect on 2D and anaglyph
    if (packing != FP::None && output.swapEyes) {
        rightFirst = !rightFirst;
    }
    if (m_seen && packing == m_packing && rightFirst == m_rightFirst) {
        return;
    }
    m_seen = true;
    m_packing = packing;
    m_rightFirst = rightFirst;
    qCInfo(THROW) << "the network screen" << output.name << "is in" << words() << QStringLiteral("(mode flags 0x%1)").arg(flags, 0, 16);
    Q_EMIT changed(packing, rightFirst);
}

QString OutputFormat::words() const
{
    using FP = PipeWireBaseEncodedStream::FramePacking;
    QString w;
    switch (m_packing) {
    case FP::None:
        return QStringLiteral("2D (no frame packing)");
    case FP::SideBySide:
        w = QStringLiteral("side by side");
        break;
    case FP::TopBottom:
        w = QStringLiteral("top and bottom");
        break;
    case FP::Rows:
        w = QStringLiteral("rows");
        break;
    case FP::Columns:
        w = QStringLiteral("columns");
        break;
    case FP::Checkerboard:
        w = QStringLiteral("checkerboard");
        break;
    }
    return w + (m_rightFirst ? QStringLiteral(", right eye first") : QStringLiteral(", left eye first"));
}

} // namespace Throw
