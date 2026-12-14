// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <QString>

// One owner per device (the edition's hardware layer, sparky-stereo-hardware): Corsair's hubs, coolers and power supplies are
// OpenLinkHub's while OpenLinkHub is installed, an AMD graphics card's fan is LACT's while LACT is installed. The page lists such a
// device with the name of the tool that drives it and offers no control of it. Paths are the packages' own and those of upstream's
// installers, as the hardware layer reads them.
namespace Owners
{
struct Tools {
    bool openLinkHub = false;
    bool lact = false;
};

Tools installed();

// `type` and `name` as the cooling service reports a device ("GPU" and "amdgpu"; "Hwmon" and "corsaircpro"; "Liquidctl" and "Corsair ...").
QString drivenBy(const QString &type, const QString &name, const Tools &tools);
}
