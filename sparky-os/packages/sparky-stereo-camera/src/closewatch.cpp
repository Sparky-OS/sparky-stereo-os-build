// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "closewatch.h"

#include <QFile>

#include <algorithm>
#include <cerrno>

#include <sys/inotify.h>
#include <unistd.h>

using namespace Sparky::Camera;

CloseWatch::CloseWatch()
    : m_fd(inotify_init1(IN_NONBLOCK | IN_CLOEXEC))
    , m_error(m_fd < 0 ? errno : 0)
{
}

CloseWatch::~CloseWatch()
{
    if (m_fd >= 0) {
        close(m_fd);
    }
}

int CloseWatch::fd() const
{
    return m_fd;
}

int CloseWatch::error() const
{
    return m_error;
}

bool CloseWatch::follows(const QString &path) const
{
    return std::find(m_watched.cbegin(), m_watched.cend(), path) != m_watched.cend();
}

bool CloseWatch::follow(const QString &path)
{
    if (m_fd < 0) {
        return false;
    }
    if (follows(path)) {
        return true;
    }
    const int wd = inotify_add_watch(m_fd, QFile::encodeName(path).constData(), IN_CLOSE_WRITE | IN_CLOSE_NOWRITE);
    if (wd < 0) {
        return false;
    }
    m_watched.insert(wd, path);
    return true;
}

QSet<QString> CloseWatch::drain(bool keep)
{
    QSet<QString> closed;
    alignas(inotify_event) char buffer[4096];
    for (;;) {
        const ssize_t n = m_fd < 0 ? -1 : read(m_fd, buffer, sizeof buffer);
        if (n <= 0) {
            return closed;
        }
        for (ssize_t i = 0; i < n;) {
            const auto *e = reinterpret_cast<const inotify_event *>(buffer + i);
            if (e->mask & IN_IGNORED) {
                // the node is gone (the camera was unplugged): a camera plugged in again has a new node, which the next
                // follow() watches; keeping the entry would leave the new node unwatched
                m_watched.remove(e->wd);
            } else if (keep && m_watched.contains(e->wd)) {
                closed.insert(m_watched.value(e->wd));
            }
            i += ssize_t(sizeof(inotify_event)) + e->len;
        }
    }
}
