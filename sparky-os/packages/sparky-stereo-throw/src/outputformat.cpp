// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "outputformat.h"
#include "logging.h"
#include <KLocalizedString>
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
    auto *self = static_cast<OutputDevices *>(wl_proxy_get_user_data(static_cast<wl_proxy *>(target)));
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
    auto *self = static_cast<OutputDevices *>(wl_proxy_get_user_data(static_cast<wl_proxy *>(target)));
    if (!std::strcmp(message->name, "output") && args[0].o) {
        self->adopt(reinterpret_cast<wl_proxy *>(args[0].o));
    }
    return 0;
}

int outputDispatcher(const void *, void *target, uint32_t, const wl_message *message, wl_argument *args)
{
    auto *proxy = static_cast<wl_proxy *>(target);
    auto *self = static_cast<OutputDevices *>(wl_proxy_get_user_data(proxy));
    OutputDevices::Output &output = self->m_outputs[proxy];
    if (!std::strcmp(message->name, "name")) {
        output.name = QString::fromUtf8(args[0].s);
        qCDebug(THROW) << "output device" << output.name;
    } else if (!std::strcmp(message->name, "mode")) {
        auto *mode = reinterpret_cast<wl_proxy *>(args[0].o);
        if (mode) {
            wl_proxy_set_user_data(mode, self);
            wl_proxy_add_dispatcher(mode, modeDispatcher, nullptr, self);
            output.modes.insert(mode);
        }
    } else if (!std::strcmp(message->name, "current_mode")) {
        output.currentMode = reinterpret_cast<wl_proxy *>(args[0].o);
    } else if (!std::strcmp(message->name, "stereo_swap_eyes")) {
        output.swapEyes = args[0].u != 0;
    } else if (!std::strcmp(message->name, "done")) {
        qCDebug(THROW) << "output device" << output.name << "done, current mode flags" << self->m_modeFlags.value(output.currentMode) << "swap" << output.swapEyes;
        Q_EMIT self->done(output.name, self->m_modeFlags.value(output.currentMode), output.swapEyes);
    } else if (!std::strcmp(message->name, "removed")) {
        self->outputRemoved(proxy);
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
            setUnreadable(i18nc("@info after a colon: why a screen's 3D format cannot be read; %1 a number of seconds", "the desktop did not list the new screen within %1 seconds", ListWaitMs / 1000));
        }
    });
}

void OutputFormat::start()
{
    connect(&WaylandConnection::instance()->outputs, &OutputDevices::done, this, &OutputFormat::outputDone);
}

void OutputFormat::expectScreen()
{
    if (m_reading != Reading::Waiting) {
        return;
    }
    const auto &outputs = WaylandConnection::instance()->outputs;
    if (!outputs.registryProxy) {
        if (outputs.version) {
            setUnreadable(i18nc("@info after a colon: why a screen's 3D format cannot be read", "the desktop needs an update to report 3D formats"));
        } else {
            setUnreadable(i18nc("@info after a colon: why a screen's 3D format cannot be read", "the desktop does not provide screen information to Throw"));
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

void OutputDevices::bind(wl_registry *registry, quint32 name, quint32 advertised)
{
    version = std::min(advertised, quint32(kde_output_device_registry_v2_interface.version));
    if (registryProxy || version < 21) {
        return;
    }
    registryProxy = static_cast<wl_proxy *>(wl_registry_bind(registry, name, &kde_output_device_registry_v2_interface, version));
    wl_proxy_add_dispatcher(registryProxy, registryDispatcher, nullptr, this);
}

void OutputDevices::adopt(wl_proxy *output)
{
    wl_proxy_add_dispatcher(output, outputDispatcher, nullptr, this);
    m_outputs.insert(output, Output{});
}

void OutputDevices::modeRemoved(wl_proxy *mode)
{
    for (auto &output : m_outputs) {
        if (output.modes.remove(mode)) {
            if (output.currentMode == mode) {
                output.currentMode = nullptr;
            }
            m_modeFlags.remove(mode);
            wl_proxy_destroy(mode);
            return;
        }
    }
}

void OutputDevices::outputRemoved(wl_proxy *proxy)
{
    const auto output = m_outputs.take(proxy);
    for (auto *mode : output.modes) {
        m_modeFlags.remove(mode);
        wl_proxy_destroy(mode);
    }
    kde_output_device_v2_release(reinterpret_cast<kde_output_device_v2 *>(proxy));
}

void OutputDevices::reset()
{
    // Only when disconnecting. registry.stop permits further output(new_id)
    // events until finished, so never discard the proxy between Throws.
    for (auto it = m_outputs.cbegin(); it != m_outputs.cend(); ++it) {
        for (auto *mode : it->modes) {
            wl_proxy_destroy(mode);
        }
        wl_proxy_destroy(it.key());
    }
    m_outputs.clear();
    m_modeFlags.clear();
    if (registryProxy) {
        wl_proxy_destroy(registryProxy);
        registryProxy = nullptr;
    }
    version = 0;
}

void OutputFormat::outputDone(const QString &name, quint32 flags, bool swapEyes)
{
    if (name != QLatin1String("Virtual-") + m_deviceId) {
        return;
    }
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
    if (!first && packing == m_packing && swapEyes == m_swapEyes) {
        return;
    }
    m_listWait.stop();
    m_reading = Reading::Read;
    m_swapEyes = swapEyes;
    qCInfo(THROW) << "the network screen" << name << "is in" << words(packing) << QStringLiteral("(mode flags 0x%1)").arg(flags, 0, 16)
                  << (packing.type != Type::None && swapEyes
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

QString OutputFormat::said(const FramePacking &packing)
{
    using Type = FramePacking::Type;
    // each format is one whole phrase: a language can order and inflect it as it needs. These are the formats outputDone()
    // makes of KWin's; what the mark's syntax has beyond them no screen of KWin's is in
    if (packing.content == FramePacking::Content::LeftFirst) {
        switch (packing.type) {
        case Type::SideBySide:
            return i18nc("@item a screen's 3D format, after a colon", "side by side, left eye first");
        case Type::TopBottom:
            return i18nc("@item a screen's 3D format, after a colon", "top and bottom, left eye first");
        case Type::RowInterleaving:
            return i18nc("@item a screen's 3D format, after a colon", "rows, left eye first");
        case Type::ColumnInterleaving:
            return i18nc("@item a screen's 3D format, after a colon", "columns, left eye first");
        case Type::Checkerboard:
            return i18nc("@item a screen's 3D format, after a colon", "checkerboard, left eye first");
        default:
            break;
        }
    } else if (packing.content == FramePacking::Content::RightFirst) {
        switch (packing.type) {
        case Type::RowInterleaving:
            return i18nc("@item a screen's 3D format, after a colon", "rows, right eye first");
        case Type::ColumnInterleaving:
            return i18nc("@item a screen's 3D format, after a colon", "columns, right eye first");
        case Type::Checkerboard:
            return i18nc("@item a screen's 3D format, after a colon", "checkerboard, right eye first");
        default:
            break;
        }
    }
    return i18nc("@item a screen's 3D format, after a colon", "a 3D format Throw has no name for");
}

} // namespace Throw
