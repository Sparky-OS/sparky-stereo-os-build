// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "networkscreen.h"
#include "logging.h"

#include "zkde-screencast-unstable-v1-client-protocol.h"

#include <KLocalizedString>

#include <cerrno>
#include <cstring>
#include <wayland-client.h>

namespace Throw
{

namespace
{
void global(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
    auto connection = static_cast<WaylandConnection *>(data);
    if (!std::strcmp(interface, zkde_screencast_unstable_v1_interface.name) && version >= 7) {
        connection->m_screencast = static_cast<zkde_screencast_unstable_v1 *>(wl_registry_bind(registry, name, &zkde_screencast_unstable_v1_interface, 7));
    } else if (!std::strcmp(interface, "kde_output_device_registry_v2")) {
        // KWin announces its output devices through this registry's output event (kde-output-device-v2 version 21 and
        // later), not as globals of their own
        connection->outputs.bind(registry, name, version);
    }
}
void globalRemove(void *, wl_registry *, uint32_t)
{
}
const wl_registry_listener registryListener{global, globalRemove};
const wl_callback_listener syncListener{[](void *data, wl_callback *, uint32_t) {
    static_cast<WaylandConnection *>(data)->globalsReady();
}};
constexpr int ScreenWaitMs = 5000;

void streamClosed(void *data, zkde_screencast_stream_unstable_v1 *)
{
    static_cast<NetworkScreen *>(data)->onClosed();
}
void streamCreated(void *data, zkde_screencast_stream_unstable_v1 *, uint32_t node)
{
    static_cast<NetworkScreen *>(data)->onCreated(node);
}
void streamFailed(void *data, zkde_screencast_stream_unstable_v1 *, const char *error)
{
    static_cast<NetworkScreen *>(data)->onFailed(QString::fromUtf8(error));
}
void streamSerial(void *data, zkde_screencast_stream_unstable_v1 *, uint32_t high, uint32_t low)
{
    static_cast<NetworkScreen *>(data)->onSerial(quint64(high) << 32 | low);
}
const zkde_screencast_stream_unstable_v1_listener streamListener{streamClosed, streamCreated, streamFailed, streamSerial};
} // namespace

WaylandConnection *WaylandConnection::instance()
{
    static WaylandConnection connection;
    return &connection;
}

WaylandConnection::~WaylandConnection()
{
    reset();
}

bool WaylandConnection::ensure()
{
    if (m_display) {
        return true;
    }
    m_display = wl_display_connect(nullptr);
    if (!m_display) {
        return false;
    }
    const int fd = wl_display_get_fd(m_display);
    m_notifier = std::make_unique<QSocketNotifier>(fd, QSocketNotifier::Read);
    m_writable = std::make_unique<QSocketNotifier>(fd, QSocketNotifier::Write);
    m_writable->setEnabled(false);
    connect(m_writable.get(), &QSocketNotifier::activated, this, &WaylandConnection::flush);
    connect(m_notifier.get(), &QSocketNotifier::activated, this, [this] {
        if (wl_display_dispatch(m_display) < 0) {
            qCWarning(THROW) << "the Wayland connection ended";
            reset();
        } else {
            flush();
        }
    });
    m_registry = wl_display_get_registry(m_display);
    wl_registry_add_listener(m_registry, &registryListener, this);
    // Do not block the event loop in a roundtrip. The screen deadline
    // includes the initial enumeration of globals.
    m_sync = wl_display_sync(m_display);
    wl_callback_add_listener(m_sync, &syncListener, this);
    flush();
    return true;
}

void WaylandConnection::globalsReady()
{
    wl_callback_destroy(m_sync);
    m_sync = nullptr;
    Q_EMIT ready();
}

void WaylandConnection::reset()
{
    if (!m_display) {
        return;
    }
    for (auto *notifier : {m_notifier.release(), m_writable.release()}) {
        notifier->setEnabled(false);
        notifier->deleteLater();
    }
    // Drop each stream proxy before its display. No requests on a dead socket.
    Q_EMIT lost();
    outputs.reset();
    if (m_sync) {
        wl_callback_destroy(m_sync);
        m_sync = nullptr;
    }
    if (m_screencast) {
        wl_proxy_destroy(reinterpret_cast<wl_proxy *>(m_screencast));
        m_screencast = nullptr;
    }
    wl_registry_destroy(m_registry);
    m_registry = nullptr;
    wl_display_disconnect(m_display);
    m_display = nullptr;
}

void WaylandConnection::flush()
{
    if (!m_display) {
        return;
    }
    const int result = wl_display_flush(m_display);
    m_writable->setEnabled(result < 0 && errno == EAGAIN);
    if (result < 0 && errno != EAGAIN) {
        // A listener may have flushed from inside dispatch. Disconnect
        // only after dispatch returns, and only for this connection.
        auto *notifier = m_notifier.get();
        QTimer::singleShot(0, notifier, [this, notifier] {
            if (m_notifier.get() == notifier) {
                qCWarning(THROW) << "the Wayland connection ended while writing";
                reset();
            }
        });
    }
}

NetworkScreen::NetworkScreen(QObject *parent)
    : QObject(parent)
{
    m_wait.setSingleShot(true);
    m_wait.setTimerType(Qt::PreciseTimer);
    connect(&m_wait, &QTimer::timeout, this, [this] {
        close();
        Q_EMIT timedOut(ScreenWaitMs / 1000);
    });
    connect(WaylandConnection::instance(), &WaylandConnection::lost, this, [this] {
        if (!m_stream && !m_wait.isActive()) {
            return;
        }
        m_wait.stop();
        disconnect(m_pending);
        if (m_stream) {
            zkde_screencast_stream_unstable_v1_destroy(m_stream);
            m_stream = nullptr;
        }
        Q_EMIT connectionLost();
    });
}

NetworkScreen::~NetworkScreen()
{
    close();
}

void NetworkScreen::request(const QString &name, const QString &description, const QSize &size, int refreshMilliHz)
{
    auto connection = WaylandConnection::instance();
    if (!connection->ensure()) {
        // The default socket was tried too. A daemon started without a
        // display address cannot acquire a new environment on a retry.
        if (qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY") && qEnvironmentVariableIsEmpty("WAYLAND_SOCKET")) {
            Q_EMIT failed(i18nc("@info whole sentences after 'The Throw to (a device) could not start.'", "Throw could not connect to a Wayland display. Sign in to Plasma (Wayland) and try again."));
        } else {
            Q_EMIT failed(i18nc("@info whole sentences after 'The Throw to (a device) could not start.'", "Throw could not connect to the desktop. Try again."));
        }
        return;
    }
    m_wait.start(ScreenWaitMs);
    auto submit = [this, connection, name, description, size, refreshMilliHz] {
        if (!connection->m_screencast) {
            m_wait.stop();
            Q_EMIT failed(i18nc("@info whole sentences after 'The Throw to (a device) could not start.'", "The desktop does not allow Throw to create a network screen. Check for system updates."));
            return;
        }
        // scale 1, no millimetres, not a headset (no split eyes), the pointer drawn into the stream
        m_stream = zkde_screencast_unstable_v1_stream_virtual_output_with_properties(connection->m_screencast, name.toUtf8().constData(),
            description.toUtf8().constData(), size.width(), size.height(), uint32_t(refreshMilliHz), wl_fixed_from_int(1), 0, 0, 0,
            ZKDE_SCREENCAST_UNSTABLE_V1_POINTER_EMBEDDED);
        zkde_screencast_stream_unstable_v1_add_listener(m_stream, &streamListener, this);
        connection->flush();
        qCInfo(THROW) << "asked KWin for the network screen" << name << size << refreshMilliHz << "mHz";
    };
    if (!connection->listingGlobals()) {
        submit();
    } else {
        m_pending = connect(connection, &WaylandConnection::ready, this, submit, Qt::SingleShotConnection);
    }
}

void NetworkScreen::close()
{
    m_wait.stop();
    disconnect(m_pending);
    if (m_stream) {
        zkde_screencast_stream_unstable_v1_close(m_stream);
        m_stream = nullptr;
        WaylandConnection::instance()->flush();
    }
}

void NetworkScreen::onCreated(quint32 node)
{
    m_wait.stop();
    qCInfo(THROW) << "network screen created, node" << node << "serial" << m_serial;
    Q_EMIT created(m_serial, node);
}

void NetworkScreen::onFailed(const QString &error)
{
    m_wait.stop();
    qCWarning(THROW) << "KWin refused the network screen:" << error;
    close();
    Q_EMIT failed(i18nc("@info whole sentences after 'The Throw to (a device) could not start.'", "The desktop refused the network screen."));
}

void NetworkScreen::onClosed()
{
    m_wait.stop();
    qCInfo(THROW) << "KWin closed the network screen's stream";
    close();
    Q_EMIT closed();
}

void NetworkScreen::onSerial(quint64 serial)
{
    m_serial = serial;
}

} // namespace Throw
