// SPDX-License-Identifier: GPL-3.0-or-later
#define _GNU_SOURCE
#include <gio/gio.h>
#include <polkit/polkit.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

#define SERVICE "org.sparkyos.CoolerControl"
#define PATH_BASE "/org/sparkyos/CoolerControl"
#define ACTION "org.sparkyos.coolercontrol."
#define SOCKET_PATH "/run/coolercontrol-local/session"
enum { PACKET = 1 + 5 + 95 + 64 };

static const char xml[] =
    "<node><interface name='" SERVICE "'>"
    "<method name='Issue'><arg direction='out' type='h'/></method>"
    "</interface></node>";

static gboolean valid(const unsigned char *p, size_t n) {
    if (n != PACKET || (p[0] != '0' && p[0] != '1')) return FALSE;
    unsigned port = 0;
    for (size_t i = 1; i <= 5; i++) {
        if (!g_ascii_isdigit(p[i])) return FALSE;
        port = port * 10 + (p[i] - '0');
    }
    if (!port || port > 65535) return FALSE;
    for (size_t i = 6; i < n; i++) {
        if (i < 101 && (i - 6) % 3 == 2) {
            if (p[i] != ':') return FALSE;
        } else if (!g_ascii_isxdigit(p[i])) return FALSE;
    }
    return TRUE;
}

static gboolean owner(GDBusConnection *bus, const char *sender, guint32 *uid) {
    if (!sender || !g_dbus_is_unique_name(sender)) return FALSE;
    g_autoptr(GVariant) result = g_dbus_connection_call_sync(
        bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "GetConnectionUnixUser", g_variant_new("(s)", sender), G_VARIANT_TYPE("(u)"),
        G_DBUS_CALL_FLAGS_NONE, 3000, NULL, NULL);
    if (!result) return FALSE;
    g_variant_get(result, "(u)", uid);
    return *uid != G_MAXUINT32;
}

static gboolean authorized(const char *sender, const char *action) {
    g_autoptr(PolkitAuthority) authority = polkit_authority_get_sync(NULL, NULL);
    if (!authority) return FALSE;
    g_autoptr(PolkitSubject) subject = polkit_system_bus_name_new(sender);
    g_autoptr(PolkitAuthorizationResult) result = polkit_authority_check_authorization_sync(
        authority, subject, action, NULL, POLKIT_CHECK_AUTHORIZATION_FLAGS_ALLOW_USER_INTERACTION,
        NULL, NULL);
    return result && polkit_authorization_result_get_is_authorized(result);
}

static gboolean root_peer(int fd) {
    struct ucred peer;
    socklen_t len = sizeof peer;
    return getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &len) == 0 &&
           len == sizeof peer && peer.uid == 0;
}

// Return a single packet on a new socket pair. Never transfer the connection to root.
static const char *issue(const unsigned char request[65], int *out) {
    const struct sockaddr_un address = { .sun_family = AF_UNIX, .sun_path = SOCKET_PATH };
    const struct timeval limit = { .tv_sec = 5 };
    unsigned char packet[PACKET + 1] = {0};
    const char *error = SERVICE ".Unexpected";
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return error;
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit) ||
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof limit)) goto done;
    if (connect(fd, (const struct sockaddr *)&address, sizeof address)) {
        if (errno == ENOENT || errno == ECONNREFUSED) error = SERVICE ".Stopped";
        goto done;
    }
    if (!root_peer(fd) || send(fd, request, 65, MSG_NOSIGNAL) != 65) goto done;
    ssize_t n = recv(fd, packet, sizeof packet, MSG_WAITALL);
    if (n != PACKET || !valid(packet, n)) goto done;
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, pair)) goto done;
    if (send(pair[0], packet, PACKET, MSG_NOSIGNAL) == PACKET) {
        *out = pair[1];
        error = NULL;
    } else close(pair[1]);
    close(pair[0]);
done:
    explicit_bzero(packet, sizeof packet);
    close(fd);
    return error;
}

static void call(GDBusConnection *bus, const char *sender, const char *path,
                 const char *interface, const char *method, GVariant *args,
                 GDBusMethodInvocation *invocation, gpointer data) {
    (void)data;
    guint32 uid, checked;
    unsigned char request[65] = {0};
    const char *error = SERVICE ".Denied";
    int fd = -1;
    g_autoptr(GUnixFDList) fds = NULL;
    if (strcmp(interface, SERVICE) || strcmp(method, "Issue") ||
        !g_variant_is_of_type(args, G_VARIANT_TYPE_UNIT)) goto refused;
    if (!strcmp(path, PATH_BASE)) request[0] = 1;
    else if (!strcmp(path, PATH_BASE "/Admin")) request[0] = 2;
    else goto refused;
    if (!owner(bus, sender, &uid) ||
        !authorized(sender, request[0] == 1 ? ACTION "sign-in" : ACTION "administer") ||
        !owner(bus, sender, &checked) || checked != uid) goto refused;
    int n = g_snprintf((char *)request + 1, 64, "%u/%s", uid, sender);
    if (n < 1 || n >= 64) goto refused;
    error = issue(request, &fd);
    if (error) goto refused;
    fds = g_unix_fd_list_new_from_array(&fd, 1);
    g_dbus_method_invocation_return_value_with_unix_fd_list(
        invocation, g_variant_new("(h)", 0), fds);
    return;
refused:
    g_dbus_method_invocation_return_dbus_error(invocation, error, "Local sign-in failed");
}

#ifndef TEST_HELPER
int main(int argc, char **argv) {
    (void)argv;
    if (argc != 1 || geteuid() != 0) return 1;
    g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SYSTEM, NULL, NULL);
    g_autoptr(GDBusNodeInfo) info = g_dbus_node_info_new_for_xml(xml, NULL);
    const GDBusInterfaceVTable vtable = { .method_call = call };
    if (!bus || !info) return 1;
    if (!g_dbus_connection_register_object(bus, PATH_BASE, info->interfaces[0], &vtable, NULL, NULL, NULL) ||
        !g_dbus_connection_register_object(bus, PATH_BASE "/Admin", info->interfaces[0], &vtable, NULL, NULL, NULL)) return 1;
    g_autoptr(GVariant) name = g_dbus_connection_call_sync(
        bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "RequestName", g_variant_new("(su)", SERVICE, 4u), G_VARIANT_TYPE("(u)"),
        G_DBUS_CALL_FLAGS_NONE, 3000, NULL, NULL);
    guint32 code = 0;
    if (!name) return 1;
    g_variant_get(name, "(u)", &code);
    if (code != 1) return 1;
    g_main_loop_run(g_main_loop_new(NULL, FALSE));
    return 0;
}
#endif
