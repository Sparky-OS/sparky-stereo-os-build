// SPDX-License-Identifier: GPL-3.0-or-later
#define _GNU_SOURCE
#include <gio/gio.h>
#include <gio/gunixfdlist.h>
#include <polkit/polkit.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

#define SERVICE "org.sparkylinux.sparkystereo.CoolerControl"
#define PATH_BASE "/org/sparkylinux/sparkystereo/CoolerControl"
#define ACTION "org.sparkylinux.sparkystereo.coolercontrol."
#define SOCKET_PATH "/run/coolercontrol-local/session"
#ifndef IDLE_MS
#define IDLE_MS 60000
#endif
enum { PACKET = 1 + 5 + 95 + 64 };
// Calls in progress at once, and per calling account: an administrator's question can hold a
// call for minutes, so a caller who opens many must not take the helper from everybody else.
enum { MAX_PENDING = 64, MAX_PER_UID = 8 };
enum { TICKET = 1, ELEVATE = 2, CONNECT = 3 };

static const char xml[] =
    "<node><interface name='" SERVICE "'>"
    "<method name='Issue'><arg direction='out' type='h'/></method>"
    "<method name='Connect'><arg direction='out' type='h'/></method>"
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

static gboolean root_peer(int fd) {
    struct ucred peer;
    socklen_t len = sizeof peer;
    return getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &len) == 0 &&
           len == sizeof peer && peer.uid == 0;
}

// The service's one-byte answers. Its socket is root's: a fact read here was said by the
// service itself, never by whatever holds its TCP port.
static const char *answer(unsigned char kind, const unsigned char *p, ssize_t n) {
    if (n == 1 && p[0] == 'H' && kind != CONNECT) return SERVICE ".HttpsOff";
    if (n == 1 && p[0] == 'B' && kind == CONNECT) return SERVICE ".Busy";
    return SERVICE ".Unexpected";
}

// A ticket goes back alone on a new socket pair, never the connection to root. A connection
// goes back itself once the service has bound it to the caller's grant: the service reads one
// request on it and serves HTTP after that, so the caller cannot send it another request.
static const char *issue(const unsigned char request[65], int *out) {
    const struct sockaddr_un address = { .sun_family = AF_UNIX, .sun_path = SOCKET_PATH };
    const struct timeval limit = { .tv_sec = 5 }, none = { 0 };
    unsigned char packet[PACKET + 1] = {0};
    const char *error = SERVICE ".Unexpected";
    ssize_t n;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return error;
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit) ||
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof limit)) goto done;
    if (connect(fd, (const struct sockaddr *)&address, sizeof address)) {
        if (errno == ENOENT || errno == ECONNREFUSED) error = SERVICE ".Stopped";
        goto done;
    }
    if (!root_peer(fd) || send(fd, request, 65, MSG_NOSIGNAL) != 65) goto done;
    if (request[0] == CONNECT) {
        n = recv(fd, packet, 1, MSG_WAITALL);
        if (n == 1 && packet[0] == 'C') {
            if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &none, sizeof none) ||
                setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &none, sizeof none)) goto done;
            *out = fd;
            return NULL;
        }
        error = answer(CONNECT, packet, n);
        goto done;
    }
    n = recv(fd, packet, sizeof packet, MSG_WAITALL);
    if (n != PACKET || !valid(packet, n)) {
        error = answer(request[0], packet, n);
        goto done;
    }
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

typedef struct {
    GDBusMethodInvocation *invocation;
    guint32 uid;
    gboolean counted;
    unsigned char request[65];
    int fd;
} Pending;

static GMainLoop *loop;
static GDBusConnection *bus;
static PolkitAuthority *authority;
static GHashTable *per_uid;
static guint active, idle;
// Leaving: the idle time ran out and the name is being given back. Released: the bus has
// answered, so every call routed to the name came before that answer and has been received.
static gboolean leaving, released;

static void released_name(GObject *source, GAsyncResult *result, gpointer unused) {
    (void)unused;
    g_autoptr(GVariant) reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    released = TRUE;
    if (active == 0) g_main_loop_quit(loop);
}

// Never quit while a call may be on its way: give the name back first, finish what came
// before the bus's answer, and only then leave. A later caller starts a new helper.
static gboolean stop_idle(gpointer unused) {
    (void)unused;
    idle = 0;
    leaving = TRUE;
    g_dbus_connection_call(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "ReleaseName", g_variant_new("(s)", SERVICE), G_VARIANT_TYPE("(u)"),
        G_DBUS_CALL_FLAGS_NONE, 3000, NULL, released_name, NULL);
    return G_SOURCE_REMOVE;
}

static void schedule_exit(void) {
    idle = g_timeout_add(IDLE_MS, stop_idle, NULL);
}

static void finish(Pending *p, const char *error) {
    if (error) {
        g_dbus_method_invocation_return_dbus_error(p->invocation, error, "Local sign-in failed");
    } else {
        g_autoptr(GUnixFDList) fds = g_unix_fd_list_new_from_array(&p->fd, 1);
        g_dbus_method_invocation_return_value_with_unix_fd_list(
            p->invocation, g_variant_new("(h)", 0), fds);
    }
    if (p->counted) {
        guint n = GPOINTER_TO_UINT(g_hash_table_lookup(per_uid, GUINT_TO_POINTER(p->uid)));
        if (n > 1) g_hash_table_insert(per_uid, GUINT_TO_POINTER(p->uid), GUINT_TO_POINTER(n - 1));
        else g_hash_table_remove(per_uid, GUINT_TO_POINTER(p->uid));
    }
    g_free(p);
    if (--active == 0) {
        if (released) g_main_loop_quit(loop);
        else if (!leaving) schedule_exit();
    }
}

