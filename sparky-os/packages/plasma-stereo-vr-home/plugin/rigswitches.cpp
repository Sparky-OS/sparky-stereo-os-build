/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "rigswitches.h"

#include <QLoggingCategory>

Q_LOGGING_CATEGORY(VRHOME_RIG, "org.sparky.vrhome.rig", QtWarningMsg)

namespace
{
struct Switch {
    const char *name;
    const char *what;
};

// the list the package's README gives under "The rig's switches"
constexpr Switch switches[] = {
    {"VRH_EXCLUSIVE", "the home grabs the keyboard and the mouse, as every scene effect did before"},
    {"VRH_ALL_SCREENS", "the home draws on every screen"},
    {"VRH_NO_BIND", "the head pose is not bound to its phone's screen"},
    {"VRH_NO_POSE", "the head pose is not read"},
    {"VRH_NO_LASER", "no laser: the pointer is the mouse's alone"},
    {"VRH_NO_TOGGLE", "the hand's shortcut does nothing"},
    {"VRH_NO_TRANSIENTS", "menus, tooltips and dialogs are left out of the home"},
    {"VRH_NO_FRONT", "the launcher stands at its desktop place"},
    {"VRH_NO_PROBLEMS", "a stopped head pose is not kept by the problems engine"},
    {"VRH_LAYER_STEP", "the step between stacked screens, in cm (0.005 without it)"},
    {"VRH_LOG_STATE", "the home's state is written to this log while it shows"},
};
}

bool RigSwitches::known(const QString &name)
{
    for (const Switch &entry : switches) {
        if (name == QLatin1String(entry.name)) {
            return true;
        }
    }
    return false;
}

void RigSwitches::name()
{
    for (const Switch &entry : switches) {
        if (qEnvironmentVariableIsSet(entry.name)) {
            qCWarning(VRHOME_RIG).nospace().noquote() << "Plasma Stereo VR Home: the rig's switch " << entry.name << "="
                                                      << qEnvironmentVariable(entry.name) << " is set: " << entry.what;
        }
    }
}
