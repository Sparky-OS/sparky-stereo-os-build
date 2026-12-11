// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <QHash>
#include <QSet>
#include <QString>

namespace Sparky::Camera
{
// The kernel's word that a descriptor of a camera's device node was closed (inotify, IN_CLOSE_WRITE and IN_CLOSE_NOWRITE),
// for programs that open a camera themselves (row 682, continuation 2). A watch belongs to the node, not to its path: a
// camera unplugged and plugged in again gets a new node, often at the same path, and the watch on the old node ends with
// IN_IGNORED. That watch is forgotten then, so the next follow() of the path watches the new node (row 682, continuation 6).
class CloseWatch
{
public:
    CloseWatch();
    ~CloseWatch();
    CloseWatch(const CloseWatch &) = delete;
    CloseWatch &operator=(const CloseWatch &) = delete;

    // the inotify descriptor, for a socket notifier; -1 when the kernel refused one (errno in error())
    int fd() const;
    int error() const;
    // watch the node PATH names now, unless the path is watched already; false when there is no descriptor or the kernel
    // refused the watch
    bool follow(const QString &path);
    bool follows(const QString &path) const;
    // read every pending event: the paths closed since the last read (only when KEEP, else they are dropped), and the
    // watches whose node is gone forgotten in either case
    QSet<QString> drain(bool keep);

private:
    int m_fd = -1;
    int m_error = 0;
    QHash<int, QString> m_watched; // inotify watch -> device path
};
}