// The socket has bounded I/O waits. Keep those off the bus dispatch thread too.
static void exchange(GTask *task, gpointer source, gpointer data, GCancellable *cancel) {
    (void)source;
    (void)cancel;
    Pending *p = data;
    g_task_return_pointer(task, (gpointer)issue(p->request, &p->fd), NULL);
}

static void exchanged(GObject *source, GAsyncResult *result, gpointer data) {
    (void)source;
    finish(data, g_task_propagate_pointer(G_TASK(result), NULL));
}

static void lookup(Pending *p);

static void authorized(GObject *source, GAsyncResult *result, gpointer data) {
    g_autoptr(PolkitAuthorizationResult) answer =
        polkit_authority_check_authorization_finish(POLKIT_AUTHORITY(source), result, NULL);
    if (!answer || !polkit_authorization_result_get_is_authorized(answer))
        finish(data, SERVICE ".Denied");
    else
        lookup(data);
}

static void owner(GObject *source, GAsyncResult *result, gpointer data) {
    Pending *p = data;
    const char *sender = g_dbus_method_invocation_get_sender(p->invocation);
    g_autoptr(GVariant) reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    guint32 uid = G_MAXUINT32;
    if (reply) g_variant_get(reply, "(u)", &uid);
    if (uid == G_MAXUINT32) {
        finish(p, SERVICE ".Denied");
        return;
    }
    if (p->uid == G_MAXUINT32) {
        p->uid = uid;
        guint n = GPOINTER_TO_UINT(g_hash_table_lookup(per_uid, GUINT_TO_POINTER(uid)));
        if (n >= MAX_PER_UID) {
            finish(p, SERVICE ".Busy");
            return;
        }
        g_hash_table_insert(per_uid, GUINT_TO_POINTER(uid), GUINT_TO_POINTER(n + 1));
        p->counted = TRUE;
        g_autoptr(PolkitSubject) subject = polkit_system_bus_name_new(sender);
        polkit_authority_check_authorization(authority, subject,
            p->request[0] == ELEVATE ? ACTION "administer" : ACTION "sign-in", NULL,
            POLKIT_CHECK_AUTHORIZATION_FLAGS_ALLOW_USER_INTERACTION, NULL, authorized, p);
        return;
    }
    int n = g_snprintf((char *)p->request + 1, 64, "%u/%s", uid, sender);
    if (uid != p->uid || n < 1 || n >= 64) {
        finish(p, SERVICE ".Denied");
        return;
    }
    g_autoptr(GTask) task = g_task_new(NULL, NULL, exchanged, p);
    g_task_set_task_data(task, p, NULL);
    g_task_run_in_thread(task, exchange);
}

static void lookup(Pending *p) {
    g_dbus_connection_call(g_dbus_method_invocation_get_connection(p->invocation),
        "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "GetConnectionUnixUser", g_variant_new("(s)", g_dbus_method_invocation_get_sender(p->invocation)),
        G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, 3000, NULL, owner, p);
}

static gboolean unique(const char *sender) {
    return sender && g_dbus_is_unique_name(sender);
}

static void call(GDBusConnection *connection, const char *sender, const char *path,
                 const char *interface, const char *method, GVariant *args,
                 GDBusMethodInvocation *invocation, gpointer data) {
    (void)connection;
    (void)data;
    if (active++ == 0 && idle) {
        g_source_remove(idle);
        idle = 0;
    }
    Pending *p = g_new0(Pending, 1);
    // GDBus transfers ownership to this handler. The eventual reply consumes it.
    p->invocation = invocation;
    p->uid = G_MAXUINT32;
    if (!strcmp(method, "Issue") && !strcmp(path, PATH_BASE)) p->request[0] = TICKET;
    else if (!strcmp(method, "Issue") && !strcmp(path, PATH_BASE "/Admin")) p->request[0] = ELEVATE;
    else if (!strcmp(method, "Connect") && !strcmp(path, PATH_BASE)) p->request[0] = CONNECT;
    if (!unique(sender) || !p->request[0] || strcmp(interface, SERVICE) ||
        !g_variant_is_of_type(args, G_VARIANT_TYPE_UNIT)) {
        finish(p, SERVICE ".Denied");
        return;
    }
    if (active > MAX_PENDING) {
        finish(p, SERVICE ".Busy");
        return;
    }
    lookup(p);
}

#ifndef TEST_HELPER
int main(int argc, char **argv) {
    (void)argv;
    if (argc != 1 || geteuid() != 0) return 1;
    bus = g_bus_get_sync(G_BUS_TYPE_SYSTEM, NULL, NULL);
    g_autoptr(GDBusNodeInfo) info = g_dbus_node_info_new_for_xml(xml, NULL);
    const GDBusInterfaceVTable vtable = { .method_call = call };
    authority = polkit_authority_get_sync(NULL, NULL);
    per_uid = g_hash_table_new(g_direct_hash, g_direct_equal);
    if (!bus || !info || !authority) return 1;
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
    loop = g_main_loop_new(NULL, FALSE);
    schedule_exit();
    g_main_loop_run(loop);
    // A reply is queued on the connection's worker: send it before the process ends.
    g_dbus_connection_flush_sync(bus, NULL, NULL);
    g_main_loop_unref(loop);
    g_object_unref(authority);
    g_object_unref(bus);
    return 0;
}
#endif
