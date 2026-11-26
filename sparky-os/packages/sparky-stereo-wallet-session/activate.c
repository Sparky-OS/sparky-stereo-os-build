// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <systemd/sd-bus.h>
#include <systemd/sd-login.h>
#include <unistd.h>

#define PACKAGE "sparky-stereo-wallet-session"
#define SELECTOR "/usr/libexec/" PACKAGE "/wallet-session"
#define PROBLEMS "/usr/bin/sparky-stereo-problems"

enum login_kind { LOGIN_UNKNOWN = -1, LOGIN_NONE, LOGIN_TEXT, LOGIN_AUTOMATIC, LOGIN_GRAPHICAL };

static int problem(const char *reason, const char *message)
{
    fprintf(stderr, "Sparky Wallet activate failed: %s\n", reason);
    pid_t pid = fork();
    if (pid == 0) {
        execl(PROBLEMS, PROBLEMS, "keep", "--person", "--quiet", "--severity", "degraded",
              PACKAGE, "activation", message, (char *)NULL);
        _exit(127);
    }
    int result = -1, status;
    if (pid > 0) {
        do { result = waitpid(pid, &status, 0); } while (result < 0 && errno == EINTR);
    }
    if (result < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
        fputs("Sparky Wallet could not save the problem record.\n", stderr);
    return 1;
}

static enum login_kind session_kind(const char *session)
{
    char *class = NULL, *type = NULL, *service = NULL;
    enum login_kind result = LOGIN_UNKNOWN;
    int status = sd_session_get_class(session, &class);
    if (status < 0) {
        // The session may have closed since the UID's list was read.
        if (status == -ENXIO || status == -ENODATA)
            return LOGIN_NONE;
        return LOGIN_UNKNOWN;
    }
    if (strcmp(class, "user") && strcmp(class, "user-early") &&
        strcmp(class, "user-light") && strcmp(class, "user-early-light")) {
        result = LOGIN_NONE;
        goto done;
    }
    status = sd_session_get_type(session, &type);
    if (status == -ENXIO) {
        result = LOGIN_NONE;
        goto done;
    }
    if (status < 0)
        goto done;
    if (strcmp(type, "wayland") && strcmp(type, "x11")) {
        result = LOGIN_TEXT;
        goto done;
    }
    status = sd_session_get_service(session, &service);
    if (status == -ENXIO) {
        result = LOGIN_NONE;
    } else if (status == -ENODATA || (status >= 0 &&
               (!*service || !strcmp(service, "login") || !strcmp(service, "sshd")))) {
        // Starting Plasma from a console leaves the original PAM service intact.
        result = LOGIN_TEXT;
    } else if (status >= 0) {
        const size_t length = strlen(service);
        const char suffix[] = "-autologin";
        result = length >= sizeof(suffix) - 1 &&
                 !strcmp(service + length - (sizeof(suffix) - 1), suffix)
                 ? LOGIN_AUTOMATIC : LOGIN_GRAPHICAL;
    }
done:
    free(service);
    free(type);
    free(class);
    return result;
}

static enum login_kind login_kind(void)
{
    char **sessions = NULL;
    // Include inactive logins, but exclude sessions that are already closing.
    int count = sd_uid_get_sessions(getuid(), 0, &sessions);
    if (count < 0)
        return count == -ENXIO || count == -ENODATA ? LOGIN_NONE : LOGIN_UNKNOWN;
    enum login_kind kind = LOGIN_NONE;
    bool unreadable = false;
    for (int i = 0; i < count; i++) {
        enum login_kind candidate = session_kind(sessions[i]);
        if (candidate == LOGIN_UNKNOWN)
            unreadable = true;
        else if (candidate > kind)
            kind = candidate;
        free(sessions[i]);
    }
    free(sessions);
    return unreadable && kind != LOGIN_GRAPHICAL ? LOGIN_UNKNOWN : kind;
}

static int service_owned(void)
{
    sd_bus *bus = NULL;
    sd_bus_message *reply = NULL;
    int owned = 0;
    int result = sd_bus_open_user(&bus);
    if (result >= 0)
        result = sd_bus_set_method_call_timeout(bus, 400000);
    if (result >= 0)
        result = sd_bus_call_method(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
                                    "org.freedesktop.DBus", "NameHasOwner", NULL, &reply,
                                    "s", "org.freedesktop.secrets");
    if (result >= 0)
        result = sd_bus_message_read(reply, "b", &owned);
    sd_bus_message_unref(reply);
    sd_bus_unref(bus);
    return result < 0 ? result : owned;
}

static int start_gnome(const char *reason)
{
    const char *home = getenv("HOME");
    if (!home || !*home) {
        struct passwd *account = getpwuid(getuid());
        if (account)
            home = account->pw_dir;
    }
    char *preference = NULL;
    // A new GNOME Keyring write must rearm the next graphical carry.
    if (home && asprintf(&preference, "%s/.local/state/%s/prefer-wallet", home, PACKAGE) >= 0) {
        if (unlink(preference) < 0 && errno != ENOENT)
            fprintf(stderr, "Sparky Wallet could not rearm the carry: %s\n", strerror(errno));
        free(preference);
    }
    fprintf(stderr, "Sparky Wallet selected GNOME Keyring: %s.\n", reason);
    execl("/usr/bin/gnome-keyring-daemon", "gnome-keyring-daemon", "--start", "--foreground",
          "--components=secrets", (char *)NULL);
    return problem("could-not-start-gnome-keyring", "LOCAL6");
}

int main(int argc, char **argv)
{
    if (argc == 3 && !strcmp(argv[1], "--gnome"))
        return start_gnome(argv[2]);
    enum login_kind kind = login_kind();
    if (argc == 2 && !strcmp(argv[1], "--automatic"))
        return kind == LOGIN_AUTOMATIC ? 0 : 1;
    if (argc != 1)
        return 2;

    int owned = service_owned();
    if (owned > 0)
        return 0;
    if (owned < 0 || kind == LOGIN_UNKNOWN)
        return problem("session-capabilities-unavailable", "LOCAL6");
    if (kind == LOGIN_NONE)
        return problem("no-login-session", "LOCAL7");
    if (kind == LOGIN_TEXT)
        return start_gnome("the-login-cannot-unlock-kde-wallet");
    execl(SELECTOR, SELECTOR, "activate", (char *)NULL);
    return problem("could-not-start-wallet-selector", "LOCAL6");
}
