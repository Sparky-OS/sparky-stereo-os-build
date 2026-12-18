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
    } else if (!std::strcmp(message->name, "removed")) {
        self->modeRemoved(static_cast<wl_proxy *>(target));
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
            self->m_modes.insert(mode);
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

namespace
{
// how long the network screen may take to be listed by KWin's output devices once KWin made it (mine: KWin lists a new
// output in the same dispatch that makes it; 5 s covers a busy compositor)
constexpr int ListWaitMs = 5000;
} // namespace

OutputFormat::OutputFormat(const QString &deviceId, QObject *parent)
    : QObject(parent)
    , m_deviceId(deviceId)
{
    m_listWait.setSingleShot(true);
    m_listWait.setInterval(ListWaitMs);
    connect(&m_listWait, &QTimer::timeout, this, [this] {
        if (m_reading == Reading::Waiting) {
            setUnreadable(QStringLiteral("KWin did not list the network screen Virtual-%1 among its output devices within %2 seconds")
                              .arg(m_deviceId)
                              .arg(ListWaitMs / 1000));
        }
    });
}

OutputFormat::~OutputFormat()
{
    // a mode has no release request in kde-output-device-v2 (plasma-wayland-protocols 1.21.0: the mode interface has
    // events only): its proxy is destroyed on this side, and libwayland drops what KWin still sends to it
    for (wl_proxy *mode : std::as_const(m_modes)) {
        kde_output_device_mode_v2_destroy(reinterpret_cast<kde_output_device_mode_v2 *>(mode));
    }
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

void OutputFormat::expectScreen()
{
    if (m_reading != Reading::Waiting) {
        return;
    }
    // the screen's creation went through a roundtrip with KWin (WaylandConnection::ensure), so every global is known now
    if (!m_registry) {
        if (m_registryVersion) {
            setUnreadable(QStringLiteral("KWin's output device registry is version %1; the 3D format needs version 21 or later").arg(m_registryVersion));
        } else {
            setUnreadable(QStringLiteral("KWin does not offer its output device registry (kde_output_device_registry_v2) to this program"));
        }
        return;
    }
    m_listWait.start();
}

void OutputFormat::setUnreadable(const QString &reason)
{
    m_listWait.stop();
    m_reading = Reading::Unreadable;
    m_reason = reason;
    qCWarning(THROW) << "the 3D format of the network screen cannot be read:" << reason;
    Q_EMIT unreadable(reason);
}

void OutputFormat::bind(quint32 name, quint32 version)
{
    auto *registry = WaylandConnection::instance()->registry();
    const quint32 v = qMin<quint32>(version, quint32(kde_output_device_registry_v2_interface.version));
    m_registryVersion = qMax(m_registryVersion, version);
    if (!registry || m_registry || v < 21) {
        // below version 21 binding the registry is a protocol error (unsupported_version); expectScreen() says it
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

void OutputFormat::modeRemoved(wl_proxy *mode)
{
    if (m_modes.remove(mode)) {
        m_modeFlags.remove(mode);
        kde_output_device_mode_v2_destroy(reinterpret_cast<kde_output_device_mode_v2 *>(mode));
    }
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
    using Type = FramePacking::Type;
    using Content = FramePacking::Content;
    FramePacking packing; // 2D and anaglyph: no packing
    auto order = [flags](quint32 rightFirstFlag) {
        // the mode's own eye order; KWin offers no right-first twin on a network screen today (s66-0002), but a mode that
        // says so is marked so
        return (flags & rightFirstFlag) ? Content::RightFirst : Content::LeftFirst;
    };
    // H.264 V16 Table D-9 (p.387) and D.2.26 (p.388): the type of each KWin format, the quincunx flag that type requires
    if (flags & (SideBySideHalf | SideBySideFull)) {
        packing = {Type::SideBySide, false, Content::LeftFirst};
    } else if (flags & TopAndBottom) {
        packing = {Type::TopBottom, false, Content::LeftFirst};
    } else if (flags & (RowsLeftFirst | RowsRightFirst)) {
        packing = {Type::RowInterleaving, false, order(RowsRightFirst)};
    } else if (flags & (ColumnsLeftFirst | ColumnsRightFirst)) {
        packing = {Type::ColumnInterleaving, false, order(ColumnsRightFirst)};
    } else if (flags & (CheckerboardLeftFirst | CheckerboardRightFirst)) {
        packing = {Type::Checkerboard, true, order(CheckerboardRightFirst)}; // type 0: quincunx_sampling_flag shall be 1
    }
    const bool first = m_reading != Reading::Read;
    if (!first && packing == m_packing && output.swapEyes == m_swapEyes) {
        return;
    }
    m_listWait.stop();
    m_reading = Reading::Read;
    m_swapEyes = output.swapEyes;
    qCInfo(THROW) << "the network screen" << output.name << "is in" << words(packing) << QStringLiteral("(mode flags 0x%1)").arg(flags, 0, 16)
                  << (packing.type != Type::None && output.swapEyes
                          ? "and the output swaps the eyes: KWin draws the right eye's picture in frame 0, the mark keeps the mode's order"
                          : "");
    if (first || packing != m_packing) {
        m_packing = packing;
        Q_EMIT changed(packing);
    }
}

QString OutputFormat::words(const FramePacking &packing)
{
    using Type = FramePacking::Type;
    QString w;
    switch (packing.type) {
    case Type::None:
        return QStringLiteral("2D (no frame packing)");
    case Type::Checkerboard:
        w = QStringLiteral("checkerboard");
        break;
    case Type::ColumnInterleaving:
        w = QStringLiteral("columns");
        break;
    case Type::RowInterleaving:
        w = QStringLiteral("rows");
        break;
    case Type::SideBySide:
        w = QStringLiteral("side by side");
        break;
    case Type::TopBottom:
        w = QStringLiteral("top and bottom");
        break;
    case Type::FrameAlternation:
        w = QStringLiteral("frame alternation");
        break;
    case Type::TwoD:
        return QStringLiteral("2D (marked as 2D)");
    case Type::Tiled:
        w = QStringLiteral("tiled");
        break;
    }
    if (packing.quincunx && packing.type != Type::Checkerboard) {
        w += QStringLiteral(" (quincunx)");
    }
    switch (packing.content) {
    case FramePacking::Content::LeftFirst:
        return w + QStringLiteral(", left eye first");
    case FramePacking::Content::RightFirst:
        return w + QStringLiteral(", right eye first");
    case FramePacking::Content::Unspecified:
        break;
    }
    return w + QStringLiteral(", eyes not said");
}

} // namespace Throw
