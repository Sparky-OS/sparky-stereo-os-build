#define _GNU_SOURCE
#include <errno.h>
#include <grp.h>
#include <limits.h>
#include <pwd.h>
#include <sched.h>
#include <security/pam_modules.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

#define PREFLIGHT "/usr/libexec/sparky-stereo-wallet-session/preflight"

static int write_token(int fd, const char *token)
{
    for (size_t left = strlen(token); left > 0;) {
        ssize_t n = write(fd, token, left);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            return -1;
        token += n;
        left -= (size_t)n;
    }
    return 0;
}

static int protect_legacy_keyrings(const struct passwd *user, const char *data_home)
{
    char path[PATH_MAX];
    int n = data_home ? snprintf(path, sizeof(path), "%s/keyrings", data_home)
                      : snprintf(path, sizeof(path), "%s/.local/share/keyrings", user->pw_dir);
    if (n < 0 || (size_t)n >= sizeof(path))
        return -1;

    struct stat info;
    if (lstat(path, &info) == -1) {
        if (errno != ENOENT)
            return -1;
        n = snprintf(path, sizeof(path), "%s/.gnome2/keyrings", user->pw_dir);
        if (n < 0 || (size_t)n >= sizeof(path))
            return -1;
        if (lstat(path, &info) == -1)
            return errno == ENOENT ? 0 : -1;
    }
    if (!S_ISDIR(info.st_mode) || info.st_uid != user->pw_uid)
        return -1;

    if (unshare(CLONE_NEWNS) == -1 || mount(NULL, "/", NULL, MS_REC | MS_PRIVATE, NULL) == -1 ||
        mount(path, path, NULL, MS_BIND, NULL) == -1 ||
        mount(NULL, path, NULL, MS_REMOUNT | MS_BIND | MS_RDONLY | MS_NOSUID | MS_NODEV | MS_NOEXEC, NULL) == -1)
        return -1;
    return 0;
}

static void run_preflight(pam_handle_t *handle, int input, const struct passwd *user, char *runtime, char *wallet_socket)
{
    if (dup2(input, STDIN_FILENO) == -1 || close_range(3, UINT_MAX, 0) == -1)
        _exit(126);
    const char *data = pam_getenv(handle, "XDG_DATA_HOME");
    if (data && data[0] != '/')
        data = NULL;
    if (protect_legacy_keyrings(user, data) == -1)
        _exit(126);
    if (initgroups(user->pw_name, user->pw_gid) == -1 ||
        setresgid(user->pw_gid, user->pw_gid, user->pw_gid) == -1 ||
        setresuid(user->pw_uid, user->pw_uid, user->pw_uid) == -1)
        _exit(126);
    if (chdir(user->pw_dir) == -1 || clearenv() == -1 ||
        setenv("HOME", user->pw_dir, 1) == -1 || setenv("USER", user->pw_name, 1) == -1 ||
        setenv("PATH", "/usr/bin:/bin", 1) == -1 || setenv("XDG_RUNTIME_DIR", runtime, 1) == -1 ||
        setenv("PAM_KWALLET5_LOGIN", wallet_socket, 1) == -1)
        _exit(126);
    const char *config = pam_getenv(handle, "XDG_CONFIG_HOME");
    const char *state = pam_getenv(handle, "XDG_STATE_HOME");
    if ((data && setenv("XDG_DATA_HOME", data, 1) == -1) ||
        (config && config[0] == '/' && setenv("XDG_CONFIG_HOME", config, 1) == -1) ||
        (state && state[0] == '/' && setenv("XDG_STATE_HOME", state, 1) == -1))
        _exit(126);
    umask(0077);
    execl(PREFLIGHT, PREFLIGHT, (char *)NULL);
    _exit(127);
}

PAM_EXTERN int pam_sm_open_session(pam_handle_t *handle, int flags, int argc, const char **argv)
{
    (void)flags;
    (void)argc;
    (void)argv;
    const void *service = NULL;
    if (pam_get_item(handle, PAM_SERVICE, &service) != PAM_SUCCESS || !service || strcmp(service, "sddm") != 0)
        return PAM_IGNORE;

    const char *name = NULL;
    if (pam_get_user(handle, &name, NULL) != PAM_SUCCESS || !name)
        return PAM_IGNORE;
    struct passwd *user = getpwnam(name);
    if (!user || !user->pw_uid)
        return PAM_IGNORE;

    char runtime[PATH_MAX], wallet_socket[PATH_MAX];
    int n = snprintf(runtime, sizeof(runtime), "/run/user/%lu", (unsigned long)user->pw_uid);
    if (n < 0 || (size_t)n >= sizeof(runtime))
        return PAM_IGNORE;
    n = snprintf(wallet_socket, sizeof(wallet_socket), "%s/kwallet5.socket", runtime);
    if (n < 0 || (size_t)n >= sizeof(wallet_socket))
        return PAM_IGNORE;
    const char *native_socket = pam_getenv(handle, "PAM_KWALLET5_LOGIN");
    if (!native_socket || strcmp(native_socket, wallet_socket) != 0)
        return PAM_IGNORE;

    // This is GNOME Keyring's existing authentication token, borrowed once for
    // its own daemon. The parent PAM module still owns and clears the token.
    const void *token = NULL;
    if (pam_get_data(handle, "gkr_system_authtok", &token) != PAM_SUCCESS || !token)
        return PAM_IGNORE;
    int input[2];
    if (pipe(input) == -1)
        return PAM_IGNORE;
    pid_t child = fork();
    if (child == 0) {
        close(input[1]);
        run_preflight(handle, input[0], user, runtime, wallet_socket);
    }
    close(input[0]);
    if (child == -1) {
        close(input[1]);
        return PAM_IGNORE;
    }
    struct sigaction ignore = {.sa_handler = SIG_IGN}, saved_action;
    int written = -1;
    if (sigaction(SIGPIPE, &ignore, &saved_action) == 0) {
        written = write_token(input[1], token);
        sigaction(SIGPIPE, &saved_action, NULL);
    }
    close(input[1]);
    int status;
    pid_t completed;
    do {
        completed = waitpid(child, &status, 0);
    } while (completed == -1 && errno == EINTR);
    if (written == -1 || completed != child || !WIFEXITED(status))
        return PAM_IGNORE;

    int result = WEXITSTATUS(status);
    if (result == 10 || result == 11) {
        // The private preflight used the socket once. Let Debian's existing PAM
        // module supply the login hash again to the actual desktop instance.
        if (pam_putenv(handle, "PAM_KWALLET5_LOGIN") != PAM_SUCCESS || unsetenv("PAM_KWALLET5_LOGIN") == -1)
            return PAM_IGNORE;
    }
    return (result == 0 || result == 10) ? PAM_SUCCESS : PAM_IGNORE;
}

PAM_EXTERN int pam_sm_close_session(pam_handle_t *handle, int flags, int argc, const char **argv)
{
    (void)handle;
    (void)flags;
    (void)argc;
    (void)argv;
    return PAM_IGNORE;
}
