// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "owners.h"

#include <QFileInfo>
#include <QStringList>

namespace Owners
{
namespace
{
bool anyExists(const QStringList &paths)
{
    for (const QString &path : paths) {
        if (QFileInfo::exists(path)) {
            return true;
        }
    }
    return false;
}

// The kernel's hwmon names of Corsair's devices (drivers corsair-cpro, corsair-psu, nzxt are not Corsair's) and the names
// liquidctl gives Corsair's coolers and hubs.
bool isCorsair(const QString &type, const QString &name)
{
    const QString lower = name.toLower();
    if (type == QLatin1String("Hwmon")) {
        return lower == QLatin1String("corsaircpro") || lower == QLatin1String("corsairpsu") || lower.startsWith(QLatin1String("corsair"));
    }
    return type == QLatin1String("Liquidctl") && lower.startsWith(QLatin1String("corsair"));
}
}

Tools installed()
{
    Tools tools;
    tools.openLinkHub = anyExists({QStringLiteral("/usr/lib/systemd/system/OpenLinkHub.service"), QStringLiteral("/etc/systemd/system/OpenLinkHub.service"),
                                   QStringLiteral("/opt/OpenLinkHub")});
    tools.lact = anyExists({QStringLiteral("/usr/bin/lact"), QStringLiteral("/usr/lib/systemd/system/lactd.service"), QStringLiteral("/usr/local/bin/lact"),
                            QStringLiteral("/etc/systemd/system/lactd.service")});
    return tools;
}

QString drivenBy(const QString &type, const QString &name, const Tools &tools)
{
    if (tools.openLinkHub && isCorsair(type, name)) {
        return QStringLiteral("OpenLinkHub");
    }
    if (tools.lact && type == QLatin1String("GPU") && name == QLatin1String("amdgpu")) {
        return QStringLiteral("LACT");
    }
    return {};
}
}
